import AppKit
import Foundation

@main
struct NotesCopyMarkdownMenuTests {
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

    @MainActor
    static func main() {
        let _ = NSApplication.shared
        let editor = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 320))
        editor.string = "# Lecture notes"

        var copied = false
        var requestedMode: EditingToolbarMode?
        editor.onCopyNotesMarkdown = { copied = true }
        editor.onToolbarModeChangeRequested = { requestedMode = $0 }

        guard let event = NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: NSPoint(x: 20, y: 20),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ) else {
            expect(false, "could not create a context-menu event")
            exit(1)
        }

        let menu = editor.menu(for: event)
        let titles = menu?.items.map(\.title) ?? []
        expect(titles.contains("Copy notes Markdown"), "notes context menu includes Copy notes Markdown")
        expect(titles.contains("Switch to Source Mode") || titles.contains("Switch to Live Preview"), "notes context menu still includes Live/Source")
        expect(titles.contains("Editing Toolbar"), "notes context menu still includes Editing Toolbar")

        if let item = menu?.items.first(where: { $0.title == "Copy notes Markdown" }) {
            editor.perform(item.action, with: item)
        }
        expect(copied, "Copy notes Markdown notifies the host")
        expect(requestedMode == nil, "opening the menu does not change toolbar mode")

        let bare = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 320))
        bare.string = "# Lecture notes"
        let bareTitles = bare.menu(for: event)?.items.map(\.title) ?? []
        expect(!bareTitles.contains("Copy notes Markdown"), "Copy notes Markdown stays hidden without a host handler")
        expect(!bareTitles.contains("Editing Toolbar"), "Editing Toolbar stays hidden without a host handler")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
