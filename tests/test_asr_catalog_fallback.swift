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

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
