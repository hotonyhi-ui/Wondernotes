import Foundation

struct HFRepoFile: Equatable {
    let rfilename: String
    let sizeBytes: Int64
    let sha256: String?
    let downloadURL: String

    var lowerBasename: String {
        URL(fileURLWithPath: rfilename).lastPathComponent.lowercased()
    }

    var isMMProj: Bool {
        lowerBasename.hasSuffix(".gguf") && lowerBasename.contains("mmproj")
    }

    var isGGUFWeight: Bool {
        lowerBasename.hasSuffix(".gguf") && !lowerBasename.contains("mmproj")
    }

    var isWhisperBin: Bool {
        guard lowerBasename.hasSuffix(".bin") else { return false }
        let blocked = ["pytorch_model.bin", "training_args.bin", "optimizer.bin", "rng_state.bin", "scheduler.bin"]
        if blocked.contains(lowerBasename) {
            return false
        }
        return lowerBasename.hasPrefix("ggml-") || !lowerBasename.contains("shard")
    }

    var formattedSize: String {
        guard sizeBytes > 0 else { return "size unknown" }
        return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum CustomASRRuntimeOption: String, CaseIterable, Identifiable {
    case llamaAudioTranscriptions
    case llamaQwenASR
    case llamaGranite
    case llamaVoxtralRealtime
    case nemoSpeech
    case whisperCpp

    var id: String { rawValue }

    var runtime: String {
        switch self {
        case .llamaAudioTranscriptions: return "llama_audio_transcriptions"
        case .llamaQwenASR, .llamaGranite: return "llama_chat"
        case .llamaVoxtralRealtime: return "llama_realtime"
        case .nemoSpeech: return "nemo_speech"
        case .whisperCpp: return "whisper_cpp"
        }
    }

    var promptStyle: String? {
        switch self {
        case .llamaQwenASR: return "qwen_asr"
        case .llamaGranite: return "granite"
        case .llamaAudioTranscriptions, .llamaVoxtralRealtime, .nemoSpeech, .whisperCpp: return nil
        }
    }

    var isServerBacked: Bool {
        self != .whisperCpp
    }

    var chunkSeconds: Int? {
        switch self {
        case .llamaGranite: return 120
        case .llamaAudioTranscriptions, .llamaQwenASR, .llamaVoxtralRealtime: return 30
        case .nemoSpeech, .whisperCpp: return nil
        }
    }

    var displayLabel: String {
        switch self {
        case .llamaAudioTranscriptions: return "llama-server (/v1/audio/transcriptions — Cohere 2, general)"
        case .llamaQwenASR: return "llama-server (Qwen3-ASR format)"
        case .llamaGranite: return "llama-server (Granite Speech format)"
        case .llamaVoxtralRealtime: return "llama-server streaming (/v1/realtime)"
        case .nemoSpeech: return "NeMo-Speech.cpp streaming"
        case .whisperCpp: return "whisper.cpp (GGML .bin)"
        }
    }
}

struct HFRepoInspectionResult: Equatable {
    let repoID: String
    let ggufWeights: [HFRepoFile]
    let mmprojFiles: [HFRepoFile]
    let whisperBins: [HFRepoFile]
    let suggestedRuntime: CustomASRRuntimeOption

    var selectableWeightFiles: [HFRepoFile] {
        ggufWeights + whisperBins
    }

    func suggestedMMProj(for weight: HFRepoFile) -> HFRepoFile? {
        guard weight.isGGUFWeight, !mmprojFiles.isEmpty else { return nil }
        let weightLower = weight.lowerBasename
        let quantTokens = ["q8_0", "q6_k", "q5_k", "q5_0", "q4_k", "q4_0", "bf16", "f16"]
        for token in quantTokens where weightLower.contains(token) {
            if let exact = mmprojFiles.first(where: { $0.lowerBasename.contains(token) }) {
                return exact
            }
        }
        return mmprojFiles.first(where: { $0.lowerBasename.contains("q8_0") }) ?? mmprojFiles.first
    }
}

enum HuggingFaceInspectorError: LocalizedError {
    case invalidRepoInput
    case gatedOrPrivate
    case notFound
    case noSupportedFiles
    case httpError(Int)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidRepoInput:
            return "Enter a valid Hugging Face repo (e.g. owner/model-name) or huggingface.co URL."
        case .gatedOrPrivate:
            return "This Hugging Face repo is private or gated and requires access."
        case .notFound:
            return "Repository not found on Hugging Face."
        case .noSupportedFiles:
            return "No compatible .gguf or GGML .bin ASR model files were found in this repo."
        case .httpError(let code):
            return "Hugging Face API returned HTTP \(code)."
        case .invalidResponse:
            return "Could not parse the Hugging Face repository metadata."
        }
    }
}

enum HuggingFaceModelInspector {
    private static let repoPattern = try! NSRegularExpression(pattern: #"^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$"#)

    static func normalizeRepoID(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if let queryIdx = text.firstIndex(of: "?") {
            text = String(text[..<queryIdx])
        }
        if let hashIdx = text.firstIndex(of: "#") {
            text = String(text[..<hashIdx])
        }

        if let url = URL(string: text),
           let scheme = url.scheme?.lowercased(),
           scheme == "https" || scheme == "http" {
            guard url.user == nil, url.password == nil else {
                return nil
            }
            let host = (url.host ?? "").lowercased()
            guard host == "huggingface.co" || host == "www.huggingface.co" || host == "hf.co" else {
                return nil
            }
            let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            guard parts.count >= 2 else { return nil }
            text = "\(parts[0])/\(parts[1])"
        } else {
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            for hostPrefix in ["https://huggingface.co/", "http://huggingface.co/", "huggingface.co/", "www.huggingface.co/", "hf.co/"] {
                if text.lowercased().hasPrefix(hostPrefix) {
                    text = String(text.dropFirst(hostPrefix.count))
                    break
                }
            }
            let parts = text.split(separator: "/").map(String.init)
            guard parts.count >= 2 else { return nil }
            text = "\(parts[0])/\(parts[1])"
        }

        if text.hasSuffix(".git") {
            text = String(text.dropLast(4))
        }

        let finalParts = text.split(separator: "/").map(String.init)
        guard finalParts.count == 2,
              finalParts[0] != ".", finalParts[0] != "..",
              finalParts[1] != ".", finalParts[1] != ".." else {
            return nil
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard repoPattern.firstMatch(in: text, range: range) != nil else {
            return nil
        }
        return text
    }

    private final class HFRedirectDelegate: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            guard let url = request.url,
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  components.scheme?.lowercased() == "https",
                  components.user == nil,
                  components.password == nil,
                  let host = components.host?.lowercased(),
                  host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host == "hf.co" else {
                completionHandler(nil)
                return
            }
            completionHandler(request)
        }
    }

    static func inspect(repoInput: String) async throws -> HFRepoInspectionResult {
        guard let repoID = normalizeRepoID(repoInput) else {
            throw HuggingFaceInspectorError.invalidRepoInput
        }
        guard let encodedRepo = encodedRepoPath(repoID),
              let apiURL = URL(string: "https://huggingface.co/api/models/\(encodedRepo)?blobs=true") else {
            throw HuggingFaceInspectorError.invalidRepoInput
        }

        var request = URLRequest(url: apiURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 15.0
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15.0
        config.timeoutIntervalForResource = 15.0
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let delegate = HFRedirectDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw HuggingFaceInspectorError.invalidResponse
        }
        guard data.count <= 10 * 1024 * 1024 else {
            throw HuggingFaceInspectorError.invalidResponse
        }
        switch http.statusCode {
        case 200...299:
            return try parseInspectionResponse(data: data, repoID: repoID)
        case 401, 403:
            throw HuggingFaceInspectorError.gatedOrPrivate
        case 404:
            throw HuggingFaceInspectorError.notFound
        default:
            throw HuggingFaceInspectorError.httpError(http.statusCode)
        }
    }

    static func parseInspectionResponse(data: Data, repoID: String) throws -> HFRepoInspectionResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let siblings = root["siblings"] as? [[String: Any]] else {
            throw HuggingFaceInspectorError.invalidResponse
        }

        var ggufWeights: [HFRepoFile] = []
        var mmprojFiles: [HFRepoFile] = []
        var whisperBins: [HFRepoFile] = []

        for entry in siblings {
            guard let rfilename = entry["rfilename"] as? String else { continue }
            guard isSafeRelativeFilename(rfilename) else { continue }

            let lfs = entry["lfs"] as? [String: Any]
            let sizeBytes: Int64
            if let num = entry["size"] as? NSNumber {
                sizeBytes = max(0, num.int64Value)
            } else if let lfsSize = lfs?["size"] as? NSNumber {
                sizeBytes = max(0, lfsSize.int64Value)
            } else {
                sizeBytes = 0
            }

            let rawSha = (lfs?["sha256"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let sha256 = rawSha.flatMap { ASRModelCatalog.isValidSHA256($0) ? $0 : nil }
            guard let downloadURL = makeDownloadURL(repoID: repoID, rfilename: rfilename) else { continue }

            let file = HFRepoFile(
                rfilename: rfilename,
                sizeBytes: sizeBytes,
                sha256: sha256,
                downloadURL: downloadURL
            )
            if file.isMMProj {
                mmprojFiles.append(file)
            } else if file.isGGUFWeight {
                ggufWeights.append(file)
            } else if file.isWhisperBin {
                whisperBins.append(file)
            }
        }

        ggufWeights.sort { $0.rfilename.localizedStandardCompare($1.rfilename) == .orderedAscending }
        mmprojFiles.sort { $0.rfilename.localizedStandardCompare($1.rfilename) == .orderedAscending }
        whisperBins.sort { $0.rfilename.localizedStandardCompare($1.rfilename) == .orderedAscending }

        guard !ggufWeights.isEmpty || !whisperBins.isEmpty else {
            throw HuggingFaceInspectorError.noSupportedFiles
        }

        let suggested = suggestRuntime(
            repoID: repoID,
            firstFile: ggufWeights.first ?? whisperBins.first
        )
        return HFRepoInspectionResult(
            repoID: repoID,
            ggufWeights: ggufWeights,
            mmprojFiles: mmprojFiles,
            whisperBins: whisperBins,
            suggestedRuntime: suggested
        )
    }

    static func suggestRuntime(repoID: String, firstFile: HFRepoFile?) -> CustomASRRuntimeOption {
        if let file = firstFile, file.isWhisperBin {
            return .whisperCpp
        }
        let haystack = "\(repoID) \(firstFile?.rfilename ?? "")".lowercased()
        let repoName = repoID.lowercased()
        if repoName.contains("nemotron") && (repoName.contains("asr") || repoName.contains("speech-streaming")) {
            return .nemoSpeech
        }
        if haystack.contains("qwen3-asr") || haystack.contains("qwen3_asr") {
            return .llamaQwenASR
        }
        if haystack.contains("granite") {
            return .llamaGranite
        }
        if Self.looksLikeLlamaRealtime(haystack) {
            return .llamaVoxtralRealtime
        }
        if haystack.contains("cohere-transcribe") || haystack.contains("cohere_asr") {
            return .llamaAudioTranscriptions
        }
        return .llamaAudioTranscriptions
    }

    static func looksLikeLlamaRealtime(_ haystack: String) -> Bool {
        let text = haystack.lowercased()
        if text.contains("voxtral") && text.contains("realtime") {
            return true
        }
        if text.contains("realtime1") {
            return true
        }
        if (text.contains("fish-audio") || text.contains("fishaudio")) && text.contains("realtime") {
            return true
        }
        if text.contains("lfm3") && (text.contains("audio") || text.contains("omni")) {
            return true
        }
        return false
    }

    static func defaultDisplayName(repoID: String, weightFile: HFRepoFile) -> String {
        let stem = URL(fileURLWithPath: weightFile.rfilename).deletingPathExtension().lastPathComponent
        let cleaned = stem
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            return cleaned
        }
        return repoID.split(separator: "/").last.map(String.init) ?? repoID
    }

    static func buildModelSpec(
        repoID: String,
        displayName: String,
        weightFile: HFRepoFile,
        mmprojFile: HFRepoFile?,
        runtimeOption: CustomASRRuntimeOption,
        supportedLanguages: [String],
        catalog: ASRModelCatalog = .shared
    ) -> ASRModelSpec {
        let repoSlug = catalog.sanitizedFileComponent(repoID.replacingOccurrences(of: "/", with: "-")).lowercased()
        let fileStem = URL(fileURLWithPath: weightFile.rfilename).deletingPathExtension().lastPathComponent
        let fileSlug = catalog.sanitizedFileComponent(fileStem).lowercased()
        let baseID = "hf-\(repoSlug)-\(fileSlug)"
        let truncatedBase = baseID.count > 72 ? String(baseID.prefix(72)).trimmingCharacters(in: CharacterSet(charactersIn: "-")) : baseID

        var uniqueID = truncatedBase
        var suffix = 2
        while catalog.model(id: uniqueID) != nil {
            uniqueID = "\(truncatedBase)-\(suffix)"
            suffix += 1
        }

        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? defaultDisplayName(repoID: repoID, weightFile: weightFile) : trimmedName
        let shortName = finalName.count > 22 ? String(finalName.prefix(21)).trimmingCharacters(in: .whitespaces) + "…" : finalName

        let weightName = URL(fileURLWithPath: weightFile.rfilename).lastPathComponent
        var files: [ASRModelFileSpec] = [
            ASRModelFileSpec(
                filename: weightName,
                role: "model",
                url: weightFile.downloadURL,
                sizeBytes: weightFile.sizeBytes,
                sha256: weightFile.sha256
            )
        ]

        var totalBytes = max(0, weightFile.sizeBytes)
        if runtimeOption != .whisperCpp, runtimeOption != .nemoSpeech, let mmprojFile {
            let mmName = URL(fileURLWithPath: mmprojFile.rfilename).lastPathComponent
            files.append(
                ASRModelFileSpec(
                    filename: mmName,
                    role: "mmproj",
                    url: mmprojFile.downloadURL,
                    sizeBytes: mmprojFile.sizeBytes,
                    sha256: mmprojFile.sha256
                )
            )
            totalBytes += max(0, mmprojFile.sizeBytes)
        }

        let sizeSummary = totalBytes > 0
            ? ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            : "size unknown"
        let port = runtimeOption.isServerBacked ? catalog.nextAvailableLocalPort() : nil
        let serverKey = runtimeOption.isServerBacked ? uniqueID : nil
        let languages = supportedLanguages.isEmpty ? ["*"] : supportedLanguages
        let fastLive = (runtimeOption == .whisperCpp) || (totalBytes > 0 && totalBytes <= 1_200_000_000)

        return ASRModelSpec(
            id: uniqueID,
            name: finalName,
            shortName: shortName,
            kind: .local,
            runtime: runtimeOption.runtime,
            provider: nil,
            apiModel: nil,
            serverKey: serverKey,
            port: port,
            modelDir: uniqueID,
            promptStyle: runtimeOption.promptStyle,
            chunkSeconds: runtimeOption.chunkSeconds,
            files: files,
            supportedLanguages: languages,
            fastLiveEligible: fastLive,
            diskSizeBytes: totalBytes,
            downloadable: true,
            summary: "Custom Hugging Face model (\(repoID), \(sizeSummary))."
        )
    }

    private static func isSafeRelativeFilename(_ raw: String) -> Bool {
        guard !raw.isEmpty,
              raw.trimmingCharacters(in: .whitespacesAndNewlines) == raw,
              !raw.hasPrefix("/"),
              !raw.contains("\\"),
              !raw.contains("\0"),
              raw.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
            return false
        }
        let segments = raw.split(separator: "/", omittingEmptySubsequences: false)
        return !segments.contains("..") && !segments.contains(".") && !segments.contains("")
            && segments.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines) == String($0) }
    }

    private static func encodedRepoPath(_ repoID: String) -> String? {
        let parts = repoID.split(separator: "/").map(String.init)
        guard parts.count == 2 else { return nil }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let owner = parts[0].addingPercentEncoding(withAllowedCharacters: allowed),
              let name = parts[1].addingPercentEncoding(withAllowedCharacters: allowed) else {
            return nil
        }
        return "\(owner)/\(name)"
    }

    private static func makeDownloadURL(repoID: String, rfilename: String) -> String? {
        guard let repoPath = encodedRepoPath(repoID) else { return nil }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        let encodedParts = rfilename.split(separator: "/").compactMap {
            String($0).addingPercentEncoding(withAllowedCharacters: allowed)
        }
        guard !encodedParts.isEmpty else { return nil }
        return "https://huggingface.co/\(repoPath)/resolve/main/\(encodedParts.joined(separator: "/"))"
    }
}
