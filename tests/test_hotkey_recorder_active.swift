import AppKit
import Foundation

@main
struct HotKeyRecorderActiveTests {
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

        expect(
            !HotKeyRecorderControl.isAnyShortcutRecording(in: nil),
            "nil view tree is not recording a shortcut"
        )

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 80))
        let nested = NSView(frame: NSRect(x: 0, y: 0, width: 180, height: 60))
        let recorder = HotKeyRecorderControl(
            binding: HotKeyBinding(keyCode: 1, carbonModifiers: 0, enabled: true)
        )
        nested.addSubview(recorder)
        root.addSubview(nested)

        expect(
            !HotKeyRecorderControl.isAnyShortcutRecording(in: root),
            "idle nested recorder is not capturing"
        )

        recorder.beginRecording()
        expect(
            HotKeyRecorderControl.isAnyShortcutRecording(in: root),
            "nested recorder capturing a shortcut is detected"
        )
        expect(
            HotKeyRecorderControl.isAnyShortcutRecording(in: recorder),
            "the recorder view itself reports capture"
        )

        recorder.stopRecording()
        expect(
            !HotKeyRecorderControl.isAnyShortcutRecording(in: root),
            "stopping capture clears the active flag"
        )

        // Detaching a mounted recorder from its NSWindow while recording must stop capture cleanly.
        let hostWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 120),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let mountedRecorder = HotKeyRecorderControl(
            binding: HotKeyBinding(keyCode: 1, carbonModifiers: 0, enabled: true)
        )
        hostWindow.contentView?.addSubview(mountedRecorder)
        mountedRecorder.beginRecording()
        expect(mountedRecorder.isRecordingShortcut, "mounted recorder enters recording state")
        mountedRecorder.removeFromSuperview()
        expect(
            !mountedRecorder.isRecordingShortcut,
            "removing mounted recorder from its window stops shortcut recording"
        )

        // Deallocating an active recorder must release cleanly without crashing.
        weak var weakRecorder: HotKeyRecorderControl?
        autoreleasepool {
            let tempRecorder = HotKeyRecorderControl(
                binding: HotKeyBinding(keyCode: 2, carbonModifiers: 0, enabled: true)
            )
            weakRecorder = tempRecorder
            tempRecorder.beginRecording()
            expect(tempRecorder.isRecordingShortcut, "temporary recorder enters recording state")
        }
        expect(weakRecorder == nil, "active recorder deallocates cleanly without retaining itself")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
