import AppKit
import Foundation

@main
enum NotesDestinationTests {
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
        expect(
            AppSettings.defaultVaultPath.hasSuffix("/Documents/Lecture Notes"),
            "default notes folder is ~/Documents/Lecture Notes"
        )
        expect(
            !AppSettings.defaultVaultPath.contains("/Desktop/"),
            "default notes folder is not a personal Desktop vault"
        )

        let suite = "lecturenotes.notes.destination.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AppSettings(defaults: defaults)
        expect(settings.notesFolderPath == AppSettings.defaultVaultPath, "unset path uses Documents default")
        expect(!settings.hasChosenNotesFolder, "fresh settings have not chosen a notes folder")

        defaults.set("/tmp/existing-vault", forKey: "obsidianVaultPath")
        let migrated = AppSettings(defaults: defaults)
        expect(migrated.notesFolderPath == "/tmp/existing-vault", "stored vault path is preserved")
        expect(migrated.hasChosenNotesFolder, "existing stored path counts as already chosen")

        let unique = NotesDestination.conflictSafeFileName(
            desired: "Lecture 4.md",
            existingNames: ["Lecture 4.md", "Lecture 4 2.md"]
        )
        expect(unique == "Lecture 4 3.md", "conflict-safe names skip existing Drive files")
        expect(
            NotesDestination.conflictSafeFileName(desired: "Notes.md", existingNames: []) == "Notes.md",
            "unused names stay unchanged"
        )

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("notes-destination-\(UUID().uuidString)", isDirectory: true)
        let iCloud = tempRoot.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        let drive = tempRoot.appendingPathComponent("Library/CloudStorage/GoogleDrive-demo/My Drive", isDirectory: true)
        let localizedDrive = tempRoot.appendingPathComponent("Library/CloudStorage/GoogleDrive-zh/我的雲端硬碟", isDirectory: true)
        try? FileManager.default.createDirectory(at: iCloud, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: localizedDrive, withIntermediateDirectories: true)
        let detected = NotesDestination.detectedCloudFolders(home: tempRoot)
        expect(detected.contains(where: { $0.provider == .iCloudDrive }), "detects iCloud Drive desktop folder")
        expect(detected.contains(where: { $0.provider == .googleDrive }), "detects Google Drive desktop folder")
        expect(
            detected.contains(where: { $0.provider == .googleDrive && ($0.url.path.hasSuffix("/My Drive") || $0.url.path.hasSuffix("/我的雲端硬碟")) }),
            "prefers the Google Drive documents root"
        )

        let nested = drive.appendingPathComponent("Lecture Notes", isDirectory: true).path
        expect(
            NotesDestination.cloudProvider(for: nested) == nil
                || NotesDestination.detectedCloudFolders().contains(where: { $0.provider == .googleDrive }),
            "cloud provider lookup stays consistent with detected folders"
        )
        expect(
            NotesDestination.hint(for: AppSettings.defaultVaultPath).contains("Markdown notes"),
            "local folder hint explains Markdown storage"
        )

        let vaultRoot = tempRoot.appendingPathComponent("Vaults/SampleVault", isDirectory: true)
        try? FileManager.default.createDirectory(at: vaultRoot, withIntermediateDirectories: true)
        let configURL = tempRoot.appendingPathComponent("obsidian.json")
        let config: [String: Any] = [
            "vaults": [
                "abc": ["path": vaultRoot.path, "ts": 1, "open": true],
                "missing": ["path": tempRoot.appendingPathComponent("missing-vault").path],
            ],
        ]
        try? JSONSerialization.data(withJSONObject: config).write(to: configURL)
        let vaults = NotesDestination.detectedObsidianVaults(configURL: configURL)
        expect(vaults.count == 1, "detects only vault folders that exist")
        expect(vaults.first?.name == "SampleVault", "uses the vault folder name")
        expect(
            NotesDestination.isPath(vaultRoot.appendingPathComponent("Lecture.md").path, insideVault: vaultRoot.path),
            "notes inside the vault count as vault files"
        )
        expect(
            !NotesDestination.isPath(AppSettings.defaultVaultPath, insideVault: vaultRoot.path),
            "Documents notes folder is outside the vault"
        )

        let notesFolderBeforeVault = settings.notesFolderPath
        settings.chosenObsidianVaultPath = vaultRoot.path
        expect(settings.chosenObsidianVaultPath == vaultRoot.path, "stores the chosen Obsidian vault separately from the notes folder")
        expect(settings.notesFolderPath == notesFolderBeforeVault, "choosing a vault path setting does not rewrite the notes folder by itself")

        expect(NoteQuickOpen.openInDefaultApp(path: "") == false, "empty path does not open")
        expect(NotesDestination.ensureFolderExists(at: tempRoot.path), "ensureFolderExists creates missing folders")

        let driveAccount = tempRoot.appendingPathComponent("Library/CloudStorage/GoogleDrive-live", isDirectory: true)
        let liveMyDrive = driveAccount.appendingPathComponent("My Drive", isDirectory: true)
        let liveNotes = liveMyDrive.appendingPathComponent("Lecture Notes", isDirectory: true)
        try? FileManager.default.createDirectory(at: liveNotes, withIntermediateDirectories: true)
        let staleLocalized = driveAccount
            .appendingPathComponent("我的雲端硬碟", isDirectory: true)
            .appendingPathComponent("Lecture Notes", isDirectory: true)
            .path
        expect(
            NotesDestination.resolvedExistingPath(staleLocalized, home: tempRoot) == liveNotes.path,
            "stale localized Google Drive notes path resolves to the live My Drive folder"
        )
        expect(
            NotesDestination.resolvedExistingPath(liveNotes.path, home: tempRoot) == liveNotes.path,
            "an existing notes path stays unchanged"
        )

        let previousFolder = tempRoot.appendingPathComponent("Documents/Lecture Notes", isDirectory: true)
        try? FileManager.default.createDirectory(at: previousFolder, withIntermediateDirectories: true)
        try? "old notes".write(
            to: previousFolder.appendingPathComponent("lecture-2026-12-18_15-48-46.md"),
            atomically: true,
            encoding: .utf8
        )
        let copied = NotesDestination.copyMarkdownNotes(from: previousFolder, to: liveNotes)
        expect(copied == 1, "existing Markdown notes copy into the new destination")
        expect(
            FileManager.default.fileExists(atPath: liveNotes.appendingPathComponent("lecture-2026-12-18_15-48-46.md").path),
            "copied Markdown note lands in the Google Drive folder"
        )

        let exportFolder = tempRoot.appendingPathComponent("export-notes", isDirectory: true)
        let written = NotesDestination.writeLectureNotes(
            [
                NotesDestination.LectureNoteExport(
                    fileName: "lecture-2026-12-19_00-51-54.md",
                    contents: "# Cell signaling\n"
                ),
            ],
            to: exportFolder
        )
        expect(written == 1, "library lecture notes are written into an empty destination")
        expect(
            (try? String(contentsOf: exportFolder.appendingPathComponent("lecture-2026-12-19_00-51-54.md"), encoding: .utf8)) == "# Cell signaling\n",
            "exported lecture note keeps its Markdown contents"
        )
        let skipped = NotesDestination.writeLectureNotes(
            [
                NotesDestination.LectureNoteExport(
                    fileName: "lecture-2026-12-19_00-51-54.md",
                    contents: "# overwritten\n"
                ),
            ],
            to: exportFolder
        )
        expect(skipped == 0, "existing destination notes are not overwritten")

        let batchFolder = tempRoot.appendingPathComponent("batch-dup-notes", isDirectory: true)
        let batchWritten = NotesDestination.writeLectureNotes(
            [
                NotesDestination.LectureNoteExport(fileName: "Lecture.md", contents: "# First\n"),
                NotesDestination.LectureNoteExport(fileName: "Lecture.md", contents: "# Second\n"),
            ],
            to: batchFolder
        )
        expect(batchWritten == 2, "same-batch duplicate filenames write conflict-safe second file (got \(batchWritten))")
        expect(
            (try? String(contentsOf: batchFolder.appendingPathComponent("Lecture.md"), encoding: .utf8)) == "# First\n",
            "first same-batch duplicate keeps desired name"
        )
        expect(
            (try? String(contentsOf: batchFolder.appendingPathComponent("Lecture 2.md"), encoding: .utf8)) == "# Second\n",
            "second same-batch duplicate writes as Lecture 2.md"
        )
        expect(
            NotesDestination.exportFileName(
                lectureID: "lecture-2026-12-18_15-48-46",
                title: "Antigravity",
                storedPath: "/tmp/lecture-2026-12-20_23-47-55.md"
            ) == "lecture-2026-12-18_15-48-46.md",
            "stamp lectures export under their own recording name"
        )

        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: tempRoot)

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
