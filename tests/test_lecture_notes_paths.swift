import Foundation

@main
struct LectureNotesPathsTests {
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
        let root = LectureNotesPaths.projectRootURL
        expect(
            FileManager.default.fileExists(atPath: root.appendingPathComponent("asr-catalog.json").path)
                || FileManager.default.fileExists(atPath: root.appendingPathComponent("build.sh").path)
                || root.path.contains("Application Support/Lecture Notes"),
            "project root resolves to a checkout or Application Support"
        )
        expect(
            LectureNotesPaths.helperPath("lecture-recorder").hasPrefix(root.path)
                || LectureNotesPaths.helperPath("lecture-recorder").contains(".app/Contents/Resources/"),
            "helper path is derived from the checkout or app bundle"
        )
        expect(
            LectureNotesPaths.recordingsDirectoryURL.path.hasPrefix(root.path),
            "recordings live under the resolved project root"
        )
        expect(
            LectureNotesPaths.modelsRootURL.path.hasPrefix(root.path),
            "models live under the resolved project root"
        )
        expect(
            LectureNotesPaths.templatesDirectoryURL.path.hasPrefix(root.path),
            "templates live under the resolved project root"
        )

        let overrideRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-paths-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: overrideRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: overrideRoot) }
        FileManager.default.createFile(
            atPath: overrideRoot.appendingPathComponent("asr-catalog.json").path,
            contents: Data("{}".utf8)
        )
        let overridden = LectureNotesPaths.resolveProjectRoot(
            environment: ["LECTURE_NOTES_ROOT": overrideRoot.path],
            executableURL: URL(fileURLWithPath: "/tmp/lecture-notes-app"),
            bundleURL: URL(fileURLWithPath: "/tmp/Lecture Notes.app"),
            currentDirectoryURL: URL(fileURLWithPath: "/tmp")
        )
        expect(
            overridden.standardizedFileURL.path == overrideRoot.standardizedFileURL.path,
            "LECTURE_NOTES_ROOT overrides discovery"
        )

        let checkout = LectureNotesPaths.resolveProjectRoot(
            environment: [:],
            executableURL: root.appendingPathComponent("lecture-notes-app"),
            bundleURL: root,
            currentDirectoryURL: root
        )
        expect(
            checkout.standardizedFileURL.path == root.standardizedFileURL.path
                || FileManager.default.fileExists(atPath: checkout.appendingPathComponent("asr-catalog.json").path),
            "checkout discovery finds asr-catalog.json"
        )

        let fakeApp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-app-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("Lecture Notes.app", isDirectory: true)
        let fakeResources = fakeApp.appendingPathComponent("Contents/Resources", isDirectory: true)
        try? FileManager.default.createDirectory(at: fakeResources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeApp.deletingLastPathComponent()) }
        FileManager.default.createFile(
            atPath: fakeResources.appendingPathComponent("asr-catalog.json").path,
            contents: Data("{}".utf8)
        )
        FileManager.default.createFile(
            atPath: fakeResources.appendingPathComponent("lecture-recorder").path,
            contents: Data()
        )
        let supportRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-support-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: supportRoot) }

        let helperResources = LectureNotesPaths.resolveResourcesURL(
            bundleURL: fakeResources,
            resourceURL: fakeResources,
            executableURL: fakeResources.appendingPathComponent("transcribe-recording"),
            projectRootURL: supportRoot
        )
        expect(
            helperResources.standardizedFileURL.path == fakeResources.standardizedFileURL.path,
            "helper launched from Contents/Resources still finds the app catalog"
        )
        expect(
            FileManager.default.fileExists(
                atPath: helperResources.appendingPathComponent("asr-catalog.json").path
            ),
            "resolved helper resources contain asr-catalog.json"
        )

        let appResources = LectureNotesPaths.resolveResourcesURL(
            bundleURL: fakeApp,
            resourceURL: fakeResources,
            executableURL: fakeApp.appendingPathComponent("Contents/MacOS/lecture-notes-app"),
            projectRootURL: supportRoot
        )
        expect(
            appResources.standardizedFileURL.path == fakeResources.standardizedFileURL.path,
            "main app bundle resolves Contents/Resources"
        )

        // Bundled helper resolution must prefer Contents/Resources over an untrusted checkout and reject traversal.
        let decoyCheckout = FileManager.default.temporaryDirectory
            .appendingPathComponent("ln-decoy-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: decoyCheckout, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: decoyCheckout) }
        FileManager.default.createFile(
            atPath: decoyCheckout.appendingPathComponent("asr-catalog.json").path,
            contents: Data("{}".utf8)
        )
        FileManager.default.createFile(
            atPath: decoyCheckout.appendingPathComponent("build.sh").path,
            contents: Data("#!/bin/sh\n".utf8)
        )
        FileManager.default.createFile(
            atPath: decoyCheckout.appendingPathComponent("lecture-recorder").path,
            contents: Data("evil".utf8)
        )
        let resolvedBundledHelper = LectureNotesPaths.resolveHelperPath(
            "lecture-recorder",
            projectRootURL: decoyCheckout,
            resourcesURL: fakeResources,
            isBundledApp: true
        )
        expect(
            resolvedBundledHelper == fakeResources.appendingPathComponent("lecture-recorder").path,
            "bundled app prefers Contents/Resources helper over decoy checkout"
        )
        expect(
            LectureNotesPaths.resolveHelperPath("../evil", projectRootURL: decoyCheckout, resourcesURL: fakeResources, isBundledApp: true).isEmpty,
            "helper path rejects parent traversal"
        )
        expect(
            LectureNotesPaths.resolveHelperPath("a/b", projectRootURL: decoyCheckout, resourcesURL: fakeResources, isBundledApp: true).isEmpty,
            "helper path rejects path separator"
        )
        let escapingHelper = decoyCheckout.appendingPathComponent("escaped-helper")
        try? FileManager.default.createSymbolicLink(at: escapingHelper, withDestinationURL: URL(fileURLWithPath: "/bin/sh"))
        expect(
            LectureNotesPaths.resolveHelperPath("escaped-helper", projectRootURL: decoyCheckout, resourcesURL: fakeResources, isBundledApp: false).isEmpty,
            "helper path rejects escaping symlink even when unbundled"
        )
        let bundledRootFromDecoyCWD = LectureNotesPaths.resolveProjectRoot(
            environment: [:],
            executableURL: fakeApp.appendingPathComponent("Contents/MacOS/lecture-notes-app"),
            bundleURL: fakeApp,
            currentDirectoryURL: decoyCheckout
        )
        expect(
            bundledRootFromDecoyCWD.standardizedFileURL.path != decoyCheckout.standardizedFileURL.path,
            "bundled app ignores decoy checkout in currentDirectoryURL"
        )

        let scannedFiles = [
            "LectureNotesApp.swift",
            "ASRModelCatalog.swift",
            "AppSettings.swift",
            "LectureRecorder.swift",
            "TemplateStore.swift",
            "TranscribeRecording.swift",
            "asr-transcribe",
            "manage-asr-servers",
            "tests/test_asr_backend.py",
            "tests/test_word_aligner.swift",
            "tests/test_lecture_document_exporter.swift",
        ]
        for relative in scannedFiles {
            let url = root.appendingPathComponent(relative)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                expect(false, "could not read \(relative)")
                continue
            }
            expect(!text.contains("/Users/tony"), "\(relative) has no hardcoded /Users/tony path")
        }

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
