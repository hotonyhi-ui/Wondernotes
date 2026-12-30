import AppKit
import Foundation

enum CloudNotesProvider: String, CaseIterable {
    case iCloudDrive
    case googleDrive
    case dropbox
    case oneDrive

    var displayName: String {
        switch self {
        case .iCloudDrive: return "iCloud Drive"
        case .googleDrive: return "Google Drive"
        case .dropbox: return "Dropbox"
        case .oneDrive: return "OneDrive"
        }
    }
}

struct DetectedCloudFolder: Equatable {
    let provider: CloudNotesProvider
    let url: URL
}

struct DetectedObsidianVault: Equatable {
    let name: String
    let url: URL
}

enum NotesDestination {
    struct LectureNoteExport: Equatable {
        let fileName: String
        let contents: String
    }

    static let defaultFolderName = "Lecture Notes"

    static var defaultFolderURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(defaultFolderName, isDirectory: true)
    }

    static var defaultFolderPath: String {
        defaultFolderURL.path
    }

    @discardableResult
    static func ensureFolderExists(at path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let url = URL(fileURLWithPath: trimmed, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return true
        } catch {
            return false
        }
    }

    static func cloudProvider(
        for path: String,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> CloudNotesProvider? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let standardized = URL(fileURLWithPath: trimmed).resolvingSymlinksInPath().standardizedFileURL.path
        for folder in allDetectedCloudRoots(home: home, fileManager: fileManager) {
            let root = folder.url.resolvingSymlinksInPath().standardizedFileURL.path
            if standardized == root || standardized.hasPrefix(root.hasSuffix("/") ? root : root + "/") {
                return folder.provider
            }
        }
        return nil
    }

    static func hint(for path: String) -> String {
        if let provider = cloudProvider(for: path) {
            return "This folder is inside \(provider.displayName). Notes saved here sync with that desktop app."
        }
        return "Markdown notes are saved here. Choose a folder in iCloud Drive, Google Drive, Dropbox, or OneDrive to sync without signing in."
    }

    static func allDetectedCloudRoots(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> [DetectedCloudFolder] {
        var found: [DetectedCloudFolder] = []
        let candidates: [(CloudNotesProvider, [URL])] = [
            (.iCloudDrive, [
                home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true),
            ]),
            (.googleDrive, googleDriveCandidateURLs(home: home, fileManager: fileManager)),
            (.dropbox, [
                home.appendingPathComponent("Library/CloudStorage/Dropbox", isDirectory: true),
                home.appendingPathComponent("Dropbox", isDirectory: true),
            ]),
            (.oneDrive, oneDriveCandidateURLs(home: home, fileManager: fileManager)),
        ]

        var seen = Set<String>()
        for (provider, urls) in candidates {
            for url in urls {
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                    continue
                }
                let normalized = url.resolvingSymlinksInPath().standardizedFileURL.path
                let key = "\(provider.rawValue)|\(normalized)"
                if seen.insert(key).inserted {
                    found.append(DetectedCloudFolder(provider: provider, url: url))
                }
            }
        }
        return found
    }

    static func detectedCloudFolders(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> [DetectedCloudFolder] {
        var found: [DetectedCloudFolder] = []
        var seenProviders = Set<CloudNotesProvider>()
        for folder in allDetectedCloudRoots(home: home, fileManager: fileManager) {
            if seenProviders.insert(folder.provider).inserted {
                found.append(folder)
            }
        }
        return found
    }

    static func suggestedNotesFolder(in cloudRoot: URL) -> URL {
        cloudRoot.appendingPathComponent(defaultFolderName, isDirectory: true)
    }

    static let googleDriveRootNames = [
        "My Drive",
        "我的雲端硬碟",
        "我的云端硬盘",
        "マイドライブ",
        "내 드라이브",
    ]

    static func resolvedExistingPath(
        _ path: String,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        if fileManager.fileExists(atPath: trimmed) {
            return URL(fileURLWithPath: trimmed).standardizedFileURL.path
        }
        return remappedGoogleDrivePath(trimmed, home: home, fileManager: fileManager) ?? trimmed
    }

    @discardableResult
    static func copyMarkdownNotes(
        from source: URL,
        to destination: URL,
        fileManager: FileManager = .default
    ) -> Int {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return 0
        }
        do {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            return 0
        }
        guard let children = try? fileManager.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        let resolvedDest = destination.resolvingSymlinksInPath().standardizedFileURL
        let destPath = resolvedDest.path
        var copied = 0
        for child in children where child.pathExtension.lowercased() == "md" {
            guard let values = try? child.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true else {
                continue
            }
            let target = destination.appendingPathComponent(child.lastPathComponent)
            guard target.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent().path == destPath else {
                continue
            }
            if fileManager.fileExists(atPath: target.path) {
                continue
            }
            do {
                try fileManager.copyItem(at: child, to: target)
                copied += 1
            } catch {
                continue
            }
        }
        return copied
    }

    @discardableResult
    static func writeLectureNotes(
        _ exports: [LectureNoteExport],
        to destination: URL,
        fileManager: FileManager = .default
    ) -> Int {
        do {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            return 0
        }

        let resolvedDest = destination.resolvingSymlinksInPath().standardizedFileURL
        let destPath = resolvedDest.path
        let existingOnDisk = Set(
            ((try? fileManager.contentsOfDirectory(atPath: destination.path)) ?? []).map { $0.lowercased() }
        )
        var batchWritten = Set<String>()

        var written = 0
        for export in exports {
            let name = export.fileName.trimmingCharacters(in: .whitespacesAndNewlines)
            let contents = export.contents.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !name.hasPrefix("."), !contents.isEmpty else { continue }

            let initialTarget = destination.appendingPathComponent(name)
            guard initialTarget.standardizedFileURL.deletingLastPathComponent().path == destination.standardizedFileURL.path,
                  initialTarget.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent().path == destPath else {
                continue
            }
            // Skip files that already existed on disk before this batch.
            if !batchWritten.contains(name.lowercased())
                && (existingOnDisk.contains(name.lowercased()) || fileManager.fileExists(atPath: initialTarget.path)) {
                continue
            }

            let safeName = conflictSafeFileName(
                desired: name,
                existingNames: existingOnDisk.union(batchWritten)
            )
            let target = destination.appendingPathComponent(safeName)
            guard target.standardizedFileURL.deletingLastPathComponent().path == destination.standardizedFileURL.path,
                  target.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent().path == destPath else {
                continue
            }
            do {
                try (contents.hasSuffix("\n") ? contents : contents + "\n")
                    .write(to: target, atomically: true, encoding: .utf8)
                batchWritten.insert(safeName.lowercased())
                written += 1
            } catch {
                continue
            }
        }
        return written
    }

    static func exportFileName(lectureID: String, title: String, storedPath: String?) -> String {
        let trimmedID = sanitizeExportComponent(lectureID)
        if trimmedID.hasPrefix("lecture-") {
            return trimmedID.lowercased().hasSuffix(".md") ? trimmedID : "\(trimmedID).md"
        }
        if let storedPath, !storedPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let storedName = sanitizeExportComponent(URL(fileURLWithPath: storedPath).lastPathComponent)
            if storedName.lowercased().hasSuffix(".md"), storedName.count > 3 {
                return storedName
            }
        }
        let base = sanitizeExportComponent(title)
        let fallback = trimmedID.isEmpty ? "Lecture Note" : trimmedID
        let name = base.isEmpty ? fallback : base
        return name.lowercased().hasSuffix(".md") ? name : "\(name).md"
    }

    private static func sanitizeExportComponent(_ raw: String) -> String {
        let bidiAndControl = CharacterSet.controlCharacters.union(
            CharacterSet(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}\u{2066}\u{2067}\u{2068}\u{2069}")
        )
        let filteredScalars = raw.unicodeScalars.filter { !bidiAndControl.contains($0) }
        var cleaned = String(String.UnicodeScalarView(filteredScalars))
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        while cleaned.contains("..") {
            cleaned = cleaned.replacingOccurrences(of: "..", with: ".")
        }
        let trimSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        return cleaned.trimmingCharacters(in: trimSet)
    }

    static func lectureNoteMarkdown(summary: String, notes: String, transcript: String) -> String {
        let cleanedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        if !cleanedSummary.isEmpty {
            parts.append(cleanedSummary)
        }
        if !cleanedNotes.isEmpty {
            parts.append(cleanedSummary.isEmpty ? cleanedNotes : "# My notes\n\(cleanedNotes)")
        }
        if !cleanedTranscript.isEmpty {
            parts.append("# Transcript\n\(cleanedTranscript)")
        }
        return parts.joined(separator: "\n\n")
    }

    static func isObsidianInstalled() -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "md.obsidian") != nil
    }

    static func defaultObsidianConfigURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        home.appendingPathComponent("Library/Application Support/obsidian/obsidian.json")
    }

    static func detectedObsidianVaults(
        configURL: URL = defaultObsidianConfigURL(),
        fileManager: FileManager = .default
    ) -> [DetectedObsidianVault] {
        guard let data = try? Data(contentsOf: configURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let vaults = json["vaults"] as? [String: Any] else {
            return []
        }

        var found: [DetectedObsidianVault] = []
        var seen = Set<String>()
        for value in vaults.values {
            guard let entry = value as? [String: Any],
                  let rawPath = entry["path"] as? String else {
                continue
            }
            let path = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !path.isEmpty else { continue }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
                continue
            }
            let url = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
            guard seen.insert(url.path).inserted else { continue }
            found.append(DetectedObsidianVault(name: url.lastPathComponent, url: url))
        }
        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func isPath(_ path: String, insideVault vaultPath: String) -> Bool {
        guard !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !vaultPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        let standardized = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
        let vault = URL(fileURLWithPath: vaultPath).resolvingSymlinksInPath().standardizedFileURL.path
        guard !standardized.isEmpty, !vault.isEmpty else { return false }
        return standardized == vault || standardized.hasPrefix(vault.hasSuffix("/") ? vault : vault + "/")
    }

    static func conflictSafeFileName(desired: String, existingNames: Set<String>) -> String {
        let trimmed = desired.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = trimmed.isEmpty ? "Lecture Note.md" : trimmed
        let loweredExisting = Set(existingNames.map { $0.lowercased() })
        if !loweredExisting.contains(baseName.lowercased()) {
            return baseName
        }
        let nsName = baseName as NSString
        let ext = nsName.pathExtension
        let stem = ext.isEmpty ? baseName : nsName.deletingPathExtension
        var index = 2
        while true {
            let candidate = ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
            if !loweredExisting.contains(candidate.lowercased()) {
                return candidate
            }
            index += 1
        }
    }

    private static func googleDriveCandidateURLs(home: URL, fileManager: FileManager) -> [URL] {
        var urls: [URL] = []
        let cloudStorage = home.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        if let children = try? fileManager.contentsOfDirectory(
            at: cloudStorage,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            let sortedChildren = children
                .filter { $0.lastPathComponent.hasPrefix("GoogleDrive") }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            for child in sortedChildren {
                urls.append(contentsOf: googleDriveRoots(in: child, fileManager: fileManager))
            }
        }
        urls.append(contentsOf: [
            home.appendingPathComponent("Library/CloudStorage/GoogleDrive", isDirectory: true),
            home.appendingPathComponent("Google Drive", isDirectory: true),
            home.appendingPathComponent("GoogleDrive", isDirectory: true),
        ])
        return urls
    }

    private static func remappedGoogleDrivePath(
        _ path: String,
        home: URL,
        fileManager: FileManager
    ) -> String? {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        let cloudStorage = home.appendingPathComponent("Library/CloudStorage", isDirectory: true)
            .standardizedFileURL.path
        let prefix = cloudStorage.hasSuffix("/") ? cloudStorage : cloudStorage + "/"
        guard standardized.hasPrefix(prefix) else { return nil }

        let remainder = String(standardized.dropFirst(prefix.count))
        let parts = remainder.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2, parts[0].hasPrefix("GoogleDrive") else { return nil }

        let accountFolder = home
            .appendingPathComponent("Library/CloudStorage", isDirectory: true)
            .appendingPathComponent(parts[0], isDirectory: true)
        let storedRoot = parts[1]
        guard googleDriveRootNames.contains(storedRoot) else { return nil }

        let liveRoots = googleDriveRoots(in: accountFolder, fileManager: fileManager)
            .filter { googleDriveRootNames.contains($0.lastPathComponent) }
        guard let liveRoot = liveRoots.first else { return nil }

        var remapped = liveRoot
        for component in parts.dropFirst(2) {
            remapped.appendPathComponent(component)
        }
        return remapped.standardizedFileURL.path
    }

    private static func googleDriveRoots(in accountFolder: URL, fileManager: FileManager) -> [URL] {
        var roots: [URL] = []
        for name in googleDriveRootNames {
            let candidate = accountFolder.appendingPathComponent(name, isDirectory: true)
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
                roots.append(candidate)
            }
        }
        if roots.isEmpty,
           let children = try? fileManager.contentsOfDirectory(
            at: accountFolder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
           ) {
            let visibleDirs = children.filter { url in
                (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            }
            if visibleDirs.count == 1 {
                roots.append(visibleDirs[0])
            }
        }
        roots.append(accountFolder)
        return roots
    }

    private static func oneDriveCandidateURLs(home: URL, fileManager: FileManager) -> [URL] {
        var urls: [URL] = []
        let cloudStorage = home.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        if let children = try? fileManager.contentsOfDirectory(
            at: cloudStorage,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            let sortedChildren = children
                .filter { $0.lastPathComponent.hasPrefix("OneDrive") }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            urls.append(contentsOf: sortedChildren)
        }
        urls.append(contentsOf: [
            home.appendingPathComponent("Library/CloudStorage/OneDrive", isDirectory: true),
            home.appendingPathComponent("OneDrive", isDirectory: true),
        ])
        return urls
    }
}
