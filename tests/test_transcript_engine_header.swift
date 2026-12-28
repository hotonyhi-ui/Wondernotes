import AppKit
import Foundation

@main
struct TranscriptEngineHeaderTests {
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

        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 392, height: 480),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let drawer = TranscriptDrawerView(frame: NSRect(x: 0, y: 0, width: 392, height: 480))
        drawer.translatesAutoresizingMaskIntoConstraints = true
        drawer.autoresizingMask = [.width, .height]
        window.contentView = drawer

        let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        languagePopup.addItem(withTitle: "English")
        let modelPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        modelPopup.addItem(withTitle: "Cohere 2.0")
        drawer.installEngineControls(languagePopup: languagePopup, modelPopup: modelPopup)
        window.layoutIfNeeded()
        drawer.layoutSubtreeIfNeeded()
        expect(drawer.copyButtonToolTip == "Copy", "copy transcript button hover label is Copy")
        expect(drawer.titleFitsWithoutTruncationForTesting, "Both-view transcript header keeps the title readable")
        expect(languagePopup.frame.width >= 64, "language picker keeps a usable width in the transcript header")
        expect(modelPopup.frame.width >= 64, "model picker keeps a usable width in the transcript header")
        expect(drawer.retranscribeButton.toolTip == "Retranscribe", "Retranscribe hover label is Retranscribe")
        expect(drawer.confirmRetranscribeButton.toolTip == "Transcribe", "confirm Retranscribe hover label is Transcribe")
        expect(drawer.cancelRetranscribeToolTip == "Cancel", "cancel Retranscribe hover label is Cancel")

        drawer.setEngineHeader(state: .choose, languageName: "English", modelName: "Cohere 2.0")
        window.layoutIfNeeded()
        expect(!languagePopup.isHidden, "pre-transcribe header shows the language picker")
        expect(!modelPopup.isHidden, "pre-transcribe header shows the model picker")
        expect(drawer.modelUsedLabel.isHidden, "pre-transcribe header hides the model-used label")
        expect(drawer.retranscribeButton.isHidden, "pre-transcribe header hides Retranscribe")

        drawer.setEngineHeader(state: .inUse, languageName: "English", modelName: "Cohere 2.0")
        window.layoutIfNeeded()
        expect(languagePopup.isHidden, "recording hides the language picker")
        expect(modelPopup.isHidden, "recording hides the model picker")
        expect(!drawer.engineInUseLabel.isHidden, "recording shows the language and model in use")
        expect(drawer.engineInUseLabel.stringValue.contains("Cohere 2.0"), "in-use label includes the model")
        expect(drawer.retranscribeButton.isHidden, "recording hides Retranscribe")

        drawer.setEngineHeader(state: .finished, languageName: "English", modelName: "Cohere 2.0")
        window.layoutIfNeeded()
        expect(languagePopup.isHidden, "finished transcript hides the language picker")
        expect(modelPopup.isHidden, "finished transcript hides the model picker")
        expect(!drawer.modelUsedLabel.isHidden, "finished transcript shows the model used")
        expect(drawer.modelUsedLabel.stringValue.contains("Cohere 2.0"), "model-used label names the model")
        expect(!drawer.retranscribeButton.isHidden, "finished transcript shows Retranscribe")

        drawer.retranscribeButton.performClick(nil)
        window.layoutIfNeeded()
        expect(!languagePopup.isHidden, "Retranscribe opens the language picker")
        expect(!modelPopup.isHidden, "Retranscribe opens the model picker")
        expect(!drawer.confirmRetranscribeButton.isHidden, "Retranscribe shows a confirm action")

        var confirmed = false
        drawer.onConfirmRetranscribe = { confirmed = true }
        drawer.confirmRetranscribeButton.performClick(nil)
        expect(confirmed, "confirming Retranscribe notifies the host")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
