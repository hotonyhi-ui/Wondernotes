import AppKit
import Foundation

@main
struct SummaryInspectorTests {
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

        expect(SummaryInspectorView.preferredWidth == 320, "summary inspector preferred width is 320")
        expect(SummaryInspectorView.minWidth == 260, "summary inspector min width is 260")

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 320, height: 696),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let inspector = SummaryInspectorView(frame: NSRect(x: 0, y: 0, width: 320, height: 696))
        inspector.translatesAutoresizingMaskIntoConstraints = true
        inspector.autoresizingMask = [.width, .height]
        window.contentView = inspector
        window.layoutIfNeeded()

        expect(inspector.headerTitle == "Summary", "inspector header title is Summary")
        expect(inspector.closeButtonTitle == "Close", "inspector has a Close control")
        expect(inspector.actionTitles.contains("Copy MD"), "inspector includes Copy MD")
        expect(inspector.actionTitles.contains("Open note"), "inspector includes Open note")
        expect(inspector.actionTitles.contains("PDF"), "inspector includes PDF")
        expect(inspector.actionTitles.contains("Word"), "inspector includes Word")
        expect(inspector.actionTitles.contains("Finder"), "inspector includes Finder")
        expect(inspector.summaryTextView.isEditable == false, "summary text is read-only")

        var closed = false
        inspector.onClose = { closed = true }
        inspector.closeButton.performClick(nil)
        expect(closed, "Close notifies the host to hide the inspector")

        inspector.setSummaryMarkdownEmpty(true)
        expect(!inspector.emptyLabel.isHidden, "empty summary shows the placeholder")
        inspector.setSummaryMarkdownEmpty(false)
        expect(inspector.emptyLabel.isHidden, "filled summary hides the placeholder")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
