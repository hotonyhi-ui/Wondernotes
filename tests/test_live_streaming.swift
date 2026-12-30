import AVFoundation
import Foundation

@main
struct LiveStreamingTests {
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
        testAssembler()
        testPCMWriter()
        testLiveModelSelection()
        testNemotronLiveSelection()
        testGeminiLiveCatalog()
        testRealtimeRepoSuggestion()
        testPCMWriterDeinitClosesFD()
        testDownloaderDeallocatesWithoutRetainCycle()
        testHuggingFaceInspectorValidation()
        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }

    private static func testAssembler() {
        var assembler = LiveCaptionAssembler()
        assembler.replacePartial("hel")
        assembler.replacePartial("hello")
        expect(assembler.displayText == "hello", "volatile text replaces the open guess")
        assembler.commitFinal(start: 0, end: 1.2, text: "hello")
        expect(assembler.partial.isEmpty, "a final clears the open guess")
        expect(assembler.segments.count == 1, "one committed segment")
        expect(assembler.displayText == "hello", "display is the committed line")

        assembler.appendPartial("wor")
        assembler.appendPartial("ld")
        expect(assembler.displayText == "hello world", "token deltas append after committed text")
        assembler.commitFinal(start: 1.2, end: 2.0, text: "world")
        expect(assembler.displayText == "hello world", "final replaces the delta guess")
        expect(assembler.segments.count == 2, "second segment committed")

        assembler.commitFinal(start: 2, end: 2, text: "   ")
        expect(assembler.segments.count == 2, "blank final does not add a segment")
        assembler.commitFinal(start: 3, end: 3, text: "tail")
        expect(assembler.segments.count == 3, "zero-length final still commits")
        if let last = assembler.segments.last {
            expect(last.end > last.start, "zero-length final gets a positive span, end=\(last.end) start=\(last.start)")
        } else {
            expect(false, "missing tail segment")
        }

        assembler.apply(.partialReplace("next"))
        expect(assembler.displayText == "hello world tail next", "apply replace partial")
        assembler.apply(.finalSegment(start: 4, end: 5, text: "next"))
        expect(assembler.segments.count == 4, "apply final segment")
        assembler.apply(.ready)
        expect(assembler.segments.count == 4, "ready event does not change committed segments")
        expect(assembler.partial.isEmpty, "ready event does not change partial text")
        assembler.apply(.failed("ignored"))
        expect(assembler.segments.count == 4, "failure event does not change captions")
    }

    private static func testPCMWriter() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-pcm-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let recording = tmp.appendingPathComponent("lecture.m4a")
        guard let writer = LivePCMWriter(alongside: recording) else {
            expect(false, "PCM sidecar should open")
            return
        }
        expect(writer.url.lastPathComponent == "lecture.pcm", "sidecar sits beside the recording")

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 48_000,
            channels: 2,
            interleaved: false
        ), let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800) else {
            expect(false, "could not build a 48 kHz buffer")
            writer.close()
            return
        }
        buffer.frameLength = 4800
        if let channels = buffer.floatChannelData {
            for channel in 0..<2 {
                for index in 0..<4800 {
                    channels[channel][index] = 0.5
                }
            }
        }
        writer.append(buffer: buffer)
        writer.close()

        guard let data = try? Data(contentsOf: writer.url) else {
            expect(false, "PCM sidecar should be readable")
            return
        }
        expect(data.count % 2 == 0, "PCM16 sidecar length stays even, count=\(data.count)")
        let sampleCount = data.count / 2
        expect(sampleCount > 800 && sampleCount < 2200, "0.1s of 48 kHz audio becomes about 1600 samples at 16 kHz, got \(sampleCount)")
        var peak: Int32 = 0
        data.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for sample in samples {
                peak = max(peak, abs(Int32(sample)))
            }
        }
        expect(peak > 1000, "constant 0.5 input should survive resampling, peak=\(peak)")
    }

    private static func testLiveModelSelection() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-live-model-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let catalogURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("asr-catalog.json")
        let modelsRoot = tmp.appendingPathComponent("models", isDirectory: true)
        let voxtralDir = modelsRoot.appendingPathComponent("voxtral-mini-4b-rt", isDirectory: true)
        try? FileManager.default.createDirectory(at: voxtralDir, withIntermediateDirectories: true)
        let weight = voxtralDir.appendingPathComponent("Voxtral-Mini-4B-Realtime-2602-Q4_K_M.gguf")
        let mmproj = voxtralDir.appendingPathComponent("mmproj-Voxtral-Mini-4B-Realtime-2602-Q8_0.gguf")
        try? Data([0x01]).write(to: weight)
        try? Data([0x01]).write(to: mmproj)

        let customDir = modelsRoot.appendingPathComponent("custom-rt", isDirectory: true)
        try? FileManager.default.createDirectory(at: customDir, withIntermediateDirectories: true)
        try? Data([0x02]).write(to: customDir.appendingPathComponent("custom-realtime.gguf"))
        let customURL = tmp.appendingPathComponent("custom-asr-models.json")
        let customJSON = """
        {"version":1,"models":[{"id":"custom-realtime","name":"Custom Realtime","shortName":"Custom RT","kind":"local","runtime":"llama_realtime","provider":null,"apiModel":null,"serverKey":"custom-realtime","port":8199,"modelDir":"custom-rt","promptStyle":null,"chunkSeconds":null,"files":[{"filename":"custom-realtime.gguf","role":"model","url":null,"sizeBytes":1,"sha256":null}],"supportedLanguages":["*"],"fastLiveEligible":false,"diskSizeBytes":1,"downloadable":false,"summary":"downloaded streaming model"}]}
        """
        try? customJSON.write(to: customURL, atomically: true, encoding: .utf8)

        let catalog = ASRModelCatalog(
            catalogURL: catalogURL,
            modelsRootURL: modelsRoot,
            customModelsFileURL: customURL
        )
        let suite = "lecturenotes.live.stream.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AppSettings(defaults: defaults)
        settings.useFastLocalModelForLivePreview = true
        settings.setSelectedModelID("voxtral-mini-4b-rt", for: "en_US")

        let live = catalog.resolveEffectiveLiveModel(for: "en_US", settings: settings)
        expect(live.id == "voxtral-mini-4b-rt", "selected realtime model stays on the live line, got \(live.id)")
        expect(live.isNativeStreaming, "voxtral is a native streaming model")

        let choices = catalog.livePreviewChoices()
        expect(choices.contains { $0.id == "voxtral-mini-4b-rt" }, "built-in realtime model is a live preview choice")
        expect(choices.contains { $0.id == "custom-realtime" }, "downloaded realtime model is a live preview choice")
        expect(!catalog.fastLocalLiveModels().contains { $0.id == "custom-realtime" }, "a large streaming download is not treated as a small fast chunk model")

        settings.setSelectedModelID("custom-realtime", for: "en_US")
        let customLive = catalog.resolveEffectiveLiveModel(for: "en_US", settings: settings)
        expect(customLive.id == "custom-realtime", "downloaded streaming model is used for live captions, got \(customLive.id)")
    }

    private static func testNemotronLiveSelection() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-nemo-live-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let catalogURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("asr-catalog.json")
        let modelsRoot = tmp.appendingPathComponent("models", isDirectory: true)
        let englishDir = modelsRoot.appendingPathComponent("nemotron-speech-streaming-en-0.6b", isDirectory: true)
        let multiDir = modelsRoot.appendingPathComponent("nemotron-3.5-asr-streaming-0.6b", isDirectory: true)
        try? FileManager.default.createDirectory(at: englishDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: multiDir, withIntermediateDirectories: true)
        try? Data([0x01]).write(to: englishDir.appendingPathComponent("nemotron-speech-streaming-en-0.6b.q8_0.gguf"))
        try? Data([0x01]).write(to: multiDir.appendingPathComponent("nemotron-3.5-asr-streaming-0.6b.q8_0.gguf"))

        let catalog = ASRModelCatalog(
            catalogURL: catalogURL,
            modelsRootURL: modelsRoot,
            customModelsFileURL: tmp.appendingPathComponent("custom-asr-models.json")
        )
        let suite = "lecturenotes.nemo.live.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AppSettings(defaults: defaults)
        settings.useFastLocalModelForLivePreview = true

        settings.setSelectedModelID("nemotron-speech-streaming-en-0.6b", for: "en_US")
        let english = catalog.resolveEffectiveLiveModel(for: "en_US", settings: settings)
        expect(english.id == "nemotron-speech-streaming-en-0.6b", "selected Nemotron English model stays on the live line, got \(english.id)")
        expect(english.isNativeStreaming, "Nemotron English is a native streaming model")
        expect(english.runtime == "nemo_speech", "Nemotron English uses the NeMo runtime")

        settings.setSelectedModelID("nemotron-3.5-asr-streaming-0.6b", for: "zh_TW")
        let mandarin = catalog.resolveEffectiveLiveModel(for: "zh_TW", settings: settings)
        expect(mandarin.id == "nemotron-3.5-asr-streaming-0.6b", "selected Nemotron 3.5 model stays on the live line, got \(mandarin.id)")
        expect(catalog.model(id: "nemotron-3.5-asr-streaming-0.6b")?.supports(languageID: "yue_HK") == false, "Nemotron 3.5 does not list Cantonese")

        let choices = catalog.livePreviewChoices()
        expect(choices.contains { $0.id == "nemotron-speech-streaming-en-0.6b" }, "Nemotron English is a live preview choice")
        expect(choices.contains { $0.id == "nemotron-3.5-asr-streaming-0.6b" }, "Nemotron 3.5 is a live preview choice")
    }

    private static func testGeminiLiveCatalog() {
        let catalogURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("asr-catalog.json")
        let catalog = ASRModelCatalog(
            catalogURL: catalogURL,
            modelsRootURL: FileManager.default.temporaryDirectory.appendingPathComponent("ln-gemini-live-models", isDirectory: true),
            customModelsFileURL: FileManager.default.temporaryDirectory.appendingPathComponent("ln-gemini-live-custom.json")
        )
        let live = catalog.model(id: "gemini-transcribe-live-1")
        expect(live != nil, "Gemini Live Transcribe 1 is in the catalog")
        expect(live?.name == "Gemini Live Transcribe 1", "Gemini Live catalog name is shown")
        expect(live?.runtime == "cloud_gemini_live", "Gemini Live uses the Live API runtime")
        expect(live?.apiModel == "gemini-transcribe-live-1", "Gemini Live uses the confirmed Google model id")
        expect(live?.isCloud == true, "Gemini Live is a cloud model")
        expect(live?.isNativeStreaming == true, "Gemini Live is a native streaming model")
        expect(live?.supports(languageID: "en_US") == true, "Gemini Live is available for English")
        expect(catalog.model(id: "gemini-2.5-flash")?.runtime == "cloud_gemini", "Gemini 2.5 Flash stays on the batch runtime")
        expect(catalog.model(id: "gemini-2.5-pro")?.runtime == "cloud_gemini", "Gemini 2.5 Pro stays on the batch runtime")
        let compatible = catalog.models(compatibleWith: "en_US")
        expect(compatible.contains { $0.id == "gemini-transcribe-live-1" }, "Gemini Live appears in the English model list")
    }

    private static func testRealtimeRepoSuggestion() {
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "fishaudio/realtime1-mini-thinker", firstFile: nil).runtime == "llama_realtime",
            "Fish Audio Realtime1 suggests the realtime runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "LiquidAI/LFM3-Audio-2B-GGUF", firstFile: nil).runtime == "llama_realtime",
            "LFM3-Audio suggests the realtime runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "ggml-org/Voxtral-Mini-4B-Realtime-2602-GGUF", firstFile: nil).runtime == "llama_realtime",
            "Voxtral Realtime suggests the realtime runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "nvidia/nemotron-3.5-asr-streaming-0.6b", firstFile: nil).runtime == "nemo_speech",
            "a Nemotron ASR repo suggests the NeMo runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "nvidia/nemotron-speech-streaming-en-0.6b", firstFile: nil).runtime == "nemo_speech",
            "the English Nemotron streaming repo suggests the NeMo runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "ggml-org/Qwen3-ASR-0.6B-GGUF", firstFile: nil).runtime == "llama_chat",
            "Qwen3-ASR stays on the chat runtime"
        )
        expect(
            HuggingFaceModelInspector.suggestRuntime(repoID: "ggml-org/cohere-transcribe-2.0-GGUF", firstFile: nil).runtime == "llama_audio_transcriptions",
            "Cohere stays on the transcriptions runtime"
        )
    }

    private static func testPCMWriterDeinitClosesFD() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-pcm-fd-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let beforeFDs = (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0
        autoreleasepool {
            let rec = tmp.appendingPathComponent("leak-check.m4a")
            let writer = LivePCMWriter(alongside: rec)
            expect(writer != nil, "LivePCMWriter opens sidecar")
            // Intentionally drop without calling close()
        }
        let afterFDs = (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0
        expect(afterFDs <= beforeFDs, "LivePCMWriter deinit closes file descriptor (before=\(beforeFDs), after=\(afterFDs))")

        let rec2 = tmp.appendingPathComponent("perm-check.m4a")
        if let writer2 = LivePCMWriter(alongside: rec2) {
            writer2.close()
            let attrs = try? FileManager.default.attributesOfItem(atPath: writer2.url.path)
            let perms = (attrs?[.posixPermissions] as? NSNumber)?.intValue
            expect(perms == 0o600, "LivePCMWriter enforces 0o600 permissions, got \(String(describing: perms))")
        }
    }

    private static func testDownloaderDeallocatesWithoutRetainCycle() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-dl-cycle-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let catalogURL = tmp.appendingPathComponent("empty.json")
        try? Data(#"{"version":1,"languages":[],"models":[]}"#.utf8).write(to: catalogURL)
        let catalog = ASRModelCatalog(
            catalogURL: catalogURL,
            modelsRootURL: tmp.appendingPathComponent("models", isDirectory: true),
            customModelsFileURL: tmp.appendingPathComponent("custom.json")
        )
        let model = ASRModelSpec(
            id: "cycle-test", name: "Cycle Test", shortName: "Cycle", kind: .local,
            runtime: "whisper_cpp", provider: nil, apiModel: nil, serverKey: nil, port: nil,
            modelDir: "cycle-test", promptStyle: nil, chunkSeconds: nil,
            files: [ASRModelFileSpec(filename: "m.bin", role: "model", url: "https://huggingface.co/o/r/resolve/main/m.bin", sizeBytes: 100, sha256: nil)],
            supportedLanguages: ["*"], fastLiveEligible: true, diskSizeBytes: 100, downloadable: true, summary: "test"
        )

        weak var weakIdleDownloader: ASRModelDownloader?
        autoreleasepool {
            let idleDownloader = ASRModelDownloader(catalog: catalog)
            weakIdleDownloader = idleDownloader
        }
        expect(weakIdleDownloader == nil, "idle ASRModelDownloader deallocates cleanly without initializing session in deinit")

        weak var weakDownloader: ASRModelDownloader?
        autoreleasepool {
            let downloader = ASRModelDownloader(catalog: catalog)
            weakDownloader = downloader
            downloader.download(model: model)
            Thread.sleep(forTimeInterval: 0.05)
            downloader.cancel(modelID: model.id)
        }
        Thread.sleep(forTimeInterval: 0.05)
        expect(weakDownloader == nil, "ASRModelDownloader does not leak via URLSession delegate retain cycle")

        expect(ASRModelDownloader.isSafeRedirectURL(URL(string: "https://fc-cdn.huggingface.co/model.gguf")!),
               "isSafeRedirectURL allows HTTPS domain names starting with fc")
        expect(ASRModelDownloader.isSafeRedirectURL(URL(string: "https://fd-edge.huggingface.co/model.gguf")!),
               "isSafeRedirectURL allows HTTPS domain names starting with fd")
        expect(!ASRModelDownloader.isSafeRedirectURL(URL(string: "https://[fc00::1]/model.gguf")!),
               "isSafeRedirectURL blocks IPv6 ULA fc00::/7")
        expect(!ASRModelDownloader.isSafeRedirectURL(URL(string: "https://[::ffff:127.0.0.1]/model.gguf")!),
               "isSafeRedirectURL blocks IPv4-mapped IPv6 loopback")
        for blocked in [
            "https://[::]/model.gguf",
            "https://[0:0:0:0:0:0:0:0]/model.gguf",
            "https://[0000::1]/model.gguf",
            "https://[0:0:0:0:0:ffff:127.0.0.1]/model.gguf",
            "https://[0:0:0:0:0:ffff:169.254.169.254]/model.gguf",
            "https://[fe81::1]/model.gguf",
            "https://localhost./model.gguf",
            "https://2130706433/model.gguf",
            "https://0x7f000001/model.gguf",
            "https://0177.0.0.1/model.gguf",
            "https://[::ffff:0:169.254.169.254]/model.gguf",
            "https://[::ffff:0:127.0.0.1]/model.gguf",
            "https://[2002:a9fe:a9fe::1]/model.gguf",
            "https://[2002:7f00:1::1]/model.gguf",
            "https://[2001::1]/model.gguf",
            "https://api.example.com:65536/model.gguf",
            "https://api.example.com:0/model.gguf",
        ] {
            if let url = URL(string: blocked) {
                expect(!ASRModelDownloader.isSafeRedirectURL(url),
                       "isSafeRedirectURL blocks obfuscated/special redirect host: \(blocked)")
            }
        }
    }

    private static func testHuggingFaceInspectorValidation() {
        expect(
            HuggingFaceModelInspector.normalizeRepoID("https://user:pass@huggingface.co/owner/repo") == nil,
            "normalizeRepoID rejects URLs with embedded credentials"
        )
        expect(
            HuggingFaceModelInspector.normalizeRepoID("huggingface.co/owner/repo") == "owner/repo",
            "normalizeRepoID strips schemeless huggingface.co host prefix"
        )
        let badFilenameJSON = """
        {"siblings":[{"rfilename":"subdir/ .gguf","size":100},{"rfilename":"good-Q4_K_M.gguf","size":200}]}
        """
        if let parsed = try? HuggingFaceModelInspector.parseInspectionResponse(data: Data(badFilenameJSON.utf8), repoID: "owner/repo") {
            expect(parsed.ggufWeights.count == 1 && parsed.ggufWeights[0].rfilename == "good-Q4_K_M.gguf",
                   "parseInspectionResponse skips filenames with whitespace-padded segments")
        } else {
            expect(false, "parseInspectionResponse parses valid weight alongside invalid segment")
        }
    }
}
