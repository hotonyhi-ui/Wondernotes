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

        // Long localized action button titles at 320pt width must wrap instead of overflowing/clipping
        let prevLang = L10n.languageCodeOverride
        L10n.languageCodeOverride = "fr"
        let widthPin = inspector.widthAnchor.constraint(equalToConstant: 320)
        widthPin.isActive = true
        inspector.refreshLocalization()
        inspector.setNoteActionsEnabled(true, obsidianInstalled: true)
        window.layoutIfNeeded()
        inspector.layoutSubtreeIfNeeded()
        let clippedButtons = [
            inspector.copyMarkdownButton,
            inspector.openNoteButton,
            inspector.exportPDFButton,
            inspector.exportWordButton,
            inspector.revealFinderButton,
            inspector.openObsidianButton,
        ].filter { button in
            guard !button.isHidden else { return false }
            let rect = button.convert(button.bounds, to: inspector)
            return rect.maxX > inspector.bounds.width - 15.5
                || button.frame.width + 0.5 < button.intrinsicContentSize.width
        }
        expect(inspector.bounds.width <= 320.5 && clippedButtons.isEmpty,
               "localized action chips wrap instead of clipping or widening 320pt inspector (width=\(inspector.bounds.width), clipped=\(clippedButtons.map(\.title)))")
        widthPin.isActive = false
        L10n.languageCodeOverride = prevLang
        inspector.refreshLocalization()

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
