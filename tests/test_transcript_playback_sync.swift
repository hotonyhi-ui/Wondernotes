import Foundation

@main
struct TranscriptPlaybackSyncTests {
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

    static func main() {
        // 1. Plain punctuated English transcript splitting & proportional mapping
        do {
            let text = "First sentence introduces the topic clearly. Second sentence adds supporting detail and context. Third sentence wraps up the main takeaway."
            let cues = TranscriptPlaybackSync.buildCues(transcript: text, segments: nil, duration: 30.0)
            expect(cues.count == 3, "expected 3 sentence cues, got \(cues.count)")
            expect(cues.allSatisfy(\.isApproximate), "proportional cues should be marked approximate")
            expect(abs((cues.first?.start ?? -1) - 0.0) < 0.01, "first cue starts at 0")
            expect(abs((cues.last?.end ?? -1) - 30.0) < 0.01, "last cue ends at duration")
            for i in 1..<cues.count {
                expect(cues[i].start >= cues[i - 1].start, "cues sorted by start")
                expect(cues[i].utf16Range.location >= cues[i - 1].utf16Range.location + cues[i - 1].utf16Range.length, "non-overlapping UTF-16 ranges")
            }
        }

        // 2. Unpunctuated English transcript (like real ASR output)
        do {
            let words = (1...50).map { "word\($0)" }.joined(separator: " ")
            let cues = TranscriptPlaybackSync.buildCues(transcript: words, segments: nil, duration: 60.0)
            expect(cues.count >= 3 && cues.count <= 6, "expected 3–6 word-chunk cues for 50 words, got \(cues.count)")
            let nsLen = (words as NSString).length
            for cue in cues {
                expect(cue.utf16Range.length > 0 && cue.utf16Range.location + cue.utf16Range.length <= nsLen, "valid UTF-16 bounds")
                expect(cue.end > cue.start, "positive duration")
            }
            expect(abs((cues.last?.end ?? 0) - 60.0) < 0.01, "last unpunctuated cue reaches duration")
        }

        // 3. CJK / emoji transcript splitting with UTF-16 accuracy
        do {
            let text = "🎙️ 第一句講解系統設計嘅核心概念。第二句解釋分散式共識同埋容錯機制！第三句總結今日嘅重點內容。"
            let ns = text as NSString
            let cues = TranscriptPlaybackSync.buildCues(transcript: text, segments: nil, duration: 45.0)
            expect(cues.count == 3, "expected 3 CJK cues, got \(cues.count)")
            expect(ns.substring(with: cues[0].utf16Range).hasPrefix("🎙️"), "emoji preserved at start of UTF-16 range")
            expect(ns.substring(with: cues[2].utf16Range).contains("總結"), "last CJK cue maps to expected text")
        }

        // 4. Exact timed segment alignment + automatic subdivision of a 60s chunk
        do {
            let longSeg = "Leader election starts when followers stop receiving heartbeats from the current leader. Candidates increment the term number and request votes from peers. A server wins once it collects a majority quorum across the cluster."
            let shortSeg = "That concludes the Raft overview."
            let transcript = "\(longSeg)\n\n\(shortSeg)"
            let segments = [
                TranscriptTimedSegment(start: 0.0, end: 60.0, text: longSeg),
                TranscriptTimedSegment(start: 60.0, end: 70.0, text: shortSeg),
            ]
            let cues = TranscriptPlaybackSync.buildCues(transcript: transcript, segments: segments, duration: 70.0)
            expect(cues.count >= 4, "expected 60s segment to subdivide into multiple sub-cues, got \(cues.count)")
            expect(cues.allSatisfy { !$0.isApproximate }, "aligned segment cues should not be marked approximate")
            expect(abs((cues.first?.start ?? -1) - 0.0) < 0.01, "first aligned cue starts at 0")
            expect(abs((cues.last?.start ?? -1) - 60.0) < 0.01, "last cue aligns to 60s segment")
            expect(abs((cues.last?.end ?? -1) - 70.0) < 0.01, "last cue ends at 70s")
        }

        // 5. activeCueIndex(at:) boundary checks
        do {
            let cues = [
                TranscriptCue(start: 0, end: 10, utf16Range: NSRange(location: 0, length: 10), isApproximate: false),
                TranscriptCue(start: 10, end: 25, utf16Range: NSRange(location: 11, length: 15), isApproximate: false),
                TranscriptCue(start: 25, end: 40, utf16Range: NSRange(location: 27, length: 12), isApproximate: false),
            ]
            expect(TranscriptPlaybackSync.activeCueIndex(at: -1, in: cues) == 0, "negative time clamps to 0")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 0, in: cues) == 0, "t=0 selects cue 0")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 9.99, in: cues) == 0, "t=9.99 selects cue 0")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 10.0, in: cues) == 1, "t=10.0 selects cue 1")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 25.0, in: cues) == 2, "t=25.0 selects cue 2")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 99.0, in: cues) == 2, "t>end clamps to last cue")
            expect(TranscriptPlaybackSync.activeCueIndex(at: 5.0, in: []) == nil, "empty cues returns nil")
        }

        // 6. cue(atUTF16Index:) lookup on text and inter-cue whitespace
        do {
            let cues = [
                TranscriptCue(start: 0, end: 10, utf16Range: NSRange(location: 0, length: 10), isApproximate: true),
                TranscriptCue(start: 10, end: 20, utf16Range: NSRange(location: 12, length: 8), isApproximate: true),
            ]
            expect(TranscriptPlaybackSync.cue(atUTF16Index: 4, in: cues)?.start == 0, "click inside cue 0")
            expect(TranscriptPlaybackSync.cue(atUTF16Index: 15, in: cues)?.start == 10, "click inside cue 1")
            expect(TranscriptPlaybackSync.cue(atUTF16Index: 11, in: cues) != nil, "click in inter-cue gap returns nearest cue")
        }

        // 7. saveSegments / loadSegments atomic round-trip & corrupt file safety
        do {
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ln-sync-test-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tmpDir) }

            let txtURL = tmpDir.appendingPathComponent("lecture-2026-12-20_10-00-00.txt")
            let sidecar = TranscriptPlaybackSync.segmentsSidecarURL(forTranscriptURL: txtURL)
            expect(sidecar.lastPathComponent == "lecture-2026-12-20_10-00-00.txt.segments.json", "sidecar naming")

            let sample = [
                TranscriptTimedSegment(start: 0.0, end: 6.0, text: "Hello world."),
                TranscriptTimedSegment(start: 6.0, end: 12.5, text: "Next chunk."),
            ]
            TranscriptPlaybackSync.saveSegments(sample, to: sidecar)
            let loaded = TranscriptPlaybackSync.loadSegments(from: sidecar)
            expect(loaded == sample, "segments JSON round-trip matches")

            let corruptURL = tmpDir.appendingPathComponent("corrupt.segments.json")
            try? "{not valid json".write(to: corruptURL, atomically: true, encoding: .utf8)
            expect(TranscriptPlaybackSync.loadSegments(from: corruptURL) == nil, "corrupt JSON safely returns nil")

            let audioURL = tmpDir.appendingPathComponent("lecture-2026-12-20_10-00-00.m4a")
            try? Data().write(to: audioURL)
            let liveSidecar = TranscriptPlaybackSync.liveSegmentsSidecarURL(forAudioURL: audioURL)
            let liveSample = [
                TranscriptTimedSegment(start: 0.0, end: 4.0, text: "Live partial caption."),
            ]
            TranscriptPlaybackSync.saveSegments(liveSample, to: liveSidecar)

            try? "Final transcript after Make note.".write(to: txtURL, atomically: true, encoding: .utf8)
            try? FileManager.default.removeItem(at: sidecar)
            let afterFinal = TranscriptPlaybackSync.loadPlaybackSegments(transcriptURL: txtURL, audioURL: audioURL)
            expect(afterFinal == nil, "finished transcript without a sidecar does not reuse live captions")

            TranscriptPlaybackSync.saveSegments(sample, to: sidecar)
            let preferredFinal = TranscriptPlaybackSync.loadPlaybackSegments(transcriptURL: txtURL, audioURL: audioURL)
            expect(preferredFinal == sample, "finished transcript sidecar wins over live captions")

            try? FileManager.default.removeItem(at: txtURL)
            try? FileManager.default.removeItem(at: sidecar)
            let liveOnly = TranscriptPlaybackSync.loadPlaybackSegments(transcriptURL: txtURL, audioURL: audioURL)
            expect(liveOnly == liveSample, "live sidecar is used before a final transcript exists")
        }

        // 8. Empty transcript / zero duration edge cases
        do {
            expect(TranscriptPlaybackSync.buildCues(transcript: "   \n ", segments: nil, duration: 10).isEmpty, "whitespace transcript returns []")
            expect(TranscriptPlaybackSync.buildCues(transcript: "Hello.", segments: nil, duration: 0).isEmpty, "zero duration with no segments returns []")
        }

        // 9. Word-level tokenization for English punctuated cues (with pause weighting)
        do {
            let text = "Hello, world. Raft splits consensus cleanly."
            let ns = text as NSString
            let cues = TranscriptPlaybackSync.buildCues(transcript: text, segments: nil, duration: 12.0)
            let tokens = TranscriptPlaybackSync.buildWordTokens(transcript: text, cues: cues)
            expect(tokens.count == 6, "expected 6 English word tokens, got \(tokens.count)")
            expect(ns.substring(with: tokens[0].utf16Range) == "Hello,", "first token includes comma")
            expect(ns.substring(with: tokens[1].utf16Range) == "world.", "second token includes period")
            expect(ns.substring(with: tokens[5].utf16Range) == "cleanly.", "last token matches cleanly.")
            expect(abs(tokens[0].start - 0.0) < 0.01, "first word token starts at 0")
            expect(abs(tokens[5].end - 12.0) < 0.01, "last word token ends at duration")
            for i in 1..<tokens.count {
                expect(tokens[i].start >= tokens[i - 1].start, "word tokens monotonic")
                expect(tokens[i].utf16Range.location >= tokens[i - 1].utf16Range.location + tokens[i - 1].utf16Range.length, "word tokens non-overlapping")
            }
            // Period pause bonus makes "world." (5 visible + 1.8) longer than "Hello," (5 visible + 0.8)
            let helloDur = tokens[0].end - tokens[0].start
            let worldDur = tokens[1].end - tokens[1].start
            expect(worldDur > helloDur, "period pause weight > comma pause weight")
        }

        // 10. Word-level tokenization for CJK + emoji runs
        do {
            let text = "🎙️ 分散式共識嘅核心概念。"
            let ns = text as NSString
            let cues = TranscriptPlaybackSync.buildCues(transcript: text, segments: nil, duration: 10.0)
            let tokens = TranscriptPlaybackSync.buildWordTokens(transcript: text, cues: cues)
            expect(tokens.count >= 5, "expected CJK run split into smooth beats, got \(tokens.count)")
            expect(ns.substring(with: tokens[0].utf16Range) == "🎙️", "emoji kept as standalone UTF-16 token")
            for t in tokens {
                expect(t.utf16Range.length > 0 && t.utf16Range.location + t.utf16Range.length <= ns.length, "CJK word token in UTF-16 bounds")
                expect(t.end > t.start, "CJK word token has positive duration")
            }
        }

        // 11. activeWordIndex(at:) and wordToken(atUTF16Index:)
        do {
            let tokens = [
                TranscriptWordToken(start: 0.0, end: 1.5, utf16Range: NSRange(location: 0, length: 5), cueIndex: 0),
                TranscriptWordToken(start: 1.5, end: 3.0, utf16Range: NSRange(location: 6, length: 5), cueIndex: 0),
                TranscriptWordToken(start: 3.0, end: 5.0, utf16Range: NSRange(location: 12, length: 4), cueIndex: 1),
            ]
            expect(TranscriptPlaybackSync.activeWordIndex(at: -0.5, in: tokens) == 0, "negative clamps to word 0")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 0.0, in: tokens) == 0, "t=0 selects word 0")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 1.49, in: tokens) == 0, "t=1.49 selects word 0")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 1.5, in: tokens) == 1, "t=1.5 selects word 1")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 3.8, in: tokens) == 2, "t=3.8 selects word 2")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 10.0, in: tokens) == 2, "past end clamps to last word")
            expect(TranscriptPlaybackSync.activeWordIndex(at: 1.0, in: []) == nil, "empty tokens returns nil")

            expect(TranscriptPlaybackSync.wordToken(atUTF16Index: 2, in: tokens)?.start == 0.0, "click inside word 0")
            expect(TranscriptPlaybackSync.wordToken(atUTF16Index: 8, in: tokens)?.start == 1.5, "click inside word 1")
            expect(TranscriptPlaybackSync.wordToken(atUTF16Index: 5, in: tokens) != nil, "click on space returns nearest word")
        }

        // 12. Sidecar permissions (0o600), symlink rejection, and surrogate-boundary segment alignment
        do {
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ln-sync-sec-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tmpDir) }

            let sidecar = tmpDir.appendingPathComponent("secure.segments.json")
            let sample = [TranscriptTimedSegment(start: 0.0, end: 2.0, text: "Secure segment.")]
            TranscriptPlaybackSync.saveSegments(sample, to: sidecar)
            let attrs = try? FileManager.default.attributesOfItem(atPath: sidecar.path)
            let perms = (attrs?[.posixPermissions] as? NSNumber)?.intValue
            expect(perms == 0o600, "saveSegments writes 0o600 permissions, got \(String(describing: perms))")

            let link = tmpDir.appendingPathComponent("link.segments.json")
            try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: sidecar)
            expect(TranscriptPlaybackSync.loadSegments(from: link) == nil, "loadSegments ignores symlinked sidecar files")

            // Window size for short segment is max(400, needleLen * 16). Place surrogate emoji across UTF-16 offset 399..402.
            let prefix = String(repeating: "a", count: 380)
            let transcript = prefix + "short needle.     🎙️ tail"
            let seg = [TranscriptTimedSegment(start: 0.0, end: 5.0, text: "short needle.")]
            let cues = TranscriptPlaybackSync.buildCues(transcript: transcript, segments: seg, duration: 5.0)
            expect(cues.count == 1 && !cues[0].isApproximate, "surrogate boundary at search window edge still aligns segment")

            // Short segment (> 400 UTF-16 units after unaligned/edited prefix) still aligns via remainder fallback.
            let unalignedPrefix = String(repeating: "edited intro word ", count: 35) // > 600 UTF-16 units
            let longEditedTranscript = unalignedPrefix + "Short tail segment. Next sentence follows cleanly."
            let segsWithGap = [
                TranscriptTimedSegment(start: 0.0, end: 5.0, text: "Short tail segment."),
                TranscriptTimedSegment(start: 5.0, end: 10.0, text: "Next sentence follows cleanly."),
            ]
            let gapCues = TranscriptPlaybackSync.buildCues(transcript: longEditedTranscript, segments: segsWithGap, duration: 10.0)
            expect(gapCues.count == 2 && !gapCues[0].isApproximate && !gapCues[1].isApproximate,
                   "short segment after >400 UTF-16 unaligned text aligns cleanly (got \(gapCues.count) cues)")
        }

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
