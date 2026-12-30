import AppKit
import Foundation

@main
enum AudioAndTimestampsTests {
    private static var failures = 0
    private static var passed = 0

    private static func check(_ condition: Bool, _ message: String, line: Int = #line) {
        if condition {
            passed += 1
        } else {
            failures += 1
            print("FAIL [line \(line)]: \(message)")
        }
    }

    private static func checkEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String, line: Int = #line) {
        if actual == expected {
            passed += 1
        } else {
            failures += 1
            print("FAIL [line \(line)]: \(message) — expected \(expected), got \(actual)")
        }
    }

    static func main() {

// 1. parseTimestampSeconds
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[00:00]"), 0, "00:00 -> 0")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[04:12]"), 252, "04:12 -> 252")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[4:12]"), 252, "4:12 -> 252")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[1:02:03]"), 3723, "1:02:03 -> 3723")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[12:34:56]"), 45296, "12:34:56 -> 45296")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[90:00]"), 5400, "90:00 allowed in MM:SS format")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[99:99]"), nil, "99:99 rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[04:60]"), nil, "04:60 rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[1:60:00]"), nil, "1:60:00 rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[1:00:60]"), nil, "1:00:60 rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("not a stamp"), nil, "plain text rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("04:12"), nil, "missing brackets rejected")
checkEqual(MarkdownSummaryRenderer.parseTimestampSeconds("[04:12] extra"), nil, "trailing text rejected")

// 2. timestampSeekURL / seconds(fromSeekURL:) round-trip and wrong scheme rejection
if let zeroURL = MarkdownSummaryRenderer.timestampSeekURL(for: -5) {
    checkEqual(zeroURL.absoluteString, "lecturenotes-seek://0", "negative seconds clamped to 0")
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: zeroURL), 0, "clamped URL round-trips to 0")
} else {
    check(false, "timestampSeekURL(-5) should return clamped URL")
}

if let url = MarkdownSummaryRenderer.timestampSeekURL(for: 252.9) {
    checkEqual(url.scheme, MarkdownSummaryRenderer.timestampSeekScheme, "scheme matches constant")
    checkEqual(url.absoluteString, "lecturenotes-seek://252", "URL format uses host integer seconds")
    checkEqual(url.host, "252", "host contains seconds")
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: url), 252, "host-based seek URL round-trips")
} else {
    check(false, "timestampSeekURL(252.9) returned nil")
}

if let pathURL = URL(string: "lecturenotes-seek:/125") {
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: pathURL), 125, "path-based seek URL supported")
} else {
    check(false, "could not construct path URL")
}

if let wrongScheme = URL(string: "https://252") {
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: wrongScheme), nil, "wrong scheme rejected")
}
if let badValue = URL(string: "lecturenotes-seek://abc") {
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: badValue), nil, "non-numeric seek target rejected")
}
if let emptyValue = URL(string: "lecturenotes-seek://") {
    checkEqual(MarkdownSummaryRenderer.seconds(fromSeekURL: emptyValue), nil, "empty seek target rejected")
}

// 3. timestampToken(at:in:) including UTF-16 offset safety with CJK/emoji
let utf16Sample = "🎙️ 講解重點 [04:12] 之後再看 [1:02:03]！"
let nsSample = utf16Sample as NSString
let firstRange = nsSample.range(of: "[04:12]")
let secondRange = nsSample.range(of: "[1:02:03]")
check(firstRange.location != NSNotFound && secondRange.location != NSNotFound, "sample ranges found")

// Check every UTF-16 index inside [04:12] including '[' and ']'
for offset in 0..<firstRange.length {
    checkEqual(
        MarkdownSummaryRenderer.timestampToken(at: firstRange.location + offset, in: utf16Sample),
        252,
        "UTF-16 index at offset \(offset) inside [04:12]"
    )
}
checkEqual(
    MarkdownSummaryRenderer.timestampToken(at: firstRange.location - 1, in: utf16Sample),
    nil,
    "index immediately before [04:12] returns nil"
)
checkEqual(
    MarkdownSummaryRenderer.timestampToken(at: firstRange.location + firstRange.length, in: utf16Sample),
    nil,
    "index immediately after [04:12] returns nil"
)

// Check every UTF-16 index inside [1:02:03]
for offset in 0..<secondRange.length {
    checkEqual(
        MarkdownSummaryRenderer.timestampToken(at: secondRange.location + offset, in: utf16Sample),
        3723,
        "UTF-16 index at offset \(offset) inside [1:02:03]"
    )
}
checkEqual(MarkdownSummaryRenderer.timestampToken(at: -1, in: utf16Sample), nil, "negative index returns nil")
checkEqual(MarkdownSummaryRenderer.timestampToken(at: nsSample.length, in: utf16Sample), nil, "out-of-bounds index returns nil")
checkEqual(MarkdownSummaryRenderer.timestampToken(at: 0, in: "Invalid [99:99]"), nil, "invalid token returns nil")
checkEqual(MarkdownSummaryRenderer.timestampToken(at: 10, in: "Invalid [99:99]"), nil, "inside invalid token returns nil")

// 4. MarkdownSummaryRenderer.render produces .link attributes with no crash on wikilinks/bold/code
let markdown = """
# Summary
- See [[Entropy]] and **bold [04:12]** plus `[05:00]` code.
- Invalid [99:99] stays plain, valid [1:02:03] links.
"""
let rendered = MarkdownSummaryRenderer.render(markdown: markdown)
let renderedNS = rendered.string as NSString

var foundLinks: [(String, URL)] = []
rendered.enumerateAttribute(.link, in: NSRange(location: 0, length: rendered.length)) { value, range, _ in
    if let url = value as? URL {
        foundLinks.append((renderedNS.substring(with: range), url))
    }
}
checkEqual(foundLinks.count, 2, "exactly 2 valid timestamp links emitted (code & invalid excluded)")
if foundLinks.count == 2 {
    checkEqual(foundLinks[0].0, "[04:12]", "first link text is [04:12]")
    checkEqual(foundLinks[0].1.absoluteString, "lecturenotes-seek://252", "first link URL")
    checkEqual(foundLinks[1].0, "[1:02:03]", "second link text is [1:02:03]")
    checkEqual(foundLinks[1].1.absoluteString, "lecturenotes-seek://3723", "second link URL")
}

let firstLinkRange = renderedNS.range(of: "[04:12]")
let linkAttrs = rendered.attributes(at: firstLinkRange.location, effectiveRange: nil)
checkEqual(linkAttrs[.underlineStyle] as? Int, 0, "timestamp link disables underline")
check(linkAttrs[.backgroundColor] is NSColor, "timestamp link has background color")
check(linkAttrs[.foregroundColor] is NSColor, "timestamp link has foreground color")
check(MarkdownSummaryRenderer.timestampLinkAttributes[.underlineStyle] as? Int == 0, "timestampLinkAttributes has no underline")

// 5. LectureAudioPlayerBar & TimestampAwareNotesTextView
_ = NSApplication.shared
let playerBar = LectureAudioPlayerBar(frame: NSRect(x: 0, y: 0, width: 480, height: LectureAudioPlayerBar.barHeight))
checkEqual(LectureAudioPlayerBar.barHeight, 40, "barHeight is 40")
checkEqual(playerBar.currentAudioURL, nil, "initial currentAudioURL is nil")
checkEqual(playerBar.isPlaying, false, "initial isPlaying is false")
checkEqual(playerBar.playbackRate, 1.0, "initial playbackRate is 1.0")

playerBar.cyclePlaybackRate()
checkEqual(playerBar.playbackRate, 1.25, "rate cycle 1.0 -> 1.25")
playerBar.cyclePlaybackRate()
checkEqual(playerBar.playbackRate, 1.5, "rate cycle 1.25 -> 1.5")
playerBar.cyclePlaybackRate()
checkEqual(playerBar.playbackRate, 2.0, "rate cycle 1.5 -> 2.0")
playerBar.cyclePlaybackRate()
checkEqual(playerBar.playbackRate, 1.0, "rate cycle 2.0 -> 1.0")

checkEqual(LectureAudioPlayerBar.formatRate(1.0), "1x", "format 1x")
checkEqual(LectureAudioPlayerBar.formatRate(1.25), "1.25x", "format 1.25x")
checkEqual(LectureAudioPlayerBar.formatRate(1.5), "1.5x", "format 1.5x")
checkEqual(LectureAudioPlayerBar.formatRate(2.0), "2x", "format 2x")
checkEqual(LectureAudioPlayerBar.formatTime(252), "04:12", "format 04:12")
checkEqual(LectureAudioPlayerBar.formatTime(3723), "1:02:03", "format 1:02:03")
checkEqual(LectureAudioPlayerBar.formatTime(0, forceHours: true), "0:00:00", "format 0:00:00")

playerBar.load(audioURL: nil)
checkEqual(playerBar.currentAudioURL, nil, "load(nil) keeps nil")
playerBar.setPlaybackDisabled(true, reason: "Recording in progress")
playerBar.setPlaybackDisabled(false)
playerBar.stopAndClear()
checkEqual(playerBar.isPlaying, false, "stopAndClear keeps isPlaying false")

// 5b. Non-finite rate formatting and LiveWaveformView NaN safety
checkEqual(LectureAudioPlayerBar.formatRate(.infinity), "1x", "formatRate(.infinity) falls back safely without trapping")
checkEqual(LectureAudioPlayerBar.formatRate(.nan), "1x", "formatRate(.nan) falls back safely without trapping")
checkEqual(LectureAudioPlayerBar.formatRate(0), "1x", "formatRate(0) falls back safely")
checkEqual(LectureAudioPlayerBar.formatTime(.nan), "00:00", "formatTime(.nan) returns 00:00")
check(!LectureAudioPlayerBar.formatTime(1e20).isEmpty, "formatTime(1e20) clamps safely without SIGTRAP")
check(!LectureAudioPlayerBar.formatTime(1e20, forceHours: true).isEmpty, "formatTime(1e20, forceHours: true) clamps safely without SIGTRAP")

let waveform = LiveWaveformView(frame: NSRect(x: 0, y: 0, width: 100, height: 24))
waveform.updateLevel(0.75)
waveform.updateLevel(.nan)
check(waveform.currentBarHeights.allSatisfy { $0.isFinite && $0 >= 4 }, "LiveWaveformView handles NaN level safely")

let tempAudioURL = FileManager.default.temporaryDirectory.appendingPathComponent("wondernotes-nonexistent-\(UUID().uuidString).m4a")
playerBar.load(audioURL: tempAudioURL, durationHint: 0)
checkEqual(playerBar.hasActivePlayer, false, "load defers AVPlayer creation until playback starts")
playerBar.seek(to: 1e18, autoPlay: false)
check(playerBar.currentTimeSeconds.isFinite && playerBar.currentTimeSeconds <= 86400 * 365, "seek clamps extreme target when duration is unknown")
checkEqual(playerBar.hasActivePlayer, false, "non-autoplay seek keeps AVPlayer deferred")
playerBar.stopAndClear()

// 5c. Lazy AVPlayer lifecycle: scrubbing/skipping stays idle; play or autoplay seek creates player; switching lectures tears it down
let lazyAudioURL1 = FileManager.default.temporaryDirectory.appendingPathComponent("wondernotes-lazy-1-\(UUID().uuidString).m4a")
let lazyAudioURL2 = FileManager.default.temporaryDirectory.appendingPathComponent("wondernotes-lazy-2-\(UUID().uuidString).m4a")
playerBar.load(audioURL: lazyAudioURL1, durationHint: 120)
checkEqual(playerBar.currentAudioURL, lazyAudioURL1, "load sets currentAudioURL")
checkEqual(playerBar.durationSeconds, 120, "load applies durationHint")
checkEqual(playerBar.hasActivePlayer, false, "idle loaded lecture does not create AVPlayer")

playerBar.seek(to: 30, autoPlay: false)
checkEqual(playerBar.currentTimeSeconds, 30, "idle seek updates currentTimeSeconds")
checkEqual(playerBar.hasActivePlayer, false, "idle seek does not create AVPlayer")

playerBar.skip(by: 15)
checkEqual(playerBar.currentTimeSeconds, 45, "idle skip updates currentTimeSeconds")
checkEqual(playerBar.hasActivePlayer, false, "idle skip does not create AVPlayer")

playerBar.load(audioURL: lazyAudioURL1, durationHint: 120)
checkEqual(playerBar.currentTimeSeconds, 45, "reloading same idle URL preserves scrubbed position")
checkEqual(playerBar.hasActivePlayer, false, "reloading same idle URL keeps AVPlayer deferred")

playerBar.setPlaybackDisabled(true, reason: "Recording")
playerBar.seek(to: 10, autoPlay: true)
checkEqual(playerBar.hasActivePlayer, false, "autoplay seek while playback disabled does not create AVPlayer")
playerBar.setPlaybackDisabled(false)

playerBar.togglePlayPause()
checkEqual(playerBar.hasActivePlayer, true, "pressing play instantiates AVPlayer")

playerBar.load(audioURL: lazyAudioURL2, durationHint: 60)
checkEqual(playerBar.currentAudioURL, lazyAudioURL2, "switching lectures updates currentAudioURL")
checkEqual(playerBar.hasActivePlayer, false, "switching lectures tears down previous AVPlayer without eagerly creating a new one")

playerBar.seek(to: 10, autoPlay: true)
checkEqual(playerBar.hasActivePlayer, true, "autoplay seek on idle lecture instantiates AVPlayer")
playerBar.stopAndClear()
checkEqual(playerBar.hasActivePlayer, false, "stopAndClear tears down AVPlayer")

let textView = TimestampAwareNotesTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
var seekCaptured: TimeInterval?
textView.onTimestampSeek = { seekCaptured = $0 }
check(textView.onTimestampSeek != nil, "TimestampAwareNotesTextView stores onTimestampSeek")
checkEqual(seekCaptured, nil, "no accidental seek fired on init")

let pill = AdaptiveBottomPillView(actions: MainWindowPillActions(
    onStartRecording: {}, onTogglePause: {}, onStopRecording: {}, onMakeNote: {},
    onSelectTemplate: { _ in }, onSelectTemplateAndRegenerate: { _ in },
    onOpenTemplatesFolder: {}, onOpenNote: {}, onExportPDF: {}, onExportWord: {}, onOpenInObsidian: {}, onRevealInFinder: {}
))
pill.frame = NSRect(x: 0, y: 0, width: 320, height: 44)
pill.updateTrackingAreas()
pill.resetCursorRects()
if let moveEvent = NSEvent.mouseEvent(
    with: .mouseMoved, location: NSPoint(x: 40, y: 20), modifierFlags: [],
    timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 0, pressure: 0
) {
    pill.cursorUpdate(with: moveEvent)
    pill.mouseMoved(with: moveEvent)
    pill.mouseEntered(with: moveEvent)
}
check(pill.frame.height == 44, "AdaptiveBottomPillView handles cursor rects and updates cleanly")

if failures > 0 {
    print("FAILED: \(failures) failed, \(passed) passed")
    exit(1)
}
print("OK: all \(passed) assertions passed")
    }
}
