import AVFoundation
import Foundation
import Speech

private struct TimedSegment: Codable {
    let start: Double
    let end: Double
    let text: String
}

private struct ASRCatalog: Decodable {
    let version: Int
    let languages: [ASRLanguage]
    let models: [ASRModel]
}

private struct ASRLanguage: Decodable {
    let id: String
    let title: String
    let isoCode: String
    let qwenName: String?
    let appleLocale: String?
    let defaultModelId: String
    let legacyAliases: [String]
}

private struct ASRModel: Decodable {
    let id: String
    let name: String
    let runtime: String
}

@main
struct TranscribeRecording {
    static var rootPath: String { LectureNotesPaths.projectRootURL.path }
    static var catalogPath: String { LectureNotesPaths.catalogFileURL.path }
    static var dispatcherPath: String { LectureNotesPaths.helperPath("asr-transcribe") }

    static func main() async {
        let parsed = parseArguments(Array(CommandLine.arguments.dropFirst()))
        guard let config = parsed else {
            fputs("Usage: transcribe-recording <audio-file> [output-text-file] [locale-id] [--model <model-id>]\n", stderr)
            exit(2)
        }

        let inputURL = URL(fileURLWithPath: config.audioPath)
        let outputURL: URL
        if let out = config.outputPath {
            outputURL = URL(fileURLWithPath: out)
        } else {
            outputURL = inputURL.deletingPathExtension().appendingPathExtension("txt")
        }

        do {
            let catalog = try loadCatalog()
            let requestedLocale = config.localeId ?? "en-US"
            let resolvedLanguage = resolveLanguage(in: catalog, identifier: requestedLocale)
            let canonicalLocaleId = resolvedLanguage?.id ?? requestedLocale
            let modelId = config.modelId ?? resolvedLanguage?.defaultModelId ?? defaultFallbackModel(for: requestedLocale)

            if modelId == "apple-speech" {
                let appleLocale = resolvedLanguage?.appleLocale ?? requestedLocale
                let result = try await transcribe(fileURL: inputURL, localeIdentifier: appleLocale)
                try result.text.write(to: outputURL, atomically: true, encoding: .utf8)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: outputURL.path)
                let sidecarURL = URL(fileURLWithPath: outputURL.path + ".segments.json")
                if !result.segments.isEmpty {
                    if let data = try? JSONEncoder().encode(result.segments) {
                        try? data.write(to: sidecarURL, options: .atomic)
                        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: sidecarURL.path)
                    }
                } else {
                    try? FileManager.default.removeItem(at: sidecarURL)
                }
                print(result.text)
                print("Saved transcript: \(outputURL.path)")
            } else {
                _ = try runASRDispatcher(
                    inputURL: inputURL,
                    outputURL: outputURL,
                    modelId: modelId,
                    localeId: canonicalLocaleId
                )
            }
            fputs("Used locale: \(canonicalLocaleId) (model: \(modelId))\n", stderr)
        } catch {
            fputs("Error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private struct CLIArguments {
        let audioPath: String
        let outputPath: String?
        let localeId: String?
        let modelId: String?
    }

    private static func parseArguments(_ args: [String]) -> CLIArguments? {
        var positionals: [String] = []
        var modelId: String?
        var i = 0
        while i < args.count {
            let arg = args[i]
            if arg == "--model" {
                guard i + 1 < args.count else { return nil }
                let value = args[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !value.hasPrefix("-") else { return nil }
                modelId = value
                i += 2
            } else if arg.hasPrefix("--model=") {
                let value = String(arg.dropFirst("--model=".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !value.hasPrefix("-") else { return nil }
                modelId = value
                i += 1
            } else if arg.hasPrefix("-") {
                return nil
            } else {
                positionals.append(arg)
                i += 1
            }
        }
        guard (1...3).contains(positionals.count) else { return nil }
        return CLIArguments(
            audioPath: positionals[0],
            outputPath: positionals.count >= 2 ? positionals[1] : nil,
            localeId: positionals.count >= 3 ? positionals[2] : nil,
            modelId: modelId
        )
    }

    private static func loadCatalog() throws -> ASRCatalog {
        let url = URL(fileURLWithPath: catalogPath)
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(ASRCatalog.self, from: data)
    }

    private static func resolveLanguage(in catalog: ASRCatalog, identifier: String) -> ASRLanguage? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = catalog.languages.first(where: { $0.id == trimmed }) {
            return exact
        }
        if let aliasMatch = catalog.languages.first(where: { $0.legacyAliases.contains(trimmed) }) {
            return aliasMatch
        }
        let normalized = trimmed.lowercased().replacingOccurrences(of: "-", with: "_")
        return catalog.languages.first { lang in
            lang.id.lowercased().replacingOccurrences(of: "-", with: "_") == normalized ||
            lang.legacyAliases.contains { $0.lowercased().replacingOccurrences(of: "-", with: "_") == normalized }
        }
    }

    private static func defaultFallbackModel(for localeIdentifier: String) -> String {
        if localeIdentifier == "qwen_yue_en" { return "qwen3-asr-1.7b-yue-hk" }
        let normalized = localeIdentifier.lowercased().replacingOccurrences(of: "-", with: "_")
        if normalized == "en_us" { return "granite-5.0-2b" }
        return "apple-speech"
    }

    private static func isCloudModel(id: String) -> Bool {
        let urls = [
            URL(fileURLWithPath: catalogPath),
            LectureNotesPaths.customModelsFileURL,
        ]
        for url in urls {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            if (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink {
                continue
            }
            guard let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else {
                continue
            }
            if let match = models.first(where: { ($0["id"] as? String) == id }) {
                return (match["kind"] as? String) == "cloud"
            }
        }
        return false
    }

    /// Calls the local asr-transcribe helper, forwarding cloud BYOK env vars only for cloud models.
    static func runASRDispatcher(inputURL: URL, outputURL: URL, modelId: String, localeId: String) throws -> String {
        guard !dispatcherPath.isEmpty, FileManager.default.isExecutableFile(atPath: dispatcherPath) else {
            throw NSError(
                domain: "TranscribeRecording",
                code: 10,
                userInfo: [NSLocalizedDescriptionKey: "ASR dispatcher missing or not executable: \(dispatcherPath)"]
            )
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: dispatcherPath)
        process.arguments = [inputURL.path, outputURL.path, "--model", modelId, "--locale", localeId]
        var env = ProcessInfo.processInfo.environment
        if !isCloudModel(id: modelId) {
            env.removeValue(forKey: "LECTURE_NOTES_ASR_API_KEY")
            env.removeValue(forKey: "LECTURE_NOTES_CUSTOM_BASE_URL")
            env.removeValue(forKey: "LECTURE_NOTES_CUSTOM_MODEL")
        }
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.standardError
        defer { try? pipe.fileHandleForReading.close() }
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(data: data, encoding: .utf8) ?? ""
        if process.terminationStatus != 0 {
            throw NSError(
                domain: "TranscribeRecording",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: "Transcription failed for model \(modelId) (status \(process.terminationStatus))."]
            )
        }
        fputs(output, stdout)
        fflush(stdout)
        if FileManager.default.fileExists(atPath: outputURL.path),
           let saved = try? String(contentsOf: outputURL, encoding: .utf8) {
            return saved.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let lines = output.split(separator: "\n").map(String.init)
        if let lastSavedIdx = lines.lastIndex(where: { $0.hasPrefix("Saved transcript:") }), lastSavedIdx > 0 {
            return lines[..<lastSavedIdx].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    fileprivate static func transcribe(fileURL: URL, localeIdentifier: String) async throws -> (text: String, segments: [TimedSegment]) {
        guard SpeechTranscriber.isAvailable else {
            throw NSError(domain: "TranscribeRecording", code: 1, userInfo: [NSLocalizedDescriptionKey: "On-device SpeechTranscriber is not available on this Mac."])
        }

        let locale = Locale(identifier: localeIdentifier)
        let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale)
        guard let supported else {
            throw NSError(domain: "TranscribeRecording", code: 2, userInfo: [NSLocalizedDescriptionKey: "Locale \(localeIdentifier) is not supported by the on-device transcriber."])
        }
        fputs("Resolved locale: \(supported.identifier) (requested \(localeIdentifier))\n", stderr)

        let transcriber = SpeechTranscriber(locale: supported, preset: .transcription)
        let status = await AssetInventory.status(forModules: [transcriber])
        fputs("Speech model status: \(status)\n", stderr)
        if status != .installed {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                fputs("Installing Apple on-device speech model...\n", stderr)
                try await request.downloadAndInstall()
            } else if status == .unsupported {
                throw NSError(domain: "TranscribeRecording", code: 3, userInfo: [NSLocalizedDescriptionKey: "On-device speech model is unsupported for \(supported.identifier)."])
            }
        }

        let audioFile = try AVAudioFile(forReading: fileURL)
        let analyzer = try await SpeechAnalyzer(
            inputAudioFile: audioFile,
            modules: [transcriber],
            finishAfterFile: true
        )

        let (pieces, segments): ([String], [TimedSegment]) = try await withThrowingTaskGroup(of: ([String], [TimedSegment])?.self) { group in
            group.addTask {
                var collectedPieces: [String] = []
                var collectedSegments: [TimedSegment] = []
                for try await result in transcriber.results {
                    try Task.checkCancellation()
                    if result.isFinal {
                        let piece = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !piece.isEmpty {
                            collectedPieces.append(piece)
                            let start = result.range.start.seconds
                            let end = result.range.end.seconds
                            if start.isFinite && end.isFinite && start >= 0 && end > start {
                                collectedSegments.append(TimedSegment(start: start, end: end, text: piece))
                            }
                        }
                    }
                }
                return (collectedPieces, collectedSegments)
            }
            group.addTask {
                try await analyzer.finalizeAndFinishThroughEndOfInput()
                return nil
            }

            var out: ([String], [TimedSegment]) = ([], [])
            do {
                for try await value in group {
                    if let value {
                        out = value
                    }
                }
            } catch {
                group.cancelAll()
                await analyzer.cancelAndFinishNow()
                throw error
            }
            return out
        }

        let text = pieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return ("(no speech recognized)", [])
        }
        return (text, segments)
    }
}
