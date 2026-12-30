import Foundation

@main
struct ASRCatalogFallbackTests {
    private static var passed = 0
    private static var failed = 0

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message)\n", stderr)
        }
    }

    static func main() {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ln-asr-catalog-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let catalogURL = tmpDir.appendingPathComponent("empty-catalog.json")
        let emptyJSON = """
        {"version":1,"languages":[],"models":[]}
        """
        try? emptyJSON.write(to: catalogURL, atomically: true, encoding: .utf8)

        let catalog = ASRModelCatalog(
            catalogURL: catalogURL,
            modelsRootURL: tmpDir.appendingPathComponent("models", isDirectory: true),
            customModelsFileURL: tmpDir.appendingPathComponent("custom-asr-models.json")
        )
        expect(catalog.models.isEmpty, "empty catalog loads with no models")

        let suite = "lecturenotes.asr.catalog.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AppSettings(defaults: defaults)
        let resolved = catalog.resolveEffectiveFinalModel(for: "en_US", settings: settings)
        expect(!resolved.id.isEmpty, "empty catalog still resolves a fallback model")
        expect(resolved.id == "apple-speech", "empty catalog falls back to Apple Speech")

        let bundledCatalog = ASRModelCatalog(
            catalogURL: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("asr-catalog.json"),
            modelsRootURL: tmpDir.appendingPathComponent("missing-models", isDirectory: true),
            customModelsFileURL: tmpDir.appendingPathComponent("custom-asr-models.json")
        )
        if let granite = bundledCatalog.model(id: "granite-5.0-2b") {
            expect(granite.downloadable, "Granite Speech is downloadable when the files are missing")
            expect(granite.files.allSatisfy { $0.url?.contains("huggingface.co") == true }, "Granite Speech files have Hugging Face URLs")
            expect(!granite.summary.localizedCaseInsensitiveContains("pre-installed"), "Granite Speech is not labeled pre-installed")
        } else {
            expect(false, "bundled catalog includes Granite Speech")
        }
        if let cantonese = bundledCatalog.model(id: "qwen3-asr-1.7b-yue-hk") {
            expect(cantonese.downloadable, "Cantonese Qwen3-ASR is downloadable when the files are missing")
            expect(cantonese.files.allSatisfy { $0.url?.contains("huggingface.co") == true }, "Cantonese Qwen3-ASR files have Hugging Face URLs")
            expect(!cantonese.summary.localizedCaseInsensitiveContains("pre-installed"), "Cantonese Qwen3-ASR is not labeled pre-installed")
        } else {
            expect(false, "bundled catalog includes Cantonese Qwen3-ASR")
        }

        // Regression tests for custom model validation, persistence atomicity, and dangling symlinks.
        do {
            let regDir = tmpDir.appendingPathComponent("reg-catalog", isDirectory: true)
            let modelsRoot = regDir.appendingPathComponent("models", isDirectory: true)
            try? FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)

            // 1. Dangling symlink in modelsRoot must be rejected by modelDirectoryURL(for:)
            let danglingLink = modelsRoot.appendingPathComponent("dangling-model")
            try? FileManager.default.createSymbolicLink(atPath: danglingLink.path, withDestinationPath: regDir.appendingPathComponent("does-not-exist").path)
            let danglingSpec = ASRModelSpec(
                id: "dangling-model", name: "Dangling", shortName: "Dangling", kind: .local,
                runtime: "whisper_cpp", provider: nil, apiModel: nil, serverKey: nil, port: nil,
                modelDir: "dangling-model", promptStyle: nil, chunkSeconds: nil,
                files: [ASRModelFileSpec(filename: "m.bin", role: "model", url: "https://huggingface.co/o/r/resolve/main/m.bin", sizeBytes: 10, sha256: nil)],
                supportedLanguages: ["*"], fastLiveEligible: true, diskSizeBytes: 10, downloadable: true, summary: "test"
            )
            let customFile = regDir.appendingPathComponent("custom.json")
            let cat2 = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsRoot, customModelsFileURL: customFile)
            expect(cat2.modelDirectoryURL(for: danglingSpec) == nil, "broken symlink modelDir is rejected")
            let paddedSpec = ASRModelSpec(
                id: "  my-custom  ", name: "Custom", shortName: "Custom", kind: .local,
                runtime: "whisper_cpp", provider: nil, apiModel: nil, serverKey: nil, port: nil,
                modelDir: "my-custom", promptStyle: nil, chunkSeconds: nil,
                files: [ASRModelFileSpec(filename: "m.bin", role: "model", url: "https://huggingface.co/o/r/resolve/main/m.bin", sizeBytes: 10, sha256: nil)],
                supportedLanguages: ["*"], fastLiveEligible: true, diskSizeBytes: 10, downloadable: true, summary: "test"
            )
            try? cat2.addCustomModel(paddedSpec)
            expect(cat2.model(id: "my-custom") != nil, "addCustomModel normalizes whitespace around id")
            expect(cat2.customModels.count == 1 && cat2.customModels.first?.id == "my-custom", "stored custom model has trimmed id")

            // 3. Failed disk persistence must not leave unpersisted model in memory
            let blockingFile = regDir.appendingPathComponent("not-a-dir")
            try? Data("x".utf8).write(to: blockingFile)
            let unwritableCustomFile = blockingFile.appendingPathComponent("custom.json")
            let cat3 = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsRoot, customModelsFileURL: unwritableCustomFile)
            let transientSpec = ASRModelSpec(
                id: "transient-model", name: "Transient", shortName: "Transient", kind: .local,
                runtime: "whisper_cpp", provider: nil, apiModel: nil, serverKey: nil, port: nil,
                modelDir: "transient-model", promptStyle: nil, chunkSeconds: nil,
                files: [ASRModelFileSpec(filename: "m.bin", role: "model", url: "https://huggingface.co/o/r/resolve/main/m.bin", sizeBytes: 10, sha256: nil)],
                supportedLanguages: ["*"], fastLiveEligible: true, diskSizeBytes: 10, downloadable: true, summary: "test"
            )
            var didThrow = false
            do {
                try cat3.addCustomModel(transientSpec)
            } catch {
                didThrow = true
            }
            expect(didThrow, "addCustomModel throws when customModelsFileURL parent is not a directory")
            expect(cat3.model(id: "transient-model") == nil, "failed addCustomModel does not pollute in-memory catalog")

            // 4. Symlinked custom-asr-models.json and unsafe model id in JSON are rejected
            let outsideJSON = regDir.appendingPathComponent("outside.json")
            let validDoc = #"{"version":1,"models":[{"id":"evil-loaded","name":"E","shortName":"E","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":"evil","promptStyle":null,"chunkSeconds":null,"files":[{"filename":"m.bin","role":"model","url":"https://huggingface.co/o/r/resolve/main/m.bin","sizeBytes":10,"sha256":null}],"supportedLanguages":["*"],"fastLiveEligible":true,"diskSizeBytes":10,"downloadable":true,"summary":"t"}]}"#
            try? Data(validDoc.utf8).write(to: outsideJSON)
            let symlinkCustom = regDir.appendingPathComponent("symlink-custom.json")
            try? FileManager.default.createSymbolicLink(at: symlinkCustom, withDestinationURL: outsideJSON)
            let cat4 = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsRoot, customModelsFileURL: symlinkCustom)
            expect(cat4.model(id: "evil-loaded") == nil, "symlinked custom-asr-models.json is ignored")

            let unsafeIDFile = regDir.appendingPathComponent("unsafe-id.json")
            let unsafeDoc = #"{"version":1,"models":[{"id":"../escape","name":"E","shortName":"E","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":null,"promptStyle":null,"chunkSeconds":null,"files":[],"supportedLanguages":["*"],"fastLiveEligible":true,"diskSizeBytes":0,"downloadable":false,"summary":"t"}]}"#
            try? Data(unsafeDoc.utf8).write(to: unsafeIDFile)
            let cat5 = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsRoot, customModelsFileURL: unsafeIDFile)
            expect(cat5.model(id: "../escape") == nil, "custom model with path-traversal id is rejected")

            // 5. Dotfile names (leading '.') are rejected for id, modelDir, and filename
            expect(!ASRModelCatalog.isSafeSinglePathComponent(".hidden"), "isSafeSinglePathComponent rejects leading dot")
            expect(!ASRModelCatalog.isSafeSinglePathComponent(".llama-server.key"), "isSafeSinglePathComponent rejects .llama-server.key")
            let dotfileJSON = """
            {"version":1,"models":[
              {"id":".dot-id","name":"D","shortName":"D","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":"okdir","promptStyle":null,"chunkSeconds":null,"files":[],"supportedLanguages":["*"],"fastLiveEligible":true,"diskSizeBytes":0,"downloadable":false,"summary":"t"},
              {"id":"ok-id-1","name":"D","shortName":"D","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":".hidden-dir","promptStyle":null,"chunkSeconds":null,"files":[],"supportedLanguages":["*"],"fastLiveEligible":true,"diskSizeBytes":0,"downloadable":false,"summary":"t"},
              {"id":"ok-id-2","name":"D","shortName":"D","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":"okdir2","promptStyle":null,"chunkSeconds":null,"files":[{"filename":".secret.bin","role":"model","url":"https://huggingface.co/o/r/resolve/main/m.bin","sizeBytes":10,"sha256":null}],"supportedLanguages":["*"],"fastLiveEligible":true,"diskSizeBytes":10,"downloadable":true,"summary":"t"}
            ]}
            """
            let dotfileURL = regDir.appendingPathComponent("dotfile-custom.json")
            try? Data(dotfileJSON.utf8).write(to: dotfileURL)
            let cat6 = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsRoot, customModelsFileURL: dotfileURL)
            expect(cat6.model(id: ".dot-id") == nil, "dotfile id is rejected")
            expect(cat6.model(id: "ok-id-1") == nil, "dotfile modelDir is rejected")
            expect(cat6.model(id: "ok-id-2") == nil, "dotfile filename is rejected")

            // 6. Non-shared catalog instance uses its own language alias table in supports(languageID:)
            let isolatedCatalogURL = regDir.appendingPathComponent("isolated-catalog.json")
            let isolatedJSON = """
            {
              "version": 1,
              "languages": [
                {"id":"klingon_TLH","title":"Klingon","isoCode":"tlh","qwenName":null,"appleLocale":null,"defaultModelId":"klingon-asr","pinnedByDefault":true,"legacyAliases":["tlh-custom-alias"]}
              ],
              "models": [
                {"id":"klingon-asr","name":"Klingon ASR","shortName":"Klingon","kind":"local","runtime":"whisper_cpp","provider":null,"apiModel":null,"serverKey":null,"port":null,"modelDir":"klingon","promptStyle":null,"chunkSeconds":null,"files":[{"filename":"k.bin","role":"model","url":"https://huggingface.co/o/r/resolve/main/k.bin","sizeBytes":10,"sha256":null}],"supportedLanguages":["klingon_TLH"],"fastLiveEligible":true,"diskSizeBytes":10,"downloadable":true,"summary":"t"}
              ]
            }
            """
            try? Data(isolatedJSON.utf8).write(to: isolatedCatalogURL)
            let isolatedCatalog = ASRModelCatalog(
                catalogURL: isolatedCatalogURL,
                modelsRootURL: modelsRoot,
                customModelsFileURL: regDir.appendingPathComponent("isolated-custom.json")
            )
            expect(isolatedCatalog.models(compatibleWith: "tlh-custom-alias").map(\.id) == ["klingon-asr"],
                   "isolated catalog resolves its own language alias in models(compatibleWith:)")
        }

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
