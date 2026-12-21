import AppKit
import Foundation

@main
struct MainWindowPaneModeTests {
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

    @MainActor
    static func main() {
        let _ = NSApplication.shared

        expectEqual(MainWindowLayout.defaultPaneMode, .both, "window starts in the Both split")
        expect(!MainWindowLayout.transcriptAlwaysVisible, "transcript can collapse in Notes mode")

        expect(MainWindowLayout.showsNotes(in: .both), "Both shows notes")
        expect(MainWindowLayout.showsTranscript(in: .both), "Both shows transcript")
        expect(MainWindowLayout.showsNotes(in: .notes), "Notes mode shows notes")
        expect(!MainWindowLayout.showsTranscript(in: .notes), "Notes mode collapses the transcript")
        expect(!MainWindowLayout.showsNotes(in: .transcript), "Transcript mode collapses notes")
        expect(MainWindowLayout.showsTranscript(in: .transcript), "Transcript mode shows the transcript")
        expect(
            MainWindowLayout.transcriptAttachesToSidebar(in: .transcript),
            "Transcript mode pins the transcript to the sidebar so no empty notes gap remains"
        )
        expect(
            !MainWindowLayout.transcriptAttachesToSidebar(in: .both),
            "Both keeps the transcript beside the notes pane"
        )
        expect(
            !MainWindowLayout.transcriptAttachesToSidebar(in: .notes),
            "Notes mode keeps the collapsed transcript beside the notes pane"
        )

        expectEqual(
            MainWindowLayout.minWindowWidth(sidebarOpen: true, minSidebarWidth: 200, summaryOpen: false, paneMode: .both),
            200 + MainWindowLayout.minNotesWidth + MainWindowLayout.minTranscriptWidth,
            "Both minimum width includes notes and transcript"
        )
        expectEqual(
            MainWindowLayout.minWindowWidth(sidebarOpen: true, minSidebarWidth: 200, summaryOpen: false, paneMode: .notes),
            200 + MainWindowLayout.minNotesWidth,
            "Notes mode minimum width drops the transcript pane"
        )
        expectEqual(
            MainWindowLayout.minWindowWidth(sidebarOpen: true, minSidebarWidth: 200, summaryOpen: true, paneMode: .transcript),
            200 + MainWindowLayout.minTranscriptWidth + MainWindowLayout.minSummaryWidth,
            "Transcript mode minimum width drops notes and keeps Summary"
        )

        expectEqual(
            MainWindowLayout.searchReveal(forSource: "notes", paneMode: .transcript),
            .highlightNotes,
            "a notes match in Transcript mode brings notes back"
        )
        expectEqual(
            MainWindowLayout.searchReveal(forSource: "transcript", paneMode: .notes),
            .highlightTranscript,
            "a transcript match in Notes mode brings the transcript back"
        )
        expectEqual(
            MainWindowLayout.paneModeAfterSearchReveal(.highlightNotes, current: .transcript),
            .both,
            "revealing notes from Transcript mode opens Both"
        )
        expectEqual(
            MainWindowLayout.paneModeAfterSearchReveal(.highlightTranscript, current: .notes),
            .both,
            "revealing transcript from Notes mode opens Both"
        )
        expectEqual(
            MainWindowLayout.paneModeAfterSearchReveal(.highlightNotes, current: .both),
            .both,
            "a notes match in Both leaves the split unchanged"
        )

        let modeSwitch = PaneModeSwitch(mode: .both)
        expectEqual(modeSwitch.mode, .both, "titlebar switch starts on Both")
        expectEqual(modeSwitch.segmentTitles, ["Notes", "Both", "Transcript"], "titlebar switch labels are Notes, Both, Transcript")
        modeSwitch.select(.notes)
        expectEqual(modeSwitch.mode, .notes, "choosing Notes updates the switch")
        modeSwitch.select(.transcript)
        expectEqual(modeSwitch.mode, .transcript, "choosing Transcript updates the switch")

        let inspector = SummaryInspectorView(frame: NSRect(x: 0, y: 0, width: 320, height: 400))
        inspector.layoutSubtreeIfNeeded()
        expect(inspector.hasLeadingSeparator, "Summary keeps a leading separator against the transcript")
        expect(inspector.leadingSeparatorWidth >= 1, "Summary separator is at least 1pt wide")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
