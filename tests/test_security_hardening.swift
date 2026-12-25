import AppKit
import Foundation

@main
struct SecurityHardeningTests {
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

    static func main() throws {
        let fm = FileManager.default
        let tmpRoot = fm.temporaryDirectory.appendingPathComponent("ln-sec-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpRoot) }

        // 1. ASRModelCatalog rejects traversal, ".", http://, and non-HuggingFace hosts on load.
        let catalogURL = tmpRoot.appendingPathComponent("asr-catalog.json")
        let modelsDir = tmpRoot.appendingPathComponent("models", isDirectory: true)
        let customURL = tmpRoot.appendingPathComponent("custom-asr-models.json")
        try Data(#"{"version":1,"languages":[],"models":[]}"#.utf8).write(to: catalogURL)
        try fm.createDirectory(at: modelsDir, withIntermediateDirectories: true)

        func modelJSON(id: String, dir: String, file: String, url: String) -> String {
            """
            {"id":"\(id)","name":"T","shortName":"T","kind":"local","runtime":"llama_audio_transcriptions","provider":null,"apiModel":null,"serverKey":"\(id)","port":8195,"modelDir":"\(dir)","promptStyle":null,"chunkSeconds":30,"files":[{"filename":"\(file)","role":"model","url":"\(url)","sizeBytes":10,"sha256":null}],"supportedLanguages":["*"],"fastLiveEligible":false,"diskSizeBytes":10,"downloadable":true,"summary":"test"}
            """
        }
        let customDoc = """
        {"version":1,"models":[
          \(modelJSON(id: "bad-dir", dir: "../escape", file: "m.gguf", url: "https://huggingface.co/o/r/resolve/main/m.gguf")),
          \(modelJSON(id: "dot-dir", dir: ".", file: "m.gguf", url: "https://huggingface.co/o/r/resolve/main/m.gguf")),
          \(modelJSON(id: "bad-file", dir: "ok1", file: "../evil.gguf", url: "https://huggingface.co/o/r/resolve/main/m.gguf")),
          \(modelJSON(id: "http-url", dir: "ok2", file: "m.gguf", url: "http://huggingface.co/o/r/resolve/main/m.gguf")),
          \(modelJSON(id: "bad-host", dir: "ok3", file: "m.gguf", url: "https://evil.example/m.gguf")),
          \(modelJSON(id: "good", dir: "ok4", file: "m.gguf", url: "https://huggingface.co/o/r/resolve/main/m.gguf"))
        ]}
        """
        try Data(customDoc.utf8).write(to: customURL)
        let catalog = ASRModelCatalog(catalogURL: catalogURL, modelsRootURL: modelsDir, customModelsFileURL: customURL)
        expect(catalog.model(id: "bad-dir") == nil, "catalog rejects modelDir '../escape'")
        expect(catalog.model(id: "dot-dir") == nil, "catalog rejects modelDir '.'")
        expect(catalog.model(id: "bad-file") == nil, "catalog rejects filename '../evil.gguf'")
        expect(catalog.model(id: "http-url") == nil, "catalog rejects http:// URL")
        expect(catalog.model(id: "bad-host") == nil, "catalog rejects non-HuggingFace host")
        expect(catalog.model(id: "good") != nil, "catalog accepts valid custom model")

        // 2. KeychainHelper.validateCustomOpenAIBaseURL
        expect(KeychainHelper.validateCustomOpenAIBaseURL("https://api.example.com/v1") != nil, "accepts https remote URL")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("http://127.0.0.1:8080/v1") != nil, "accepts http loopback URL")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("http://api.example.com/v1") == nil, "rejects non-loopback http URL")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("https://user:pass@api.example.com/v1") == nil, "rejects embedded credentials")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("https://api.example.com/v1?key=1") == nil, "rejects query string")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("file:///etc/passwd") == nil, "rejects file:// URL")
        expect(KeychainHelper.validateCustomOpenAIBaseURL("http://169.254.169.254") == nil, "rejects metadata IP")

        // 3. NotesDestination dotfile edge case & LectureDocumentExporter containment
        let dotName = NotesDestination.exportFileName(lectureID: "id1", title: ". .hidden", storedPath: nil)
        expect(!dotName.hasPrefix("."), "exportFileName never starts with dot: got \(dotName)")
        expect(dotName == "hidden.md", "exportFileName normalizes '. .hidden' to hidden.md: got \(dotName)")

        let exportDir = tmpRoot.appendingPathComponent("exports", isDirectory: true)
        try fm.createDirectory(at: exportDir, withIntermediateDirectories: true)
        let artifacts = [
            ExportedDocumentArtifact(suggestedFileName: "../escape.pdf", section: nil, data: Data("a".utf8)),
            ExportedDocumentArtifact(suggestedFileName: "ok.pdf", section: nil, data: Data("b".utf8)),
        ]
        let written = try LectureDocumentExporter.write(artifacts: artifacts, to: exportDir)
        expect(written.count == 2, "wrote both sanitized artifacts")
        for url in written {
            expect(url.deletingLastPathComponent().standardizedFileURL.path == exportDir.standardizedFileURL.path,
                   "exported file stays inside destination dir: \(url.path)")
        }

        // 4. LectureDocumentExporter drops obsidian:// links while keeping https:// links
        let payload = LectureExportPayload(
            title: "Test",
            spaceName: nil,
            date: Date(),
            durationSeconds: nil,
            notesMarkdown: "",
            summaryMarkdown: "[evil](obsidian://new?name=pwn) [good](https://example.com)",
            transcriptText: "",
            timedTranscriptSegments: nil
        )
        let options = LectureExportOptions(
            format: .pdf,
            includeNotes: false,
            includeSummary: true,
            includeTranscript: false,
            combineIntoSingleDocument: true,
            includeHeaderMetadata: true,
            includeTimestamps: false
        )
        let attr = LectureDocumentExporter.buildAttributedDocument(payload: payload, sections: [.summary], options: options)
        var foundSchemes: [String] = []
        attr.enumerateAttribute(.link, in: NSRange(location: 0, length: attr.length), options: []) { value, _, _ in
            if let url = value as? URL, let scheme = url.scheme?.lowercased() {
                foundSchemes.append(scheme)
            }
        }
        expect(!foundSchemes.contains("obsidian"), "exporter drops obsidian:// link")
        expect(foundSchemes.contains("https"), "exporter keeps https:// link")

        // 5. LectureLibraryStore ignores symlinks on scan/read and refuses to trash library.json or symlink targets
        let recDir = tmpRoot.appendingPathComponent("recordings", isDirectory: true)
        try fm.createDirectory(at: recDir, withIntermediateDirectories: true)
        let outsideSecret = tmpRoot.appendingPathComponent("secret.txt")
        try Data("TOPSECRET".utf8).write(to: outsideSecret)
        let symlinkInRec = recDir.appendingPathComponent("lecture-2026-01-01_00-00-00.txt")
        try fm.createSymbolicLink(at: symlinkInRec, withDestinationURL: outsideSecret)

        let siblingFile = recDir.appendingPathComponent("lecture-2026-01-02_00-00-00.m4a")
        try Data("AUDIO".utf8).write(to: siblingFile)
        let store = LectureLibraryStore(recordingsDirectory: recDir)
        expect(!store.lectures.contains { $0.transcriptFileName == symlinkInRec.lastPathComponent },
               "library store ignores symlinked transcript on scan")

        // Add record pointing summaryFileName to library.json and audioFileName to a symlink pointing at siblingFile
        let symlinkAudio = recDir.appendingPathComponent("lecture-2026-01-03_00-00-00.m4a")
        try fm.createSymbolicLink(at: symlinkAudio, withDestinationURL: siblingFile)
        let badRec = LectureRecord(
            id: "bad-trash",
            title: "Bad",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 0,
            audioFileName: symlinkAudio.lastPathComponent,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: "library.json",
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        store.upsertLecture(badRec)
        try store.trashLecture(id: "bad-trash")
        expect(fm.fileExists(atPath: recDir.appendingPathComponent("library.json").path), "trashLecture never trashes library.json")
        expect(fm.fileExists(atPath: siblingFile.path), "trashLecture never follows symlink to trash target")

        // 6. TemplateStore ignores symlinked template files
        let tplDir = tmpRoot.appendingPathComponent("templates", isDirectory: true)
        try fm.createDirectory(at: tplDir, withIntermediateDirectories: true)
        let tplLink = tplDir.appendingPathComponent("evil-template.md")
        try fm.createSymbolicLink(at: tplLink, withDestinationURL: outsideSecret)
        let loadedTemplates = TemplateStore.loadTemplates(in: tplDir)
        expect(!loadedTemplates.contains { $0.id == "evil-template" }, "TemplateStore ignores symlinks")

        // 7. NoteQuickOpen.openInDefaultApp rejects executable scripts
        let execScript = tmpRoot.appendingPathComponent("run.command")
        try Data("#!/bin/sh\necho hi\n".utf8).write(to: execScript)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execScript.path)
        expect(!NoteQuickOpen.openInDefaultApp(path: execScript.path), "NoteQuickOpen rejects executable script")

        let execMd = tmpRoot.appendingPathComponent("evil.md")
        try Data("#!/bin/sh\necho hi\n".utf8).write(to: execMd)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execMd.path)
        expect(!NoteQuickOpen.openInDefaultApp(path: execMd.path), "NoteQuickOpen rejects executable .md file")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) security assertions passed")
    }
}
