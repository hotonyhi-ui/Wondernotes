import AppKit
import Carbon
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

        // Copy transcript on empty transcript must not wipe clipboard
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString("preserve-me", forType: .string)
        pill.updateTranscript("", isLive: false)
        pill.copyTranscriptButtonForTesting.performClick(nil)
        expectEqual(pb.string(forType: .string), "preserve-me", "copying empty transcript preserves clipboard")

        // GlobalHotKeyManager rejects invalid bindings (no modifier / modifier-only keycode) and cleans up safely off main thread
        let hkManager = GlobalHotKeyManager()
        let bareKeyAccepted = hkManager.registerScratchpadHotKey(
            binding: HotKeyBinding(keyCode: 0, carbonModifiers: 0, enabled: true),
            onToggle: {}
        )
        expect(!bareKeyAccepted && !hkManager.isScratchpadHotKeyRegistered, "GlobalHotKeyManager rejects bare unmodified key binding")
        let installsBeforeInvalid = hkManager.eventHandlerInstallCountForTesting
        let modOnlyAccepted = hkManager.registerRecordingHotKeys(
            pauseBinding: HotKeyBinding(keyCode: 55, carbonModifiers: UInt32(cmdKey), enabled: true),
            stopBinding: HotKeyBinding(keyCode: 1, carbonModifiers: UInt32(controlKey | optionKey), enabled: false),
            onPause: {},
            onStop: {}
        )
        expect(!modOnlyAccepted && !hkManager.isPauseRegistered, "GlobalHotKeyManager rejects modifier-only keycode")
        expectEqual(
            hkManager.eventHandlerInstallCountForTesting,
            installsBeforeInvalid,
            "GlobalHotKeyManager short-circuits before installing Carbon event handler when no enabled binding is valid"
        )
        hkManager.unregisterAll()

        // Off-main-thread deinit of GlobalHotKeyManager tears down Carbon handles safely
        final class UncheckedBox: @unchecked Sendable {
            var manager: GlobalHotKeyManager?
            init(_ manager: GlobalHotKeyManager) { self.manager = manager }
        }
        let offMainBox = UncheckedBox(GlobalHotKeyManager())
        _ = offMainBox.manager?.registerScratchpadHotKey(
            binding: HotKeyBinding(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: UInt32(controlKey | optionKey | shiftKey), enabled: true),
            onToggle: {}
        )
        let deinitDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            offMainBox.manager = nil
            deinitDone.signal()
        }
        deinitDone.wait()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        expect(true, "off-main-thread GlobalHotKeyManager deinit completed cleanly")

        // Non-finite UserDefaults geometry values must not crash or produce NaN frames
        let savedOriginX = defaults.object(forKey: "floatingPillOriginX")
        let savedOriginY = defaults.object(forKey: "floatingPillOriginY")
        let savedWidth = defaults.object(forKey: "floatingScratchpadWidth")
        let savedHeight = defaults.object(forKey: "floatingScratchpadHeight")
        let savedRatio = defaults.object(forKey: "floatingScratchpadSplitRatio")
        defer {
            if let v = savedOriginX { defaults.set(v, forKey: "floatingPillOriginX") } else { defaults.removeObject(forKey: "floatingPillOriginX") }
            if let v = savedOriginY { defaults.set(v, forKey: "floatingPillOriginY") } else { defaults.removeObject(forKey: "floatingPillOriginY") }
            if let v = savedWidth { defaults.set(v, forKey: "floatingScratchpadWidth") } else { defaults.removeObject(forKey: "floatingScratchpadWidth") }
            if let v = savedHeight { defaults.set(v, forKey: "floatingScratchpadHeight") } else { defaults.removeObject(forKey: "floatingScratchpadHeight") }
            if let v = savedRatio { defaults.set(v, forKey: "floatingScratchpadSplitRatio") } else { defaults.removeObject(forKey: "floatingScratchpadSplitRatio") }
        }
        defaults.set(Double.nan, forKey: "floatingPillOriginX")
        defaults.set(Double.infinity, forKey: "floatingPillOriginY")
        defaults.set(Double.nan, forKey: "floatingScratchpadWidth")
        defaults.set(Double.infinity, forKey: "floatingScratchpadHeight")
        defaults.set(Double.nan, forKey: "floatingScratchpadSplitRatio")
        defaults.set("scratchpad", forKey: "floatingHUDMode")
        let nanPill = FloatingPillController(actions: FloatingPillActions(
            onStartRecording: {}, onTogglePause: {}, onStopRecording: {}, onShowMainWindow: {}, onHidePill: {}
        ))
        let f = nanPill.panelFrameForTesting
        expect(f.origin.x.isFinite && f.origin.y.isFinite && f.width.isFinite && f.height.isFinite,
               "FloatingPillController sanitizes non-finite UserDefaults geometry")

        let nanTarget = FloatingPillController.targetFrame(
            from: NSRect(x: CGFloat.nan, y: CGFloat.infinity, width: CGFloat.nan, height: 36),
            targetSize: NSSize(width: CGFloat.nan, height: CGFloat.infinity),
            within: NSRect(x: CGFloat.nan, y: 25, width: 1440, height: CGFloat.infinity)
        )
        expect(
            nanTarget.origin.x.isFinite && nanTarget.origin.y.isFinite
                && nanTarget.width.isFinite && nanTarget.height.isFinite,
            "FloatingPillController.targetFrame sanitizes NaN/Inf inputs"
        )

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
