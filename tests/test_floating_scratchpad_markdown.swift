import AppKit
import Foundation

@main
struct FloatingScratchpadMarkdownTests {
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
        if actual == expected {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message) — expected \(expected), got \(actual)\n", stderr)
        }
    }

    @MainActor
    static func main() {
        let _ = NSApplication.shared
        let defaults = UserDefaults.standard
        let savedMode = defaults.string(forKey: "floatingHUDMode")
        let savedPane = defaults.string(forKey: "floatingScratchpadPaneMode")
        defer {
            if let savedMode {
                defaults.set(savedMode, forKey: "floatingHUDMode")
            } else {
                defaults.removeObject(forKey: "floatingHUDMode")
            }
            if let savedPane {
                defaults.set(savedPane, forKey: "floatingScratchpadPaneMode")
            } else {
                defaults.removeObject(forKey: "floatingScratchpadPaneMode")
            }
        }

        var changedNotes: [String] = []
        let pill = FloatingPillController(actions: FloatingPillActions(
            onStartRecording: {},
            onTogglePause: {},
            onStopRecording: {},
            onShowMainWindow: {},
            onHidePill: {},
            onNotesChanged: { changedNotes.append($0) }
        ))
        pill.setMode(.scratchpad, animated: false)
        pill.setPaneMode(.notes)

        let notes = pill.notesTextViewForTesting
        expect(
            notes is ObsidianMarkdownNotesTextView,
            "scratchpad notes use the Obsidian Markdown editor"
        )

        let sample = "# Title Line\nBody with **bold** word\n- [ ] Check me"
        pill.syncNotes(sample, saved: true)
        expectEqual(notes.string, sample, "scratchpad keeps lossless Markdown after sync")

        notes.setSelectedRange(NSRange(location: (sample as NSString).length, length: 0))
        if let storage = notes.textStorage {
            let headingMarkerFont = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            let boldOpen = (sample as NSString).range(of: "**bold**").location
            let boldMarkerFont = storage.attribute(.font, at: boldOpen, effectiveRange: nil) as? NSFont
            expect((headingMarkerFont?.pointSize ?? 14) < 1.0, "scratchpad Live Preview collapses inactive heading markers")
            expect((boldMarkerFont?.pointSize ?? 14) < 1.0, "scratchpad Live Preview collapses inactive bold markers")
        } else {
            expect(false, "scratchpad notes expose text storage for Live Preview")
        }

        notes.string = "plain"
        notes.setSelectedRange(NSRange(location: 0, length: 5))
        if let editor = notes as? ObsidianMarkdownNotesTextView {
            editor.toggleBold()
            expectEqual(notes.string, "**plain**", "scratchpad Markdown editor can wrap a selection in bold")
        } else {
            expect(false, "scratchpad Markdown editor exposes bold wrapping")
        }

        expectEqual(
            FloatingScratchpadNotesPolicy.notesText(
                isRecording: false,
                displayedNotes: "Lecture B notes",
                liveNotes: "Lecture A notes"
            ),
            "Lecture B notes",
            "idle scratchpad follows the lecture on screen"
        )
        expectEqual(
            FloatingScratchpadNotesPolicy.notesText(
                isRecording: true,
                displayedNotes: "Past lecture notes",
                liveNotes: "Live recording notes"
            ),
            "Live recording notes",
            "recording scratchpad stays on the live buffer"
        )

        notes.string = "- item"
        notes.setSelectedRange(NSRange(location: 6, length: 0))
        notes.insertNewline(nil)
        expectEqual(notes.string, "- item\n- ", "scratchpad Return continues a Markdown list")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
