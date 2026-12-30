import AppKit
import AVFoundation
import Foundation

@main
struct LectureNotesAppCoordinatorTests {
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

    private static func expectEqual<T: Equatable>(
        _ actual: T,
        _ expected: T,
        _ message: String,
        line: Int = #line
    ) {
        if actual != expected {
            failed += 1
            fputs("FAIL (line \(line)): \(message) (expected \(expected), got \(actual))\n", stderr)
        } else {
            passed += 1
        }
    }

    private static func writeTestM4A(to url: URL, durationSeconds: Double = 1.5) throws {
        let wavURL = url.deletingPathExtension().appendingPathExtension("wav")
        defer { try? FileManager.default.removeItem(at: wavURL) }
        let sampleRate: Double = 16_000
        let frameCount = AVAudioFrameCount(sampleRate * durationSeconds)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw NSError(domain: "TestAudio", code: 1)
        }
        buffer.frameLength = frameCount
        if let ch = buffer.floatChannelData?[0] {
            for i in 0..<Int(frameCount) {
                ch[i] = 0.05 * sinf(Float(i) * 0.1)
            }
        }
        let audioFile = try AVAudioFile(forWriting: wavURL, settings: format.settings)
        try audioFile.write(from: buffer)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        proc.arguments = ["-f", "m4af", "-d", "aac", wavURL.path, url.path]
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            throw NSError(domain: "TestAudio", code: Int(proc.terminationStatus))
        }
    }

    @MainActor
    static func main() throws {
        let _ = NSApplication.shared

        if ProcessInfo.processInfo.environment["WN_TEST_BROKEN_PIPE_CHILD"] == "1" {
            let delegate = AppDelegate()
            let p = Pipe()
            try? p.fileHandleForReading.close()
            delegate.recorderInput = p
            delegate.sendRecorderCommand("pause")
            exit(0)
        }

        if ProcessInfo.processInfo.environment["WN_TEST_UI_SYNC_CHILD"] == "1" {
            runUISyncAndHeaderLayoutChild()
            exit(failed > 0 ? 1 : 0)
        }

        let fm = FileManager.default
        let tmpRoot = fm.temporaryDirectory.appendingPathComponent("ln-coord-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmpRoot) }

        let delegate = AppDelegate()
        delegate.noteTitleField = NSTextField()
        delegate.notesView = ObsidianMarkdownNotesTextView()
        delegate.transcriptDrawerView = TranscriptDrawerView()

        let origNotesFolder = delegate.settings.storedNotesFolderPath
        let notesDir = tmpRoot.appendingPathComponent("notes", isDirectory: true)
        try fm.createDirectory(at: notesDir, withIntermediateDirectories: true)
        delegate.settings.notesFolderPath = notesDir.path
        defer {
            delegate.settings.notesFolderPath = origNotesFolder
        }

        // 1. M6-01: applyLiveSegmentsAfterRecording calls clearPlaybackHighlight BEFORE setTimedSegments
        let liveTranscript = "First spoken segment. Second spoken segment."
        delegate.transcriptDrawerView.updateTranscript(liveTranscript, isLive: false)
        delegate.transcriptDrawerView.updatePlaybackPosition(currentTime: 0.5, duration: 5.0, isPlaying: true)
        let segments = [
            TranscriptTimedSegment(start: 0.0, end: 2.0, text: "First spoken segment."),
            TranscriptTimedSegment(start: 2.0, end: 5.0, text: "Second spoken segment."),
        ]
        delegate.applyLiveSegmentsAfterRecording(segments)
        delegate.transcriptDrawerView.updatePlaybackPosition(currentTime: 2.5, duration: 5.0, isPlaying: true)
        expect(delegate.transcriptDrawerView.playbackHighlightIsActive, "M6-01: timed segments survive clearPlaybackHighlight ordering")
        expect(delegate.transcriptDrawerView.playbackWordTokenCount >= 6, "M6-01: timed segments populate playback word tokens")

        // 2. M6-02: resolveObsidianNotePath must not leak Lecture A's lastSavedNotePath onto Lecture B
        let noteA = notesDir.appendingPathComponent("Lecture A.md")
        let noteB = notesDir.appendingPathComponent("Lecture B.md")
        try Data("# Lecture A\n".utf8).write(to: noteA)
        try Data("# Lecture B\n".utf8).write(to: noteB)

        delegate.lastSavedNotePath = noteA.path
        let lectureBWithOwn = LectureRecord(
            id: "lecture-2026-01-02_10-00-00",
            title: "Lecture B",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 10,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: noteB.path,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        let resolvedB = delegate.resolveObsidianNotePath(for: lectureBWithOwn, summaryText: "")
        expectEqual(resolvedB, noteB.path, "M6-02: lecture with own obsidianNotePath must not inherit stale lastSavedNotePath")

        let lectureCWithoutNote = LectureRecord(
            id: "lecture-2026-01-03_10-00-00",
            title: "Lecture C",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 10,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        let resolvedC = delegate.resolveObsidianNotePath(for: lectureCWithoutNote, summaryText: "")
        expect(resolvedC == nil, "M6-02: lecture without obsidianNotePath must not inherit stale lastSavedNotePath (got \(resolvedC ?? "nil"))")

        // Ad-hoc draft (lecture == nil) still falls back to lastSavedNotePath
        expectEqual(delegate.resolveObsidianNotePath(for: nil, summaryText: ""), noteA.path, "M6-02: nil lecture falls back to lastSavedNotePath")

        // 3. M6-04: exportSegment handles valid export and rejects NaN / inverted ranges
        let srcM4A = tmpRoot.appendingPathComponent("source.m4a")
        let dstM4A = tmpRoot.appendingPathComponent("segment.m4a")
        let badDstM4A = tmpRoot.appendingPathComponent("bad-segment.m4a")
        try writeTestM4A(to: srcM4A, durationSeconds: 1.5)
        expect(delegate.exportSegment(srcM4A, from: 0.1, to: 0.9, dest: dstM4A), "M6-04: exportSegment exports valid .m4a range")
        expect(fm.fileExists(atPath: dstM4A.path), "M6-04: exported .m4a file exists")
        expect(!delegate.exportSegment(srcM4A, from: .nan, to: 0.8, dest: badDstM4A), "M6-04: exportSegment rejects NaN start")
        expect(!delegate.exportSegment(srcM4A, from: 0.1, to: .infinity, dest: badDstM4A), "M6-04: exportSegment rejects Inf end")
        expect(!delegate.exportSegment(srcM4A, from: 0.8, to: 0.2, dest: badDstM4A), "M6-04: exportSegment rejects inverted range")

        // 4. M6-05: cleanupFailedRecordingLiveState tears down live timer, flags, and recordings PCM file
        let pcmFile = LectureNotesPaths.recordingsDirectoryURL.appendingPathComponent("test-cleanup-\(UUID().uuidString).pcm")
        try fm.createDirectory(at: LectureNotesPaths.recordingsDirectoryURL, withIntermediateDirectories: true)
        try Data("pcm".utf8).write(to: pcmFile)
        defer { try? fm.removeItem(at: pcmFile) }
        let dummyTimer = Timer(timeInterval: 60.0, repeats: true) { _ in }
        RunLoop.main.add(dummyTimer, forMode: .common)
        delegate.liveTimer = dummyTimer
        delegate.liveRecording = true
        delegate.liveAwaitingModel = true
        delegate.livePCMPath = pcmFile.path
        delegate.cleanupFailedRecordingLiveState()
        expect(delegate.liveTimer == nil && !dummyTimer.isValid, "M6-05: cleanupFailedRecordingLiveState invalidates liveTimer")
        expect(!delegate.liveRecording && !delegate.liveAwaitingModel, "M6-05: cleanupFailedRecordingLiveState resets liveRecording & liveAwaitingModel")
        expect(!fm.fileExists(atPath: pcmFile.path), "M6-05: cleanupFailedRecordingLiveState removes recordings PCM file")

        // 5. M6-06: shouldUpdateDrawerForLiveStream prevents stale native stream from overwriting another lecture
        expect(
            !AppDelegate.shouldUpdateDrawerForLiveStream(
                explicitOverride: nil,
                isViewingActiveRecording: false,
                isRecording: false,
                activeRecordingID: "lecture-new",
                selectedLectureID: "lecture-old"
            ),
            "M6-06: navigating to another lecture during native stream drain suppresses drawer overwrite"
        )
        expect(
            !AppDelegate.shouldUpdateDrawerForLiveStream(
                explicitOverride: nil,
                isViewingActiveRecording: false,
                isRecording: false,
                activeRecordingID: nil,
                selectedLectureID: nil
            ),
            "M6-06: nil activeRecordingID does not match nil selectedLectureID after New Lecture"
        )
        expect(
            AppDelegate.shouldUpdateDrawerForLiveStream(
                explicitOverride: nil,
                isViewingActiveRecording: false,
                isRecording: false,
                activeRecordingID: "lecture-new",
                selectedLectureID: "lecture-new"
            ),
            "M6-06: matching activeRecordingID still updates drawer"
        )

        // 6. M6-07: run() preserves text on invalid UTF-8 byte & PipeLineReader handles split multi-byte UTF-8
        let invalidUTF8Res = delegate.run("/bin/sh", ["-c", "printf 'hello\\377world\\n'"])
        expectEqual(invalidUTF8Res.code, 0, "M6-07: sh printf exits 0")
        expect(invalidUTF8Res.output.contains("hello") && invalidUTF8Res.output.contains("world"),
               "M6-07: run() does not drop entire output on invalid UTF-8 byte")

        var streamedLines: [String] = []
        var sawEOF = false
        let reader = AppDelegate.PipeLineReader(
            onLine: { streamedLines.append($0) },
            onEOF: { sawEOF = true }
        )
        let cjkBytes = Array("廣東話測試\n".utf8)
        reader.append(Data(cjkBytes[0..<2])) // split mid-character!
        reader.append(Data(cjkBytes[2...]))
        reader.finish()
        expectEqual(streamedLines, ["廣東話測試"], "M6-07: PipeLineReader preserves multi-byte UTF-8 split across chunks")
        expect(sawEOF, "M6-07: PipeLineReader signals EOF")

        // 7. M6-08: sendRecorderCommand on a broken pipe does not crash with SIGPIPE / NSFileHandleOperationException
        let exe = CommandLine.arguments[0]
        let child = Process()
        child.executableURL = URL(fileURLWithPath: exe)
        var env = ProcessInfo.processInfo.environment
        env["WN_TEST_BROKEN_PIPE_CHILD"] = "1"
        child.environment = env
        try child.run()
        child.waitUntilExit()
        expectEqual(child.terminationStatus, 0, "M6-08: sendRecorderCommand on closed pipe must not crash")

        // 8. M6-09 & M6-12: redactSecret scrubs literal and URL-encoded LECTURE_NOTES_ASR_API_KEY
        let redacted = AppDelegate.redactSecret(
            "401 error with key sk-live-secret-999",
            environment: ["LECTURE_NOTES_ASR_API_KEY": "sk-live-secret-999"]
        )
        expectEqual(redacted, "401 error with key [redacted]", "M6-09: redactSecret scrubs API key")

        let secretWithSymbols = "sk+live/secret=999"
        let rfcQuotedSecret = "sk%2Blive%2Fsecret%3D999"
        let redactedRFC = AppDelegate.redactSecret(
            "GET https://example.com/?key=\(rfcQuotedSecret) failed",
            environment: ["LECTURE_NOTES_ASR_API_KEY": secretWithSymbols]
        )
        expectEqual(
            redactedRFC,
            "GET https://example.com/?key=[redacted] failed",
            "M6-12: redactSecret scrubs RFC-3986 URL-encoded API key"
        )

        let alphaQuotedSecret = "sk%2Dlive%2Dsecret%2D999"
        let redactedAlpha = AppDelegate.redactSecret(
            "GET https://example.com/?key=\(alphaQuotedSecret) failed",
            environment: ["LECTURE_NOTES_ASR_API_KEY": "sk-live-secret-999"]
        )
        expectEqual(
            redactedAlpha,
            "GET https://example.com/?key=[redacted] failed",
            "M6-12: redactSecret scrubs alphanumerics percent-encoded API key"
        )

        // 9. M6-10: isDraftPreservableForNewRecording preserves auto-persisted draft but clears selected library lecture
        expect(
            AppDelegate.isDraftPreservableForNewRecording(
                selectedLectureID: "lecture-draft-1",
                autoPersistedDraftLectureID: "lecture-draft-1",
                notesBelongToCompletedSession: false
            ),
            "M6-10: auto-persisted unrecorded draft is preserved when starting recording"
        )
        expect(
            !AppDelegate.isDraftPreservableForNewRecording(
                selectedLectureID: "lecture-existing-2",
                autoPersistedDraftLectureID: "lecture-draft-1",
                notesBelongToCompletedSession: false
            ),
            "M6-10: previously saved library lecture is cleared when starting recording"
        )

        // 10. M6-11: materializeObsidianNoteIfNeeded creates 0o600 files and skips dangling symlinks
        delegate.noteTitleField.stringValue = "Dangling Test"
        delegate.notesView.string = "Body text"
        let danglingTarget = notesDir.appendingPathComponent("Dangling Test.md")
        try fm.createSymbolicLink(atPath: danglingTarget.path, withDestinationPath: "/tmp/nonexistent-wondernotes-target-\(UUID().uuidString).md")
        let matPath = delegate.materializeObsidianNoteIfNeeded(for: nil, summaryText: "")
        expect(matPath != nil, "M6-11: materializeObsidianNoteIfNeeded returns a path")
        if let matPath {
            expect(matPath != danglingTarget.path, "M6-11: materializeObsidianNoteIfNeeded skips dangling symlink")
            let attrs = try fm.attributesOfItem(atPath: matPath)
            let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue
            expectEqual(perms, 0o600, "M6-11: materialized vault note has 0o600 permissions")
        }

        // 11. AdaptiveBottomPillView.resolvedPhase unit checks
        expectEqual(
            AdaptiveBottomPillView.resolvedPhase(
                isRecording: false,
                isViewingActiveRecording: false,
                isPaused: false,
                silenceWarningActive: false,
                isBusy: false,
                isViewingActivePipeline: false,
                busyStatusText: "Note saved.",
                displayedHasAudio: false,
                displayedHasSummary: false
            ),
            .idle,
            "pill phase: new draft stays idle even when global status says Note saved."
        )
        expectEqual(
            AdaptiveBottomPillView.resolvedPhase(
                isRecording: false,
                isViewingActiveRecording: false,
                isPaused: false,
                silenceWarningActive: false,
                isBusy: false,
                isViewingActivePipeline: false,
                busyStatusText: "Recording saved.",
                displayedHasAudio: true,
                displayedHasSummary: true
            ),
            .saved,
            "pill phase: summarized lecture shows saved even when global status says Recording saved."
        )
        expectEqual(
            AdaptiveBottomPillView.resolvedPhase(
                isRecording: false,
                isViewingActiveRecording: false,
                isPaused: false,
                silenceWarningActive: false,
                isBusy: true,
                isViewingActivePipeline: false,
                busyStatusText: "Summarizing…",
                displayedHasAudio: true,
                displayedHasSummary: false
            ),
            .readyToEnhance,
            "pill phase: browsing another lecture while busy shows that lecture's phase"
        )
        expectEqual(
            AdaptiveBottomPillView.resolvedPhase(
                isRecording: false,
                isViewingActiveRecording: false,
                isPaused: false,
                silenceWarningActive: false,
                isBusy: true,
                isViewingActivePipeline: true,
                busyStatusText: "Summarizing…",
                displayedHasAudio: true,
                displayedHasSummary: false
            ),
            .makingNote("Summarizing…"),
            "pill phase: viewing the active pipeline lecture shows makingNote"
        )

        // 12. Full AppDelegate UI sync & titlebar/copy overlap regression check (isolated LECTURE_NOTES_ROOT)
        let uiChild = Process()
        uiChild.executableURL = URL(fileURLWithPath: exe)
        var uiEnv = ProcessInfo.processInfo.environment
        uiEnv["WN_TEST_UI_SYNC_CHILD"] = "1"
        uiEnv["LECTURE_NOTES_ROOT"] = tmpRoot.path
        uiEnv["LECTURE_NOTES_SKIP_FIRST_RUN_SETUP"] = "1"
        uiChild.environment = uiEnv
        try uiChild.run()
        uiChild.waitUntilExit()
        expectEqual(uiChild.terminationStatus, 0, "UI sync & header overlap child checks pass")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) coordinator assertions passed")
    }

    private static func findViews(in root: NSView, matching: (NSView) -> Bool) -> [NSView] {
        var result: [NSView] = []
        if matching(root) { result.append(root) }
        for sub in root.subviews {
            result.append(contentsOf: findViews(in: sub, matching: matching))
        }
        return result
    }

    @MainActor
    private static func runUISyncAndHeaderLayoutChild() {
        let fm = FileManager.default
        let root = LectureNotesPaths.projectRootURL
        let recsDir = root.appendingPathComponent("recordings", isDirectory: true)
        let notesDir = root.appendingPathComponent("notes", isDirectory: true)
        try? fm.createDirectory(at: recsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: notesDir, withIntermediateDirectories: true)

        let defaults = UserDefaults.standard
        let savedPaneMode = defaults.object(forKey: "mainWindowPaneMode")
        defer {
            if let savedPaneMode {
                defaults.set(savedPaneMode, forKey: "mainWindowPaneMode")
            } else {
                defaults.removeObject(forKey: "mainWindowPaneMode")
            }
        }
        defaults.set(MainWindowLayout.PaneMode.both.rawValue, forKey: "mainWindowPaneMode")

        let app = LectureApplication.shared
        let delegate = AppDelegate()
        let origNotesFolder = delegate.settings.storedNotesFolderPath
        delegate.settings.notesFolderPath = notesDir.path
        defer {
            delegate.settings.notesFolderPath = origNotesFolder
        }
        app.delegate = delegate
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))

        guard let window = app.windows.first(where: { $0.title == "Wondernotes" }),
              let contentView = window.contentView else {
            expect(false, "main window exists")
            return
        }
        window.setFrameOrigin(NSPoint(x: -5000, y: -5000))

        // Ensure summary inspector is closed so default Both width matches the reported overlap case.
        let buttons = findViews(in: contentView) { $0 is NSButton }.compactMap { $0 as? NSButton }
        if let summaryBtn = buttons.first(where: { $0.toolTip == L10n.tr("summary.title") }),
           summaryBtn.state == .on || delegate.transcriptDrawerView.frame.width < 392 {
            // Only toggle if summary inspector is actually open
            if let summaryView = findViews(in: contentView, matching: { $0 is SummaryInspectorView }).first,
               !summaryView.isHidden {
                summaryBtn.performClick(nil)
            }
        }

        let engineButton = buttons.first { $0.toolTip == L10n.tr("settings.section.engines") }
        let copyButton = buttons.first {
            $0.toolTip == L10n.tr("common.copy") && $0.superview?.superview === delegate.transcriptDrawerView
        }
        let paneSwitch = findViews(in: contentView) { $0 is PaneModeSwitch }.first as? PaneModeSwitch

        func assertNoHeaderOverlap(_ label: String, expectedHeaderHeight: CGFloat) {
            window.layoutIfNeeded()
            contentView.layoutSubtreeIfNeeded()
            let headerH = delegate.transcriptDrawerView.headerFrameForTesting.height
            expect(abs(headerH - expectedHeaderHeight) <= 0.5,
                   "[\(label)] header height is \(expectedHeaderHeight)pt (got \(headerH))")
            guard let engineButton, let copyButton else {
                expect(false, "[\(label)] located engineButton and copyButton")
                return
            }
            let engineRect = engineButton.convert(engineButton.bounds, to: contentView)
            let copyRect = copyButton.convert(copyButton.bounds, to: contentView)
            expect(!engineRect.intersects(copyRect),
                   "[\(label)] engineButton \(engineRect) and copyButton \(copyRect) must not overlap")
        }

        assertNoHeaderOverlap("initial-both", expectedHeaderHeight: 68)
        paneSwitch?.onChange?(.transcript)
        assertNoHeaderOverlap("transcript", expectedHeaderHeight: 40)
        paneSwitch?.onChange?(.both)
        assertNoHeaderOverlap("transcript-to-both", expectedHeaderHeight: 68)
        paneSwitch?.onChange?(.notes)
        window.layoutIfNeeded()
        paneSwitch?.onChange?(.both)
        assertNoHeaderOverlap("notes-to-both", expectedHeaderHeight: 68)

        // Seed isolated lectures: A (audio only), B (audio + summary), D (text-only draft)
        let audioA = recsDir.appendingPathComponent("lec-a.m4a")
        let audioB = recsDir.appendingPathComponent("lec-b.m4a")
        let summaryB = recsDir.appendingPathComponent("lec-b.summary.md")
        try? Data("audioA".utf8).write(to: audioA)
        try? Data("audioB".utf8).write(to: audioB)
        try? Data("# Summary B\n".utf8).write(to: summaryB)

        let lecA = LectureRecord(
            id: "lec-a",
            title: "Lecture A",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 30,
            audioFileName: audioA.lastPathComponent,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        let lecB = LectureRecord(
            id: "lec-b",
            title: "Lecture B",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 45,
            audioFileName: audioB.lastPathComponent,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: summaryB.lastPathComponent,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        let draftD = LectureRecord(
            id: "lec-draft",
            title: "Draft D",
            spaceID: nil,
            createdAt: Date(),
            updatedAt: Date(),
            durationSeconds: 0,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: nil,
            modelID: nil,
            templateID: nil
        )
        delegate.libraryStore.upsertLecture(lecA)
        delegate.libraryStore.upsertLecture(lecB)
        delegate.libraryStore.upsertLecture(draftD)

        // After "Recording saved." on A -> New Lecture must show .idle (canStart=true, canMakeNote=false)
        delegate.selectLecture(id: lecA.id)
        delegate.setStatus("Recording saved.")
        expectEqual(delegate.bottomPillView.currentPhase, .readyToEnhance, "Lecture A after Recording saved. shows readyToEnhance")
        delegate.newLectureAction()
        expectEqual(delegate.bottomPillView.currentPhase, .idle, "New Lecture after Recording saved. switches pill to idle")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canStart, true, "New Lecture enables start")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canMakeNote, false, "New Lecture disables makeNote")

        // After "Recording saved." on A -> selecting summarized B must show .saved
        delegate.selectLecture(id: lecA.id)
        delegate.setStatus("Recording saved.")
        delegate.selectLecture(id: lecB.id)
        expectEqual(delegate.bottomPillView.currentPhase, .saved, "Selecting summarized Lecture B after Recording saved. shows saved")

        // After "Note saved." on B -> New Lecture shows .idle; selecting unsummarized A shows .readyToEnhance
        delegate.setStatus("Note saved.")
        delegate.newLectureAction()
        expectEqual(delegate.bottomPillView.currentPhase, .idle, "New Lecture after Note saved. switches pill to idle")
        delegate.selectLecture(id: lecA.id)
        expectEqual(delegate.bottomPillView.currentPhase, .readyToEnhance, "Selecting Lecture A after Note saved. shows readyToEnhance")

        // While busy on A: A shows .makingNote, B shows .saved with disabled actions, New Lecture shows .idle with disabled start
        delegate.busy = true
        delegate.activePipelineLectureID = lecA.id
        delegate.setStatus("Summarizing…")
        expectEqual(delegate.bottomPillView.currentPhase, .makingNote("Summarizing…"), "Active pipeline lecture A shows makingNote")
        delegate.selectLecture(id: lecB.id)
        expectEqual(delegate.bottomPillView.currentPhase, .saved, "Switching to B while A is busy shows B's saved phase")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canStart, false, "Busy disables start while viewing B")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canMakeNote, false, "Busy disables makeNote while viewing B")
        expectEqual(delegate.bottomPillView.regeneratePopUpIsEnabledForTesting, false, "Busy disables regeneratePopUp while viewing B")
        delegate.newLectureAction()
        expectEqual(delegate.bottomPillView.currentPhase, .idle, "New Lecture while A is busy shows idle")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canStart, false, "Busy disables start on New Lecture")

        delegate.busy = false
        delegate.activePipelineLectureID = nil
        delegate.setStatus(L10n.tr("status.ready"))

        // Text-only persisted draft must stay .idle even if recordingURL still points to A
        delegate.recordingURL = audioA
        delegate.selectLecture(id: draftD.id)
        expectEqual(delegate.bottomPillView.currentPhase, .idle, "Text-only draft stays idle despite stale recordingURL")
        expectEqual(delegate.bottomPillView.lastStateForTesting?.canMakeNote, false, "Text-only draft disables makeNote")

        // 13. Model-loading placeholder clearing & timeclock start timing
        delegate.newLectureAction()
        delegate.recorder = Process()
        // 13a. Realtime stream JSON "ready" event
        delegate.isPaused = false
        delegate.liveRecording = true
        delegate.liveShowing = true
        delegate.liveAwaitingModel = true
        delegate.setStatus(L10n.tr("status.model_loading"))
        delegate.startElapsedTimer()
        delegate.transcriptDrawerView.updateTranscript(L10n.tr("transcript.placeholder.model_loading"), isLive: true)
        delegate.updateElapsedLabel()
        expectEqual(delegate.currentElapsedText, "00:00", "clock stays 00:00 while awaiting realtime model")
        expect(delegate.displayElapsedSegmentStart == nil, "display clock segment does not start while awaiting realtime model")
        expectEqual(delegate.currentStatusText, L10n.tr("status.model_loading"), "status shows model_loading while awaiting realtime model")
        delegate.handleRealtimeStreamLine("{\"type\":\"ready\"}")
        expect(!delegate.liveAwaitingModel, "realtime ready clears liveAwaitingModel")
        expect(delegate.displayElapsedSegmentStart != nil, "realtime ready starts display clock segment")
        expectEqual(delegate.currentStatusText, "Recording Mac playback audio…", "realtime ready updates status from model_loading")
        expectEqual(delegate.liveTranscriptText, L10n.tr("transcript.placeholder.listening"), "realtime ready replaces model_loading placeholder with listening")
        expectEqual(delegate.transcriptDrawerView.currentTranscript, L10n.tr("transcript.placeholder.listening"), "drawer shows listening after realtime ready")
        delegate.stopElapsedTimer()

        // 13b. Apple Speech .ready event
        delegate.isPaused = false
        delegate.liveRecording = true
        delegate.liveShowing = true
        delegate.liveAwaitingModel = true
        delegate.setStatus(L10n.tr("status.model_loading"))
        delegate.startElapsedTimer()
        delegate.transcriptDrawerView.updateTranscript(L10n.tr("transcript.placeholder.model_loading"), isLive: true)
        delegate.updateElapsedLabel()
        expectEqual(delegate.currentElapsedText, "00:00", "clock stays 00:00 while awaiting apple speech model")
        expect(delegate.displayElapsedSegmentStart == nil, "display clock segment does not start while awaiting apple speech model")
        delegate.handleNativeStreamEvent(.ready)
        expect(!delegate.liveAwaitingModel, "apple speech ready clears liveAwaitingModel")
        expect(delegate.displayElapsedSegmentStart != nil, "apple speech ready starts display clock segment")
        expectEqual(delegate.currentStatusText, "Recording Mac playback audio…", "apple speech ready updates status from model_loading")
        expectEqual(delegate.liveTranscriptText, L10n.tr("transcript.placeholder.listening"), "apple speech ready replaces model_loading placeholder with listening")
        expectEqual(delegate.transcriptDrawerView.currentTranscript, L10n.tr("transcript.placeholder.listening"), "drawer shows listening after apple speech ready")
        delegate.stopElapsedTimer()

        // 13c. Paused while model loads -> ready clears placeholder but waits for resume to start clock
        delegate.isPaused = false
        delegate.liveRecording = true
        delegate.liveShowing = true
        delegate.liveAwaitingModel = true
        delegate.startElapsedTimer()
        delegate.isPaused = true
        delegate.pauseElapsedCounting()
        delegate.markLiveModelReadyIfNeeded()
        expect(!delegate.liveAwaitingModel, "ready while paused clears liveAwaitingModel")
        expect(delegate.displayElapsedSegmentStart == nil, "ready while paused keeps display clock segment stopped")
        expectEqual(delegate.currentElapsedText, "00:00", "clock stays 00:00 when ready arrives while paused")
        expectEqual(delegate.liveTranscriptText, L10n.tr("transcript.placeholder.listening"), "ready while paused replaces model_loading placeholder")
        expectEqual(delegate.transcriptDrawerView.currentTranscript, L10n.tr("transcript.placeholder.listening"), "drawer shows listening when ready arrives while paused")
        delegate.isPaused = false
        delegate.resumeElapsedCounting()
        expect(delegate.displayElapsedSegmentStart != nil, "resuming after ready starts display clock segment")
        delegate.stopElapsedTimer()
        delegate.liveRecording = false
        delegate.liveShowing = false
        delegate.recorder = nil
    }
}
