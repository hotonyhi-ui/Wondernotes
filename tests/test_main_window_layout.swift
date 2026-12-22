import AppKit
import Foundation

@main
struct MainWindowLayoutTests {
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

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String, line: Int = #line) {
        expect(actual == expected, "\(message): expected \(expected), got \(actual)", line: line)
    }

    static func main() {
        expectEqual(MainWindowLayout.defaultNotesWidth, 640, "notes pane default width matches Figma")
        expectEqual(MainWindowLayout.defaultTranscriptWidth, 392, "transcript pane default width matches Figma")
        expectEqual(MainWindowLayout.defaultSummaryWidth, 320, "summary inspector default width matches Figma")
        expect(!MainWindowLayout.transcriptAlwaysVisible, "live transcript can collapse")
        expectEqual(MainWindowLayout.defaultPaneMode, .both, "default pane mode is Both")
        expect(!MainWindowLayout.summaryInspectorOpenByDefault, "summary inspector starts closed")

        expectEqual(
            MainWindowLayout.defaultWindowWidth(sidebarOpen: true, sidebarWidth: 248, summaryOpen: false),
            1280,
            "idle window width is sidebar + notes + transcript"
        )
        expectEqual(
            MainWindowLayout.defaultWindowWidth(sidebarOpen: true, sidebarWidth: 248, summaryOpen: true),
            1600,
            "summary-open window width adds the inspector"
        )
        expectEqual(
            MainWindowLayout.minWindowWidth(sidebarOpen: true, minSidebarWidth: 200, summaryOpen: false),
            200 + MainWindowLayout.minNotesWidth + MainWindowLayout.minTranscriptWidth,
            "minimum width always includes the transcript pane"
        )
        expectEqual(
            MainWindowLayout.minWindowWidth(sidebarOpen: true, minSidebarWidth: 200, summaryOpen: true),
            200 + MainWindowLayout.minNotesWidth + MainWindowLayout.minTranscriptWidth + MainWindowLayout.minSummaryWidth,
            "minimum width includes the summary inspector when it is open"
        )

        expectEqual(MainWindowLayout.searchReveal(forSource: "notes"), .highlightNotes, "notes match stays on the notes pane")
        expectEqual(MainWindowLayout.searchReveal(forSource: "summary"), .openSummaryInspector, "summary match opens the inspector")
        expectEqual(MainWindowLayout.searchReveal(forSource: "transcript"), .highlightTranscript, "transcript match highlights the transcript pane")
        expectEqual(MainWindowLayout.searchReveal(forSource: "title"), .none, "title match does not change panes")
        expectEqual(MainWindowLayout.searchReveal(forSource: nil), .none, "missing source does not change panes")

        expect(
            MainWindowLayout.shouldOpenSummaryAfterMakeNote(status: "Note saved.", notePath: "/tmp/note.md"),
            "successful make note opens the summary inspector"
        )
        expect(
            MainWindowLayout.shouldOpenSummaryAfterMakeNote(status: "Summary failed.", notePath: nil),
            "failed make note still opens the summary inspector"
        )
        expect(
            !MainWindowLayout.shouldOpenSummaryAfterMakeNote(status: "Transcript saved.", notePath: nil),
            "non-summary make-note status leaves the inspector closed"
        )

        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: false, isBusy: false, isRecording: false),
            "Make note could not start.",
            "missing recording when idle reports Make note could not start"
        )
        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: true, isBusy: true, isRecording: false),
            nil,
            "busy pipeline preserves active status"
        )
        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: false, isBusy: true, isRecording: false),
            nil,
            "busy pipeline without recording preserves active status"
        )
        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: true, isBusy: false, isRecording: true),
            nil,
            "active recording preserves active status"
        )
        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: false, isBusy: false, isRecording: true),
            nil,
            "active recording without recording file preserves active status"
        )
        expectEqual(
            MainWindowLayout.makeNoteSkipStatus(hasRecordingFile: true, isBusy: false, isRecording: false),
            nil,
            "ready state has no skip status"
        )

        if failed > 0 {
            fputs("\(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("\(passed) passed")
    }
}
