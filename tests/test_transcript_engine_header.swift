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

        // Header height and copyButton containment on the very first layout pass across mode transitions
        expect(abs(drawer.headerFrameForTesting.height - 68) <= 0.5,
               "initial 392pt header height is 68pt on first layout pass (got \(drawer.headerFrameForTesting.height))")
        expect(drawer.copyButtonFrameInDrawerForTesting.maxY <= drawer.bounds.height + 2.5,
               "initial 392pt copy button stays inside drawer bounds (maxY=\(drawer.copyButtonFrameInDrawerForTesting.maxY), h=\(drawer.bounds.height))")

        window.setContentSize(NSSize(width: 932, height: 480))
        window.layoutIfNeeded()
        expect(abs(drawer.headerFrameForTesting.height - 40) <= 0.5,
               "wide 932pt header height is 40pt on first layout pass (got \(drawer.headerFrameForTesting.height))")
        expect(drawer.copyButtonFrameInDrawerForTesting.maxY <= drawer.bounds.height + 2.5,
               "wide 932pt copy button stays inside drawer bounds (maxY=\(drawer.copyButtonFrameInDrawerForTesting.maxY), h=\(drawer.bounds.height))")

        window.setContentSize(NSSize(width: 392, height: 480))
        window.layoutIfNeeded()
        expect(abs(drawer.headerFrameForTesting.height - 68) <= 0.5,
               "transitioning 932pt -> 392pt sets header height to 68pt on first layout pass (got \(drawer.headerFrameForTesting.height))")
        expect(drawer.copyButtonFrameInDrawerForTesting.maxY <= drawer.bounds.height + 2.5,
               "transitioning 932pt -> 392pt keeps copy button inside drawer bounds (maxY=\(drawer.copyButtonFrameInDrawerForTesting.maxY), h=\(drawer.bounds.height))")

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

        // Retranscribe chooser at minWidth = 220pt across all 7 locales must not crush languagePopup to 0 or force width > 220pt
        let prevLang = L10n.languageCodeOverride
        defer {
            L10n.languageCodeOverride = prevLang
            drawer.refreshLocalization()
        }
        let minWidthWindow = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: MainWindowLayout.minTranscriptWidth, height: 480),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let minDrawer = TranscriptDrawerView(frame: NSRect(x: 0, y: 0, width: MainWindowLayout.minTranscriptWidth, height: 480))
        minDrawer.translatesAutoresizingMaskIntoConstraints = false
        let minLangPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        minLangPopup.addItem(withTitle: "English (United States)")
        let minModelPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        minModelPopup.addItem(withTitle: "Whisper Large v3 Turbo")
        minDrawer.installEngineControls(languagePopup: minLangPopup, modelPopup: minModelPopup)
        if let content = minWidthWindow.contentView {
            content.addSubview(minDrawer)
            NSLayoutConstraint.activate([
                minDrawer.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                minDrawer.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                minDrawer.topAnchor.constraint(equalTo: content.topAnchor),
                minDrawer.bottomAnchor.constraint(equalTo: content.bottomAnchor),
                content.widthAnchor.constraint(equalToConstant: MainWindowLayout.minTranscriptWidth),
            ])
        }
        for locale in ["en", "es", "fr", "ja", "ko", "zh-Hans", "zh-Hant"] {
            L10n.languageCodeOverride = locale
            minDrawer.refreshLocalization()
            minDrawer.setEngineHeader(state: .finished, languageName: "English", modelName: "Cohere 2.0")
            minDrawer.retranscribeButton.performClick(nil)
            minWidthWindow.layoutIfNeeded()
            minDrawer.layoutSubtreeIfNeeded()
            let fitWidth = minDrawer.fittingSize.width
            expect(fitWidth <= MainWindowLayout.minTranscriptWidth + 0.5,
                   "[\(locale)] retranscribe header fits minWidth 220pt (fittingSize.width=\(fitWidth))")
            expect(minLangPopup.frame.width >= 48,
                   "[\(locale)] languagePopup not crushed at 220pt (width=\(minLangPopup.frame.width))")
            expect(minModelPopup.frame.width >= 48,
                   "[\(locale)] modelPopup not crushed at 220pt (width=\(minModelPopup.frame.width))")
            expect(!minDrawer.confirmRetranscribeButton.isHidden,
                   "[\(locale)] confirmRetranscribeButton visible")
            let confirmRect = minDrawer.confirmRetranscribeButton.convert(minDrawer.confirmRetranscribeButton.bounds, to: minDrawer)
            expect(confirmRect.maxX <= minDrawer.bounds.width - 9.5,
                   "[\(locale)] confirmRetranscribeButton stays inside 220pt drawer (maxX=\(confirmRect.maxX))")
            expect(abs(minDrawer.headerFrameForTesting.height - 94) <= 0.5 || abs(minDrawer.headerFrameForTesting.height - 68) <= 0.5,
                   "[\(locale)] retranscribe header height is 68pt or 94pt (got \(minDrawer.headerFrameForTesting.height))")
            let expectedMinHeaderH: CGFloat = minDrawer.usesWrappedRetranscribeActionsForTesting ? 94 : 68
            expect(abs(minDrawer.headerFrameForTesting.height - expectedMinHeaderH) <= 0.5,
                   "[\(locale)] retranscribe header height matches wrap state \(expectedMinHeaderH)pt on first layout pass (got \(minDrawer.headerFrameForTesting.height))")
            expect(minDrawer.copyButtonFrameInDrawerForTesting.maxY <= minDrawer.bounds.height + 2.5,
                   "[\(locale)] wrapped retranscribe copy button stays inside 220pt drawer (maxY=\(minDrawer.copyButtonFrameInDrawerForTesting.maxY), h=\(minDrawer.bounds.height))")
        }

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
