import AppKit
import Foundation

@main
struct TranscriptDrawerPlaybackTests {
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
            contentRect: NSRect(x: -4000, y: -4000, width: 320, height: 480),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let drawer = TranscriptDrawerView(frame: NSRect(x: 0, y: 0, width: 320, height: 480))
        drawer.translatesAutoresizingMaskIntoConstraints = true
        drawer.autoresizingMask = [.width, .height]
        window.contentView = drawer
        window.layoutIfNeeded()

        let sample = """
        First sentence introduces Raft consensus and leader election cleanly. \
        Second sentence explains randomized election timeouts between 150 and 300 milliseconds. \
        Third sentence covers AppendEntries heartbeats and log replication across a majority quorum.
        """
        drawer.updateTranscript(sample, isLive: false)
        window.layoutIfNeeded()

        // 1. Stepping playback across multiple timestamps (previously SIGABRT inside storage.beginEditing)
        for t in [0.0, 0.5, 2.0, 5.0, 9.8] {
            drawer.updatePlaybackPosition(currentTime: t, duration: 10.0, isPlaying: true)
            expect(true, "updatePlaybackPosition(\(t)) survived without crashing")
        }

        // 2. Updating playback while drawer is hidden/collapsed, then unhiding + relayout
        drawer.isHidden = true
        drawer.updatePlaybackPosition(currentTime: 3.5, duration: 10.0, isPlaying: true)
        drawer.isHidden = false
        drawer.layoutSubtreeIfNeeded()
        expect(true, "hidden -> unhidden relayout survived")

        // 3. Clearing highlight, re-enabling playback, and switching to live mode
        drawer.clearPlaybackHighlight()
        drawer.updatePlaybackPosition(currentTime: 4.2, duration: 10.0, isPlaying: true)
        drawer.updateTranscript("Live caption fragment arriving…", isLive: true)
        expect(drawer.isLive, "drawer switched cleanly to live mode")

        // 4. Switching back to saved transcript and seeking after clear
        drawer.updateTranscript(sample, isLive: false)
        drawer.updatePlaybackPosition(currentTime: 1.5, duration: 10.0, isPlaying: false)
        expect(!drawer.isLive, "drawer switched cleanly back to saved transcript")
        expect(drawer.playbackWordTokenCount > 0, "saved transcript builds playback word tokens")
        expect(drawer.playbackHighlightIsActive, "saved transcript highlights words during playback")

        // 5. Placeholder text must not highlight words while audio plays
        let placeholder = "No transcript saved yet. Click Make note to transcribe this recording."
        drawer.clearPlaybackHighlight()
        drawer.updateTranscript(placeholder, isLive: false)
        drawer.updatePlaybackPosition(currentTime: 2.0, duration: 10.0, isPlaying: true)
        expect(drawer.playbackWordTokenCount == 0, "placeholder transcript has no playback word tokens")
        expect(!drawer.playbackHighlightIsActive, "placeholder transcript does not highlight words")

        drawer.updateTranscript(sample, isLive: false)
        drawer.updatePlaybackPosition(currentTime: 2.0, duration: 10.0, isPlaying: true)
        expect(drawer.playbackWordTokenCount > 0, "real transcript restores playback word tokens")
        expect(drawer.playbackHighlightIsActive, "real transcript still highlights words during playback")

        // 6. Switching directly to placeholder text without clearPlaybackHighlight() must clear active highlight
        drawer.updateTranscript(placeholder, isLive: false)
        expect(drawer.playbackWordTokenCount == 0, "direct switch to placeholder clears playback word tokens")
        expect(!drawer.playbackHighlightIsActive, "direct switch to placeholder clears active playback highlight")

        // 7. Switching directly to a different transcript must clear stale alignedWordTokens from the previous transcript
        drawer.updateTranscript("Alpha one two three four five six", isLive: false)
        let staleAligned = [
            TranscriptWordToken(start: 10.0, end: 11.0, utf16Range: NSRange(location: 0, length: 5), cueIndex: 0),
        ]
        drawer.setAlignedWordTokens(staleAligned)
        drawer.updateTranscript("Completely different lecture text that is also plenty long enough", isLive: false)
        drawer.updatePlaybackPosition(currentTime: 0.2, duration: 10.0, isPlaying: true)
        expect(drawer.playbackWordTokenCount > 1, "switching to a new transcript discards stale alignedWordTokens from previous lecture")

        // 8. Extreme 1e20 time values do not trap formatCompactTime
        drawer.updatePlaybackPosition(currentTime: 1e20, duration: 1e20, isPlaying: true)
        expect(drawer.playbackHighlightIsActive, "updatePlaybackPosition handles 1e20 without SIGTRAP")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
