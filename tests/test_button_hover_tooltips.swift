import AppKit
import Foundation

@main
struct ButtonHoverTooltipTests {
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

    private static func buttons(in view: NSView) -> [NSButton] {
        var found: [NSButton] = []
        if let button = view as? NSButton {
            found.append(button)
        }
        for subview in view.subviews {
            found.append(contentsOf: buttons(in: subview))
        }
        return found
    }

    @MainActor
    static func main() {
        let _ = NSApplication.shared

        let pill = AdaptiveBottomPillView(actions: MainWindowPillActions(
            onStartRecording: {}, onTogglePause: {}, onStopRecording: {}, onMakeNote: {},
            onSelectTemplate: { _ in }, onSelectTemplateAndRegenerate: { _ in },
            onOpenTemplatesFolder: {}, onOpenNote: {}, onExportPDF: {}, onExportWord: {},
            onOpenInObsidian: {}, onRevealInFinder: {}
        ))
        pill.frame = NSRect(x: 0, y: 0, width: 520, height: 44)
        pill.update(state: MainWindowPillState(
            phase: .saved,
            elapsedText: "00:00",
            canStart: true,
            canPause: false,
            canStop: false,
            canMakeNote: false
        ))
        pill.layoutSubtreeIfNeeded()

        let tips = Set(buttons(in: pill).compactMap(\.toolTip))
        expect(tips.contains("PDF"), "saved pill PDF icon hover label is PDF")
        expect(tips.contains("Word"), "saved pill Word icon hover label is Word")
        expect(tips.contains("Finder"), "saved pill Finder icon hover label is Finder")
        expect(tips.contains("Record"), "saved pill record icon hover label is Record")
        expect(tips.contains("Open note"), "saved pill Open note hover label is Open note")
        expect(tips.contains("Re-generate"), "saved pill Re-generate hover label is Re-generate")

        pill.update(state: MainWindowPillState(
            phase: .idle,
            elapsedText: "00:00",
            canStart: true,
            canPause: false,
            canStop: false,
            canMakeNote: false
        ))
        let idleTips = Set(buttons(in: pill).compactMap(\.toolTip))
        expect(idleTips.contains("Record"), "idle Start recording hover label is Record")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
