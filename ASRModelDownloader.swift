import AppKit
import CryptoKit
import Foundation

enum ModelDownloadPhase: Equatable {
    case idle
    case downloading
    case verifying
    case completed
    case failed(String)
    case cancelled
}

struct ModelDownloadProgress: Equatable {
    let modelID: String
    var phase: ModelDownloadPhase
    var fractionCompleted: Double
    var bytesDownloaded: Int64
    var totalBytes: Int64
    var currentFilename: String?

    static func idle(modelID: String) -> ModelDownloadProgress {
        ModelDownloadProgress(
            modelID: modelID,
            phase: .idle,
            fractionCompleted: 0.0,
            bytesDownloaded: 0,
            totalBytes: 0,
            currentFilename: nil
        )
    }
}

final class ASRModelDownloader: NSObject, URLSessionDownloadDelegate {
    var onStateChange: ((String, ModelDownloadProgress) -> Void)?

    private final class DownloadJob {
        let model: ASRModelSpec
        let directoryURL: URL
        let totalBytes: Int64
        var fileIndex: Int = 0
        var completedBytesBeforeCurrentFile: Int64 = 0
        var activeTask: URLSessionDownloadTask?
        var currentPartURL: URL?
        var isCancelled: Bool = false

        init(model: ASRModelSpec, directoryURL: URL, totalBytes: Int64) {
            self.model = model
            self.directoryURL = directoryURL
            self.totalBytes = totalBytes
        }
    }

    private let catalog: ASRModelCatalog
    private let workQueue = DispatchQueue(label: "com.tony.lecturenotes.asr-downloader", qos: .utility)
    private let stateLock = NSLock()
    private var states: [String: ModelDownloadProgress] = [:]
    private var activeJobs: [String: DownloadJob] = [:]
    private var taskToModelID: [Int: String] = [:]

    private static let maxSingleFileBytes: Int64 = 32 * 1024 * 1024 * 1024

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = true
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    init(catalog: ASRModelCatalog = .shared) {
        self.catalog = catalog
        super.init()
    }

    deinit {
        session.invalidateAndCancel()
    }

    func state(for modelID: String) -> ModelDownloadProgress {
        stateLock.lock()
        defer { stateLock.unlock() }
        return states[modelID] ?? .idle(modelID: modelID)
    }

    func allStates() -> [String: ModelDownloadProgress] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return states
    }

    func download(model: ASRModelSpec) {
        guard model.downloadable, !model.files.isEmpty else {
            updateState(
                ModelDownloadProgress(
                    modelID: model.id,
                    phase: .failed("This model is not downloadable."),
                    fractionCompleted: 0,
                    bytesDownloaded: 0,
                    totalBytes: model.diskSizeBytes,
                    currentFilename: nil
                )
            )
            return
        }

        guard let directoryURL = catalog.modelDirectoryURL(for: model) else {
            updateState(
                ModelDownloadProgress(
                    modelID: model.id,
                    phase: .failed("Missing destination directory for \(model.name)."),
                    fractionCompleted: 0,
                    bytesDownloaded: 0,
                    totalBytes: model.diskSizeBytes,
                    currentFilename: nil
                )
            )
            return
        }

        let invalidFileOrURL = model.files.contains { file in
            guard ASRModelCatalog.isSafeSinglePathComponent(file.filename),
                  let rawURL = file.url,
                  ASRModelCatalog.isAllowedModelDownloadURL(rawURL) else {
                return true
            }
            if let sha = file.sha256?.trimmingCharacters(in: .whitespacesAndNewlines), !sha.isEmpty,
               !ASRModelCatalog.isValidSHA256(sha) {
                return true
            }
            return false
        }
        if invalidFileOrURL {
            updateState(
                ModelDownloadProgress(
                    modelID: model.id,
                    phase: .failed("Download URL, filename, or checksum is invalid for \(model.name)."),
                    fractionCompleted: 0,
                    bytesDownloaded: 0,
                    totalBytes: model.diskSizeBytes,
                    currentFilename: nil
                )
            )
            return
        }

        stateLock.lock()
        if let existing = activeJobs[model.id], !existing.isCancelled {
            stateLock.unlock()
            return
        }

        let summedBytes = model.files.reduce(Int64(0)) { $0 + max(0, $1.sizeBytes) }
        let totalBytes = summedBytes > 0 ? summedBytes : max(0, model.diskSizeBytes)
        let job = DownloadJob(model: model, directoryURL: directoryURL, totalBytes: totalBytes)
        activeJobs[model.id] = job
        stateLock.unlock()

        workQueue.async { [weak self] in
            guard let self else { return }
            do {
                guard !Self.isSymbolicLink(directoryURL) else {
                    throw NSError(
                        domain: "ASRModelDownloader",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Refusing to write to a symlinked model directory."]
                    )
                }
                try FileManager.default.createDirectory(
                    at: directoryURL,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                guard Self.isContained(directoryURL, inside: self.catalog.modelsRootURL) else {
                    throw NSError(
                        domain: "ASRModelDownloader",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "Model directory escapes models root."]
                    )
                }
            } catch {
                self.finishJob(
                    modelID: model.id,
                    phase: .failed("Could not create model directory: \(error.localizedDescription)"),
                    fraction: 0,
                    bytes: 0,
                    totalBytes: totalBytes
                )
                return
            }

            self.startNextFile(for: job)
        }
    }

    func cancel(modelID: String) {
        stateLock.lock()
        guard let job = activeJobs[modelID] else {
            stateLock.unlock()
            return
        }
        job.isCancelled = true
        let task = job.activeTask
        let partURL = job.currentPartURL
        if let taskID = task?.taskIdentifier {
            taskToModelID.removeValue(forKey: taskID)
        }
        activeJobs.removeValue(forKey: modelID)
        stateLock.unlock()

        task?.cancel()
        if let partURL {
            try? FileManager.default.removeItem(at: partURL)
        }

        updateState(
            ModelDownloadProgress(
                modelID: modelID,
                phase: .cancelled,
                fractionCompleted: 0,
                bytesDownloaded: 0,
                totalBytes: job.totalBytes,
                currentFilename: nil
            )
        )
    }

    func deleteModelFiles(
        model: ASRModelSpec,
        stopServerBeforeDelete: ((@escaping () -> Void) -> Void)? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        cancel(modelID: model.id)

        let performDelete: () -> Void = { [weak self] in
            guard let self else { return }
            guard let directoryURL = self.catalog.modelDirectoryURL(for: model) else {
                self.updateState(.idle(modelID: model.id))
                DispatchQueue.main.async {
                    completion(.success(()))
                }
                return
            }

            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: directoryURL.path, isDirectory: &isDir),
                  !Self.isSymbolicLink(directoryURL),
                  Self.isContained(directoryURL, inside: self.catalog.modelsRootURL) else {
                self.updateState(.idle(modelID: model.id))
                DispatchQueue.main.async {
                    completion(.success(()))
                }
                return
            }

            NSWorkspace.shared.recycle([directoryURL]) { _, error in
                DispatchQueue.main.async {
                    if let error {
                        completion(.failure(error))
                    } else {
                        self.updateState(.idle(modelID: model.id))
                        completion(.success(()))
                    }
                }
            }
        }

        if let stopServerBeforeDelete {
            stopServerBeforeDelete(performDelete)
        } else {
            performDelete()
        }
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, Self.isSafeRedirectURL(url) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        stateLock.lock()
        guard let modelID = taskToModelID[downloadTask.taskIdentifier],
              let job = activeJobs[modelID],
              !job.isCancelled else {
            stateLock.unlock()
            return
        }
        let file = job.fileIndex < job.model.files.count ? job.model.files[job.fileIndex] : nil
        let filename = file?.filename
        let maxAllowed: Int64
        if let expected = file?.sizeBytes, expected > 0 {
            maxAllowed = min(expected, Self.maxSingleFileBytes)
        } else {
            maxAllowed = Self.maxSingleFileBytes
        }
        if totalBytesWritten > maxAllowed {
            job.isCancelled = true
            let total = job.totalBytes
            let partURL = job.currentPartURL
            taskToModelID.removeValue(forKey: downloadTask.taskIdentifier)
            activeJobs.removeValue(forKey: modelID)
            stateLock.unlock()
            downloadTask.cancel()
            if let partURL { try? FileManager.default.removeItem(at: partURL) }
            updateState(
                ModelDownloadProgress(
                    modelID: modelID,
                    phase: .failed("Download exceeded expected size limit for \(filename ?? "file")."),
                    fractionCompleted: 0,
                    bytesDownloaded: 0,
                    totalBytes: total,
                    currentFilename: nil
                )
            )
            return
        }
        let downloaded = job.completedBytesBeforeCurrentFile + max(0, totalBytesWritten)
        let denominator = max(job.totalBytes, downloaded, 1)
        let fraction = min(1.0, max(0.0, Double(downloaded) / Double(denominator)))
        let total = job.totalBytes > 0 ? job.totalBytes : denominator
        stateLock.unlock()

        updateState(
            ModelDownloadProgress(
                modelID: modelID,
                phase: .downloading,
                fractionCompleted: fraction,
                bytesDownloaded: downloaded,
                totalBytes: total,
                currentFilename: filename
            )
        )
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        stateLock.lock()
        guard let modelID = taskToModelID.removeValue(forKey: downloadTask.taskIdentifier),
              let job = activeJobs[modelID],
              !job.isCancelled else {
            stateLock.unlock()
            try? FileManager.default.removeItem(at: location)
            return
        }
        let fileIndex = job.fileIndex
        let file = job.model.files[fileIndex]
        guard ASRModelCatalog.isSafeSinglePathComponent(file.filename),
              !Self.isSymbolicLink(job.directoryURL),
              Self.isContained(job.directoryURL, inside: catalog.modelsRootURL) else {
            job.activeTask = nil
            activeJobs.removeValue(forKey: modelID)
            stateLock.unlock()
            try? FileManager.default.removeItem(at: location)
            updateState(
                ModelDownloadProgress(
                    modelID: modelID,
                    phase: .failed("Invalid model path for \(file.filename)."),
                    fractionCompleted: 0,
                    bytesDownloaded: 0,
                    totalBytes: job.totalBytes,
                    currentFilename: nil
                )
            )
            return
        }
        let partURL = job.directoryURL.appendingPathComponent(".\(file.filename).part")
        let destURL = job.directoryURL.appendingPathComponent(file.filename)
        job.currentPartURL = partURL
        job.activeTask = nil
        stateLock.unlock()

        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            try? FileManager.default.removeItem(at: location)
            try? FileManager.default.removeItem(at: partURL)
            finishJob(
                modelID: modelID,
                phase: .failed("Download failed (HTTP \(httpResponse.statusCode)) for \(file.filename)."),
                fraction: 0,
                bytes: 0,
                totalBytes: job.totalBytes
            )
            return
        }

        // Move out of URLSession's ephemeral location before returning from this callback.
        let fm = FileManager.default
        do {
            guard !Self.isSymbolicLink(partURL),
                  !Self.isSymbolicLink(destURL),
                  Self.isContained(partURL, inside: job.directoryURL),
                  Self.isContained(destURL, inside: job.directoryURL) else {
                try? fm.removeItem(at: location)
                throw NSError(
                    domain: "ASRModelDownloader",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "Refusing to overwrite symlink or path outside model directory."]
                )
            }
            if fm.fileExists(atPath: partURL.path) {
                try fm.removeItem(at: partURL)
            }
            try fm.moveItem(at: location, to: partURL)
        } catch {
            finishJob(
                modelID: modelID,
                phase: .failed("Failed to save \(file.filename): \(error.localizedDescription)"),
                fraction: 0,
                bytes: 0,
                totalBytes: job.totalBytes
            )
            return
        }

        workQueue.async { [weak self] in
            guard let self else { return }
            self.verifyAndFinalizeFile(
                job: job,
                file: file,
                partURL: partURL,
                destURL: destURL
            )
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }

        stateLock.lock()
        guard let modelID = taskToModelID.removeValue(forKey: task.taskIdentifier),
              let job = activeJobs.removeValue(forKey: modelID) else {
            stateLock.unlock()
            return
        }
        let wasCancelled = job.isCancelled || (error as? URLError)?.code == .cancelled
        let partURL = job.currentPartURL
        let totalBytes = job.totalBytes
        stateLock.unlock()

        if let partURL {
            try? FileManager.default.removeItem(at: partURL)
        }

        let phase: ModelDownloadPhase = wasCancelled
            ? .cancelled
            : .failed("Download failed: \(error.localizedDescription)")
        updateState(
            ModelDownloadProgress(
                modelID: modelID,
                phase: phase,
                fractionCompleted: 0,
                bytesDownloaded: 0,
                totalBytes: totalBytes,
                currentFilename: nil
            )
        )
    }

    // MARK: - Internal helpers

    private func startNextFile(for job: DownloadJob) {
        let fm = FileManager.default

        while true {
            stateLock.lock()
            if job.isCancelled {
                let partURL = job.currentPartURL
                stateLock.unlock()
                if let partURL {
                    try? fm.removeItem(at: partURL)
                }
                return
            }

            guard job.fileIndex < job.model.files.count else {
                let totalBytes = job.totalBytes
                let finalBytes = max(job.completedBytesBeforeCurrentFile, totalBytes)
                activeJobs.removeValue(forKey: job.model.id)
                stateLock.unlock()

                updateState(
                    ModelDownloadProgress(
                        modelID: job.model.id,
                        phase: .completed,
                        fractionCompleted: 1.0,
                        bytesDownloaded: finalBytes,
                        totalBytes: finalBytes,
                        currentFilename: nil
                    )
                )
                return
            }

            let file = job.model.files[job.fileIndex]
            let destURL = job.directoryURL.appendingPathComponent(file.filename)
            stateLock.unlock()

            // Skip already-downloaded files that match expected non-zero size (and SHA-256 if provided).
            if let existingSize = regularFileSize(at: destURL), existingSize > 0,
               (file.sizeBytes <= 0 || existingSize == file.sizeBytes) {
                if let expectedHash = file.sha256?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !expectedHash.isEmpty {
                    updateState(
                        ModelDownloadProgress(
                            modelID: job.model.id,
                            phase: .verifying,
                            fractionCompleted: progressFraction(
                                completed: job.completedBytesBeforeCurrentFile + existingSize,
                                total: job.totalBytes
                            ),
                            bytesDownloaded: job.completedBytesBeforeCurrentFile + existingSize,
                            totalBytes: job.totalBytes,
                            currentFilename: file.filename
                        )
                    )
                    if let actual = try? Self.sha256Hex(of: destURL),
                       actual == expectedHash.lowercased() {
                        stateLock.lock()
                        job.completedBytesBeforeCurrentFile += existingSize
                        job.fileIndex += 1
                        stateLock.unlock()
                        continue
                    }
                } else {
                    stateLock.lock()
                    job.completedBytesBeforeCurrentFile += existingSize
                    job.fileIndex += 1
                    stateLock.unlock()
                    continue
                }
            }

            guard let urlString = file.url, let url = URL(string: urlString) else {
                finishJob(
                    modelID: job.model.id,
                    phase: .failed("Invalid URL for \(file.filename)."),
                    fraction: 0,
                    bytes: 0,
                    totalBytes: job.totalBytes
                )
                return
            }

            let partURL = job.directoryURL.appendingPathComponent(".\(file.filename).part")
            try? fm.removeItem(at: partURL)

            let task = session.downloadTask(with: url)
            stateLock.lock()
            if job.isCancelled {
                stateLock.unlock()
                task.cancel()
                return
            }
            job.currentPartURL = partURL
            job.activeTask = task
            taskToModelID[task.taskIdentifier] = job.model.id
            let completed = job.completedBytesBeforeCurrentFile
            let total = job.totalBytes
            stateLock.unlock()

            updateState(
                ModelDownloadProgress(
                    modelID: job.model.id,
                    phase: .downloading,
                    fractionCompleted: progressFraction(completed: completed, total: total),
                    bytesDownloaded: completed,
                    totalBytes: total,
                    currentFilename: file.filename
                )
            )

            task.resume()
            return
        }
    }

    private func verifyAndFinalizeFile(
        job: DownloadJob,
        file: ASRModelFileSpec,
        partURL: URL,
        destURL: URL
    ) {
        let fm = FileManager.default
        guard let partSize = regularFileSize(at: partURL), partSize > 0 else {
            try? fm.removeItem(at: partURL)
            finishJob(
                modelID: job.model.id,
                phase: .failed("Downloaded file \(file.filename) is empty or invalid."),
                fraction: 0,
                bytes: 0,
                totalBytes: job.totalBytes
            )
            return
        }

        if file.sizeBytes > 0 && partSize != file.sizeBytes {
            try? fm.removeItem(at: partURL)
            finishJob(
                modelID: job.model.id,
                phase: .failed("Size mismatch for \(file.filename) (expected \(file.sizeBytes) bytes, got \(partSize))."),
                fraction: 0,
                bytes: 0,
                totalBytes: job.totalBytes
            )
            return
        }

        stateLock.lock()
        let cancelledBeforeVerify = job.isCancelled
        let completedBefore = job.completedBytesBeforeCurrentFile
        let total = max(job.totalBytes, completedBefore + partSize)
        stateLock.unlock()

        if cancelledBeforeVerify {
            try? fm.removeItem(at: partURL)
            return
        }

        if let expectedHash = file.sha256?.trimmingCharacters(in: .whitespacesAndNewlines),
           !expectedHash.isEmpty {
            guard ASRModelCatalog.isValidSHA256(expectedHash) else {
                try? fm.removeItem(at: partURL)
                finishJob(
                    modelID: job.model.id,
                    phase: .failed("Invalid expected SHA-256 checksum for \(file.filename)."),
                    fraction: 0,
                    bytes: 0,
                    totalBytes: job.totalBytes
                )
                return
            }
            updateState(
                ModelDownloadProgress(
                    modelID: job.model.id,
                    phase: .verifying,
                    fractionCompleted: progressFraction(completed: completedBefore + partSize, total: total),
                    bytesDownloaded: completedBefore + partSize,
                    totalBytes: total,
                    currentFilename: file.filename
                )
            )

            do {
                let actualHash = try Self.sha256Hex(of: partURL)
                if actualHash != expectedHash.lowercased() {
                    try? fm.removeItem(at: partURL)
                    finishJob(
                        modelID: job.model.id,
                        phase: .failed("SHA-256 verification failed for \(file.filename)."),
                        fraction: 0,
                        bytes: 0,
                        totalBytes: job.totalBytes
                    )
                    return
                }
            } catch {
                try? fm.removeItem(at: partURL)
                finishJob(
                    modelID: job.model.id,
                    phase: .failed("Could not verify \(file.filename): \(error.localizedDescription)"),
                    fraction: 0,
                    bytes: 0,
                    totalBytes: job.totalBytes
                )
                return
            }
        }

        stateLock.lock()
        let cancelledBeforeMove = job.isCancelled
        stateLock.unlock()
        if cancelledBeforeMove {
            try? fm.removeItem(at: partURL)
            return
        }

        do {
            guard !Self.isSymbolicLink(job.directoryURL),
                  !Self.isSymbolicLink(partURL),
                  !Self.isSymbolicLink(destURL),
                  Self.isContained(partURL, inside: job.directoryURL),
                  Self.isContained(destURL, inside: job.directoryURL) else {
                throw NSError(
                    domain: "ASRModelDownloader",
                    code: 4,
                    userInfo: [NSLocalizedDescriptionKey: "Refusing to install file outside model directory or via symlink."]
                )
            }
            if fm.fileExists(atPath: destURL.path) {
                _ = try fm.replaceItemAt(destURL, withItemAt: partURL)
            } else {
                try fm.moveItem(at: partURL, to: destURL)
            }
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destURL.path)
        } catch {
            try? fm.removeItem(at: partURL)
            finishJob(
                modelID: job.model.id,
                phase: .failed("Failed to install \(file.filename): \(error.localizedDescription)"),
                fraction: 0,
                bytes: 0,
                totalBytes: job.totalBytes
            )
            return
        }

        stateLock.lock()
        job.currentPartURL = nil
        job.completedBytesBeforeCurrentFile += partSize
        job.fileIndex += 1
        stateLock.unlock()

        startNextFile(for: job)
    }

    private func finishJob(
        modelID: String,
        phase: ModelDownloadPhase,
        fraction: Double,
        bytes: Int64,
        totalBytes: Int64
    ) {
        stateLock.lock()
        if let job = activeJobs.removeValue(forKey: modelID) {
            if let taskID = job.activeTask?.taskIdentifier {
                taskToModelID.removeValue(forKey: taskID)
            }
            if let partURL = job.currentPartURL {
                try? FileManager.default.removeItem(at: partURL)
            }
        }
        stateLock.unlock()

        updateState(
            ModelDownloadProgress(
                modelID: modelID,
                phase: phase,
                fractionCompleted: fraction,
                bytesDownloaded: bytes,
                totalBytes: totalBytes,
                currentFilename: nil
            )
        )
    }

    private func updateState(_ progress: ModelDownloadProgress) {
        stateLock.lock()
        states[progress.modelID] = progress
        stateLock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?(progress.modelID, progress)
        }
    }

    private func progressFraction(completed: Int64, total: Int64) -> Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completed) / Double(total)))
    }

    private static func isSymbolicLink(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    /// Resolve symlinks even when the leaf does not exist yet.
    /// `URL.resolvingSymlinksInPath()` leaves intermediate symlinks unresolved if
    /// the last component is missing, which falsely fails containment when the
    /// models root itself is a symlink.
    private static func resolvedPath(_ url: URL) -> String {
        let fm = FileManager.default
        var current = url.standardizedFileURL
        var missing: [String] = []
        while !fm.fileExists(atPath: current.path) {
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            missing.append(current.lastPathComponent)
            current = parent
        }
        var resolved = current.resolvingSymlinksInPath().standardizedFileURL
        for component in missing.reversed() {
            resolved.appendPathComponent(component)
        }
        return resolved.standardizedFileURL.path
    }

    private static func isContained(_ fileURL: URL, inside directoryURL: URL) -> Bool {
        let dirResolved = resolvedPath(directoryURL)
        let fileResolved = resolvedPath(fileURL)
        let prefix = dirResolved.hasSuffix("/") ? dirResolved : dirResolved + "/"
        return fileResolved.hasPrefix(prefix)
    }

    private static func isSafeRedirectURL(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.user == nil,
              components.password == nil,
              let rawHost = components.host?.lowercased(),
              !rawHost.isEmpty else {
            return false
        }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host == "::1" || host == "0.0.0.0"
            || host.hasPrefix("127.") || host.hasPrefix("10.")
            || host.hasPrefix("192.168.") || host.hasPrefix("169.254.")
            || host.hasPrefix("fe80:") || host.hasPrefix("fc") || host.hasPrefix("fd") {
            return false
        }
        if host.hasPrefix("172.") {
            let parts = host.split(separator: ".")
            if parts.count == 4, let second = Int(parts[1]), (16...31).contains(second) {
                return false
            }
        }
        return true
    }

    private func regularFileSize(at url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let size = attrs[.size] as? NSNumber else {
            return nil
        }
        return size.int64Value
    }

    // Stream file in fixed chunks so multi-GB GGUFs stay within minimal RAM.
    private static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 4 * 1024 * 1024

        while true {
            var done = false
            try autoreleasepool {
                if let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
                    hasher.update(data: chunk)
                } else {
                    done = true
                }
            }
            if done { break }
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
