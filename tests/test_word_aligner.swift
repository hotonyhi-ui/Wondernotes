import Foundation

@main
struct WordAlignerTests {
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

    static func main() async {
        // 1. Leading silence preservation + pause-aware playbackState
        do {
            let transcript = "Google dropped over 100 updates to anygravity last month."
            let ref = [
                ReferenceTimedWord(start: 13.74, end: 14.04, text: "Google"),
                ReferenceTimedWord(start: 14.04, end: 14.40, text: "dropped"),
                ReferenceTimedWord(start: 14.40, end: 14.64, text: "over"),
                ReferenceTimedWord(start: 14.64, end: 14.94, text: "100"),
                ReferenceTimedWord(start: 14.94, end: 15.42, text: "updates"),
                ReferenceTimedWord(start: 15.42, end: 15.54, text: "to"),
                ReferenceTimedWord(start: 15.54, end: 16.02, text: "antigravity"), // fuzzy match vs "anygravity"
                ReferenceTimedWord(start: 16.26, end: 16.32, text: "last"),
                ReferenceTimedWord(start: 16.32, end: 16.68, text: "month."),
            ]
            let tokens = TranscriptWordAligner.alignTranscript(transcript, to: ref, duration: 50.4)
            expect(tokens.count == 9, "expected 9 aligned tokens, got \(tokens.count)")
            expect(abs((tokens.first?.start ?? 0) - 13.74) < 0.05, "word 0 starts at 13.74s, got \(tokens.first?.start ?? -1)")
            expect(abs((tokens[6].start) - 15.54) < 0.05, "fuzzy 'anygravity' matched 'antigravity' at 15.54s, got \(tokens[6].start)")

            let nsLen = (transcript as NSString).length
            let silentState = TranscriptPlaybackSync.playbackState(at: 5.0, in: tokens, totalUTF16Length: nsLen)
            expect(silentState.spokenPrefixLength == 0 && silentState.activeWordIndex == nil, "no glowing word during leading silence")
            let onsetState = TranscriptPlaybackSync.playbackState(at: 13.80, in: tokens, totalUTF16Length: nsLen)
            expect(onsetState.activeWordIndex == 0, "word 0 glows at 13.80s")
            let endState = TranscriptPlaybackSync.playbackState(at: 20.0, in: tokens, totalUTF16Length: nsLen)
            expect(endState.spokenPrefixLength == nsLen && endState.activeWordIndex == nil, "all spoken after end")
        }

        // 2. Mid-lecture music gap + Simplified/Traditional CJK matching
        do {
            let transcript = "我真係後悔。今天呢部影片。"
            let ns = transcript as NSString
            let ref = [
                ReferenceTimedWord(start: 0.20, end: 0.50, text: "我"),
                ReferenceTimedWord(start: 0.50, end: 0.78, text: "真"),
                ReferenceTimedWord(start: 0.78, end: 1.02, text: "后"), // Simplified vs Traditional
                ReferenceTimedWord(start: 1.02, end: 1.26, text: "悔"),
                ReferenceTimedWord(start: 12.48, end: 12.78, text: "今"),
                ReferenceTimedWord(start: 12.78, end: 13.10, text: "天"),
                ReferenceTimedWord(start: 13.44, end: 13.62, text: "影"),
                ReferenceTimedWord(start: 13.62, end: 13.74, text: "片"),
            ]
            let tokens = TranscriptWordAligner.alignTranscript(transcript, to: ref, duration: 62.5)
            expect(tokens.count >= 8, "expected >=8 CJK tokens, got \(tokens.count)")

            let gapState = TranscriptPlaybackSync.playbackState(at: 6.0, in: tokens, totalUTF16Length: ns.length)
            expect(gapState.activeWordIndex == nil && gapState.spokenPrefixLength > 0 && gapState.spokenPrefixLength < ns.length,
                   "music gap keeps sentence 1 spoken and nothing glowing (prefix=\(gapState.spokenPrefixLength), active=\(String(describing: gapState.activeWordIndex)))")

            if let jinIdx = tokens.firstIndex(where: { ns.substring(with: $0.utf16Range).contains("今") }) {
                expect(abs(tokens[jinIdx].start - 12.48) < 0.05, "'今' aligns right after music gap at 12.48s, got \(tokens[jinIdx].start)")
                let afterGap = TranscriptPlaybackSync.playbackState(at: 12.60, in: tokens, totalUTF16Length: ns.length)
                expect(afterGap.activeWordIndex == jinIdx, "'今' highlights at 12.60s")
            } else {
                expect(false, "could not find '今' token")
            }
        }

        // 3. Cache save/load + transcript hash invalidation
        do {
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ln-align-test-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tmpDir) }

            let audioURL = tmpDir.appendingPathComponent("sample.m4a")
            try? Data(repeating: 0x11, count: 128).write(to: audioURL)
            let cacheURL = TranscriptWordAligner.wordsSidecarURL(forTranscriptURL: tmpDir.appendingPathComponent("sample.txt"))
            let transcript = "Alpha beta gamma"
            let sample = [
                TranscriptWordToken(start: 1.0, end: 1.5, utf16Range: NSRange(location: 0, length: 5), cueIndex: 0),
                TranscriptWordToken(start: 1.5, end: 2.0, utf16Range: NSRange(location: 6, length: 4), cueIndex: 0),
            ]
            TranscriptWordAligner.saveCachedAlignment(sample, source: "apple-speech", transcript: transcript, audioURL: audioURL, to: cacheURL)
            let loaded = TranscriptWordAligner.loadCachedAlignment(from: cacheURL, transcript: transcript, audioURL: audioURL)
            expect(loaded == sample, "cache round-trip matches")
            expect(TranscriptWordAligner.loadCachedAlignment(from: cacheURL, transcript: "Changed text", audioURL: audioURL) == nil, "cache invalidates on transcript edit")
            expect(
                TranscriptWordAligner.loadImmediateCachedAlignment(from: cacheURL, transcript: transcript, audioURL: audioURL) == sample,
                "speech cache is reused immediately"
            )

            TranscriptWordAligner.saveCachedAlignment(sample, source: "audio-vad", transcript: transcript, audioURL: audioURL, to: cacheURL)
            expect(
                TranscriptWordAligner.loadCachedAlignment(from: cacheURL, transcript: transcript, audioURL: audioURL) == sample,
                "vad cache still loads through the generic reader"
            )
            expect(
                TranscriptWordAligner.loadImmediateCachedAlignment(from: cacheURL, transcript: transcript, audioURL: audioURL) == nil,
                "vad cache is not reused immediately so forced alignment can retry"
            )
        }

        // 4. Real recording check: English with 13.74s leading silence
        do {
            let recordings = LectureNotesPaths.recordingsDirectoryURL
            let audioURL = recordings.appendingPathComponent("lecture-2026-12-18_23-13-24.m4a")
            let txURL = recordings.appendingPathComponent("lecture-2026-12-18_23-13-24.txt")
            if FileManager.default.fileExists(atPath: audioURL.path),
               let tx = try? String(contentsOf: txURL, encoding: .utf8) {
                let ns = tx as NSString
                let t0 = Date()
                let tokens = await TranscriptWordAligner.alignAsync(transcript: tx, audioURL: audioURL, duration: 50.4, localeHint: "en_US", cacheURL: nil)
                let dt = Date().timeIntervalSince(t0)
                let firstStart = tokens.first?.start ?? -1
                let firstText = tokens.first.map { ns.substring(with: $0.utf16Range) } ?? ""
                print(String(format: "Real EN (50.4s): %.2fs, %d words, word[0]='%@' @ %.2fs", dt, tokens.count, firstText, firstStart))
                expect(tokens.count >= 50, "real EN produced >=50 aligned words")
                expect(firstStart >= 12.5 && firstStart <= 14.8, "real EN word[0] aligned near 13.7s onset (got \(firstStart))")
            }
        }

        // 5. Real recording check: Cantonese with 11s music intro (1.74s -> 12.48s)
        do {
            let recordings = LectureNotesPaths.recordingsDirectoryURL
            let audioURL = recordings.appendingPathComponent("lecture-2026-12-17_23-35-04.m4a")
            let txURL = recordings.appendingPathComponent("lecture-2026-12-17_23-35-04.qwen-yue-en-app-chunked.txt")
            if FileManager.default.fileExists(atPath: audioURL.path),
               let tx = try? String(contentsOf: txURL, encoding: .utf8) {
                let ns = tx as NSString
                let t0 = Date()
                let tokens = await TranscriptWordAligner.alignAsync(transcript: tx, audioURL: audioURL, duration: 62.56, localeHint: "yue_HK", cacheURL: nil)
                let dt = Date().timeIntervalSince(t0)
                let jinToken = tokens.first { ns.substring(with: $0.utf16Range).contains("今") }
                print(String(format: "Real YUE (62.6s): %.2fs, %d tokens, '今' @ %.2fs", dt, tokens.count, jinToken?.start ?? -1))
                expect(tokens.count >= 50, "real YUE produced >=50 aligned tokens")
                if let jinStart = jinToken?.start {
                    expect(jinStart >= 11.5 && jinStart <= 13.5, "real YUE '今' aligned near 12.48s after music intro (got \(jinStart))")
                } else {
                    expect(false, "could not find '今' in real YUE transcript")
                }
            }
        }

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
