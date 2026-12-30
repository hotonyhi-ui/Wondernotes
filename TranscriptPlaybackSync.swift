import Foundation

struct TranscriptTimedSegment: Codable, Equatable, Sendable {
    let start: Double
    let end: Double
    let text: String
}

struct TranscriptCue: Equatable, Sendable {
    let start: Double
    let end: Double
    let utf16Range: NSRange
    let isApproximate: Bool
}

struct TranscriptWordToken: Equatable, Sendable {
    let start: Double
    let end: Double
    let utf16Range: NSRange
    let cueIndex: Int
}

struct TranscriptPlaybackState: Equatable, Sendable {
    let spokenPrefixLength: Int
    let activeWordIndex: Int?
    let scrollAnchorWordIndex: Int?
}

enum TranscriptPlaybackSync {
    private static let longSegmentDurationThreshold: TimeInterval = 14.0
    private static let longSegmentCharThreshold: Int = 90
    private static let targetCueMinChars: Int = 55
    private static let targetCueMaxChars: Int = 120
    private static let targetWordChunkMin: Int = 10
    private static let targetWordChunkMax: Int = 18

    static func segmentsSidecarURL(forTranscriptURL transcriptURL: URL) -> URL {
        URL(fileURLWithPath: transcriptURL.path + ".segments.json")
    }

    static func liveSegmentsSidecarURL(forAudioURL audioURL: URL) -> URL {
        audioURL.deletingPathExtension().appendingPathExtension("live.segments.json")
    }

    static func loadSegments(from url: URL) -> [TranscriptTimedSegment]? {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([TranscriptTimedSegment].self, from: data) else {
            return nil
        }
        let cleaned = decoded.compactMap { seg -> TranscriptTimedSegment? in
            let trimmed = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  seg.start.isFinite,
                  seg.end.isFinite,
                  seg.start >= 0,
                  seg.end > seg.start else {
                return nil
            }
            return TranscriptTimedSegment(start: seg.start, end: seg.end, text: trimmed)
        }
        return cleaned.isEmpty ? nil : cleaned
    }

    static func loadPlaybackSegments(
        transcriptURL: URL?,
        audioURL: URL?,
        fileManager: FileManager = .default
    ) -> [TranscriptTimedSegment]? {
        if let transcriptURL {
            let sidecar = segmentsSidecarURL(forTranscriptURL: transcriptURL)
            if let segments = loadSegments(from: sidecar) {
                return segments
            }
            if fileManager.fileExists(atPath: transcriptURL.path),
               let text = try? String(contentsOf: transcriptURL, encoding: .utf8),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return nil
            }
        }
        if let audioURL {
            return loadSegments(from: liveSegmentsSidecarURL(forAudioURL: audioURL))
        }
        return nil
    }

    static func saveSegments(_ segments: [TranscriptTimedSegment], to url: URL) {
        let valid = segments.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.start.isFinite
                && $0.end.isFinite
                && $0.start >= 0
                && $0.end > $0.start
        }
        guard !valid.isEmpty else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(valid) else { return }
        do {
            try data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // Best-effort sidecar persistence
        }
    }

    static func buildCues(
        transcript: String,
        segments: [TranscriptTimedSegment]?,
        duration: TimeInterval
    ) -> [TranscriptCue] {
        let nsText = transcript as NSString
        guard nsText.length > 0,
              !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        let validSegments = (segments ?? []).filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.start.isFinite
                && $0.end.isFinite
                && $0.start >= 0
                && $0.end > $0.start
        }.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }

        if !validSegments.isEmpty {
            let aligned = alignSegments(validSegments, in: transcript)
            let requiredMatches = max(1, (validSegments.count + 1) / 2)
            if aligned.count >= requiredMatches {
                var expanded: [TranscriptCue] = []
                expanded.reserveCapacity(aligned.count * 2)
                for cue in aligned {
                    let span = cue.end - cue.start
                    let subText = nsText.substring(with: cue.utf16Range)
                    if span > longSegmentDurationThreshold && subText.count > longSegmentCharThreshold {
                        let subRanges = splitIntoNaturalRanges(text: subText, baseOffset: cue.utf16Range.location)
                        if subRanges.count > 1 {
                            expanded.append(contentsOf: assignProportionalTimes(
                                ranges: subRanges,
                                in: nsText,
                                start: cue.start,
                                end: cue.end,
                                isApproximate: false
                            ))
                            continue
                        }
                    }
                    expanded.append(cue)
                }
                let sanitized = sanitizeCues(expanded, maxLength: nsText.length)
                if !sanitized.isEmpty {
                    return sanitized
                }
            }
        }

        let effectiveDuration: TimeInterval
        if duration.isFinite && duration > 0 {
            effectiveDuration = duration
        } else if let maxSegEnd = validSegments.map(\.end).max(), maxSegEnd > 0 {
            effectiveDuration = maxSegEnd
        } else {
            return []
        }

        let ranges = splitIntoNaturalRanges(text: transcript, baseOffset: 0)
        guard !ranges.isEmpty else { return [] }
        let cues = assignProportionalTimes(
            ranges: ranges,
            in: nsText,
            start: 0,
            end: effectiveDuration,
            isApproximate: true
        )
        return sanitizeCues(cues, maxLength: nsText.length)
    }

    static func activeCueIndex(at time: TimeInterval, in cues: [TranscriptCue]) -> Int? {
        guard !cues.isEmpty, time.isFinite else { return nil }
        if time < cues[0].start {
            return 0
        }
        var low = 0
        var high = cues.count - 1
        var candidate = cues.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let cue = cues[mid]
            if time < cue.start {
                high = mid - 1
            } else if time >= cue.end {
                candidate = mid
                low = mid + 1
            } else {
                return mid
            }
        }
        return min(max(0, candidate), cues.count - 1)
    }

    static func cue(atUTF16Index index: Int, in cues: [TranscriptCue]) -> TranscriptCue? {
        guard !cues.isEmpty, index >= 0 else { return nil }
        for cue in cues {
            let start = cue.utf16Range.location
            let end = start + cue.utf16Range.length
            if index >= start && index < end {
                return cue
            }
        }
        // Nearest cue fallback for clicks on inter-cue whitespace.
        var best: TranscriptCue?
        var bestDistance = Int.max
        for cue in cues {
            let start = cue.utf16Range.location
            let end = start + cue.utf16Range.length
            let dist = index < start ? (start - index) : (index - max(start, end - 1))
            if dist < bestDistance {
                bestDistance = dist
                best = cue
            }
        }
        return best
    }

    static func buildWordTokens(transcript: String, cues: [TranscriptCue]) -> [TranscriptWordToken] {
        let nsText = transcript as NSString
        guard nsText.length > 0, !cues.isEmpty else { return [] }

        var tokens: [TranscriptWordToken] = []
        tokens.reserveCapacity(cues.count * 10)

        for (cueIndex, cue) in cues.enumerated() {
            let cueRange = cue.utf16Range
            guard cueRange.location >= 0,
                  cueRange.length > 0,
                  cueRange.location + cueRange.length <= nsText.length,
                  cue.end > cue.start else {
                continue
            }

            let cueText = nsText.substring(with: cueRange)
            let localRanges = splitIntoWordTokenRanges(cueText, baseOffset: cueRange.location, in: nsText)
            guard !localRanges.isEmpty else { continue }

            let weights = localRanges.map { range -> Double in
                let sub = nsText.substring(with: range)
                let visibleChars = sub.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }
                var weight = Double(max(1, visibleChars))
                if let last = sub.last {
                    if ".!?。！？".contains(last) {
                        weight += 1.8
                    } else if ",;:，、".contains(last) {
                        weight += 0.8
                    }
                }
                return weight
            }

            let totalWeight = weights.reduce(0, +)
            guard totalWeight > 0 else { continue }

            let span = cue.end - cue.start
            var accWeight = 0.0
            var cursor = cue.start
            for (idx, range) in localRanges.enumerated() {
                accWeight += weights[idx]
                let nextEnd: TimeInterval
                if idx == localRanges.count - 1 {
                    nextEnd = cue.end
                } else {
                    nextEnd = min(cue.end, cue.start + span * (accWeight / totalWeight))
                }
                let safeEnd = min(cue.end, max(cursor, nextEnd))
                if safeEnd > cursor {
                    tokens.append(TranscriptWordToken(
                        start: cursor,
                        end: safeEnd,
                        utf16Range: range,
                        cueIndex: cueIndex
                    ))
                }
                cursor = safeEnd
            }
        }

        let sorted = tokens.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.utf16Range.location < rhs.utf16Range.location
        }
        var nonOverlapping: [TranscriptWordToken] = []
        nonOverlapping.reserveCapacity(sorted.count)
        for token in sorted {
            var current = token
            if let prev = nonOverlapping.last, current.start < prev.end {
                if current.start > prev.start {
                    nonOverlapping[nonOverlapping.count - 1] = TranscriptWordToken(
                        start: prev.start,
                        end: current.start,
                        utf16Range: prev.utf16Range,
                        cueIndex: prev.cueIndex
                    )
                } else {
                    guard prev.end < current.end else { continue }
                    current = TranscriptWordToken(
                        start: prev.end,
                        end: current.end,
                        utf16Range: current.utf16Range,
                        cueIndex: current.cueIndex
                    )
                }
            }
            nonOverlapping.append(current)
        }
        return nonOverlapping
    }

    static func activeWordIndex(at time: TimeInterval, in tokens: [TranscriptWordToken]) -> Int? {
        guard !tokens.isEmpty, time.isFinite else { return nil }
        if time < tokens[0].start {
            return 0
        }
        var low = 0
        var high = tokens.count - 1
        var candidate = tokens.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let token = tokens[mid]
            if time < token.start {
                high = mid - 1
            } else if time >= token.end {
                candidate = mid
                low = mid + 1
            } else {
                return mid
            }
        }
        return min(max(0, candidate), tokens.count - 1)
    }

    static func playbackState(
        at time: TimeInterval,
        in tokens: [TranscriptWordToken],
        totalUTF16Length: Int
    ) -> TranscriptPlaybackState {
        let clampedTotal = max(0, totalUTF16Length)
        guard !tokens.isEmpty, time.isFinite else {
            return TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
        }

        // Before speech begins (leading silence/intro): keep all text upcoming with no glowing pill.
        if time < tokens[0].start - 0.08 {
            return TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: 0)
        }

        // Past the final word: mark entire transcript spoken with no glowing pill.
        let lastIdx = tokens.count - 1
        if time > tokens[lastIdx].end + 0.35 {
            return TranscriptPlaybackState(spokenPrefixLength: clampedTotal, activeWordIndex: nil, scrollAnchorWordIndex: lastIdx)
        }

        // Find the last token whose start <= time + 0.08 (tiny look-ahead for crisp perceptual sync).
        var low = 0
        var high = lastIdx
        var candidate = 0
        while low <= high {
            let mid = (low + high) / 2
            if tokens[mid].start - 0.08 <= time {
                candidate = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        let current = tokens[candidate]
        let currentStart = min(max(0, current.utf16Range.location), clampedTotal)
        let currentEnd = min(max(currentStart, current.utf16Range.location + current.utf16Range.length), clampedTotal)

        if time >= current.start - 0.08 && time <= current.end + 0.06 {
            return TranscriptPlaybackState(spokenPrefixLength: currentStart, activeWordIndex: candidate, scrollAnchorWordIndex: candidate)
        }

        // Check gap to the next token. Keep pill steady during brief natural breath pauses (<= 0.35s).
        if candidate + 1 < tokens.count {
            let next = tokens[candidate + 1]
            let gap = next.start - current.end
            if gap <= 0.35 {
                if time < next.start - 0.08 {
                    return TranscriptPlaybackState(spokenPrefixLength: currentStart, activeWordIndex: candidate, scrollAnchorWordIndex: candidate)
                }
                let nextStart = min(max(0, next.utf16Range.location), clampedTotal)
                return TranscriptPlaybackState(spokenPrefixLength: nextStart, activeWordIndex: candidate + 1, scrollAnchorWordIndex: candidate + 1)
            }
            // Longer silence or music interlude: freeze spoken prefix cleanly with no glowing word.
            if time > current.end + 0.35 && time < next.start - 0.08 {
                return TranscriptPlaybackState(spokenPrefixLength: currentEnd, activeWordIndex: nil, scrollAnchorWordIndex: candidate)
            }
            if time <= current.end + 0.35 {
                return TranscriptPlaybackState(spokenPrefixLength: currentStart, activeWordIndex: candidate, scrollAnchorWordIndex: candidate)
            }
        }

        return TranscriptPlaybackState(spokenPrefixLength: currentEnd, activeWordIndex: nil, scrollAnchorWordIndex: candidate)
    }

    static func tokenizeDisplayWordRanges(in text: String) -> [NSRange] {
        let nsText = text as NSString
        guard nsText.length > 0 else { return [] }
        return splitIntoWordTokenRanges(text, baseOffset: 0, in: nsText, cjkBeatLength: 1)
    }

    static func wordToken(atUTF16Index index: Int, in tokens: [TranscriptWordToken]) -> TranscriptWordToken? {
        guard !tokens.isEmpty, index >= 0 else { return nil }
        for token in tokens {
            let start = token.utf16Range.location
            let end = start + token.utf16Range.length
            if index >= start && index < end {
                return token
            }
        }
        var best: TranscriptWordToken?
        var bestDistance = Int.max
        for token in tokens {
            let start = token.utf16Range.location
            let end = start + token.utf16Range.length
            let dist = index < start ? (start - index) : (index - max(start, end - 1))
            if dist < bestDistance {
                bestDistance = dist
                best = token
            }
        }
        return best
    }

    // MARK: - Word Tokenization

    private static func isCJKCharacter(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (0x4E00...0x9FFF).contains(v)       // CJK Unified Ideographs
                || (0x3400...0x4DBF).contains(v)   // CJK Extension A
                || (0xF900...0xFAFF).contains(v)   // CJK Compatibility Ideographs
                || (0x20000...0x2A6DF).contains(v) // CJK Extension B
                || (0x2A700...0x2EBEF).contains(v) // CJK Extensions C-E
                || (0x2F800...0x2FA1F).contains(v) // CJK Compatibility Ideographs Supplement
                || (0x30000...0x323AF).contains(v) // CJK Extensions F-G
                || (0x3040...0x309F).contains(v)   // Hiragana
                || (0x30A0...0x30FF).contains(v)   // Katakana
                || (0xAC00...0xD7AF).contains(v)   // Hangul Syllables
        }
    }

    private static func isTrailingPunctuation(_ ch: Character) -> Bool {
        ",.;:!?，。！？；：、\"')]}」』”’".contains(ch)
    }

    private static func splitIntoWordTokenRanges(
        _ text: String,
        baseOffset: Int,
        in fullNS: NSString,
        cjkBeatLength: Int = 2
    ) -> [NSRange] {
        let chars = Array(text)
        guard !chars.isEmpty else { return [] }

        var rawSpacedRanges: [NSRange] = []
        var inToken = false
        var startUTF16 = 0
        var cursorUTF16 = 0
        for ch in chars {
            let chLen = String(ch).utf16.count
            if ch.isWhitespace {
                if inToken {
                    rawSpacedRanges.append(NSRange(location: baseOffset + startUTF16, length: cursorUTF16 - startUTF16))
                    inToken = false
                }
            } else if !inToken {
                startUTF16 = cursorUTF16
                inToken = true
            }
            cursorUTF16 += chLen
        }
        if inToken {
            rawSpacedRanges.append(NSRange(location: baseOffset + startUTF16, length: cursorUTF16 - startUTF16))
        }

        // Subdivide contiguous CJK runs into smooth spoken beats (attaching trailing punctuation cleanly).
        var result: [NSRange] = []
        for range in rawSpacedRanges {
            let sub = fullNS.substring(with: range)
            if !sub.contains(where: isCJKCharacter) {
                if let trimmed = trimRange(range, in: fullNS) {
                    result.append(trimmed)
                }
                continue
            }

            let subChars = Array(sub)
            var idx = 0
            var localUTF16 = 0
            while idx < subChars.count {
                let ch = subChars[idx]
                if isCJKCharacter(ch) {
                    let beatStart = localUTF16
                    var beatEnd = localUTF16 + String(ch).utf16.count
                    idx += 1
                    var count = 1
                    while count < cjkBeatLength && idx < subChars.count && isCJKCharacter(subChars[idx]) {
                        beatEnd += String(subChars[idx]).utf16.count
                        idx += 1
                        count += 1
                    }
                    // Attach trailing punctuation directly to the beat.
                    while idx < subChars.count && isTrailingPunctuation(subChars[idx]) {
                        beatEnd += String(subChars[idx]).utf16.count
                        idx += 1
                    }
                    let beatRange = NSRange(location: range.location + beatStart, length: beatEnd - beatStart)
                    if let trimmed = trimRange(beatRange, in: fullNS) {
                        result.append(trimmed)
                    }
                    localUTF16 = beatEnd
                } else {
                    let runStart = localUTF16
                    var runEnd = localUTF16 + String(ch).utf16.count
                    idx += 1
                    while idx < subChars.count && !isCJKCharacter(subChars[idx]) {
                        runEnd += String(subChars[idx]).utf16.count
                        idx += 1
                    }
                    let runRange = NSRange(location: range.location + runStart, length: runEnd - runStart)
                    if let trimmed = trimRange(runRange, in: fullNS) {
                        result.append(trimmed)
                    }
                    localUTF16 = runEnd
                }
            }
        }
        return result
    }

    // MARK: - Segment Alignment

    private static func alignSegments(_ segments: [TranscriptTimedSegment], in transcript: String) -> [TranscriptCue] {
        let nsText = transcript as NSString
        var matched: [TranscriptCue] = []
        matched.reserveCapacity(segments.count)
        var cursorUTF16 = 0

        for seg in segments {
            guard cursorUTF16 < nsText.length else { break }
            let remaining = nsText.length - cursorUTF16
            let needleLen = seg.text.utf16.count
            let windowLen = needleLen <= 40
                ? min(remaining, max(400, needleLen * 16))
                : remaining
            let rawRange = NSRange(location: cursorUTF16, length: windowLen)
            let composedRange = nsText.rangeOfComposedCharacterSequences(for: rawRange)
            let safeLength = min(nsText.length - cursorUTF16, max(windowLen, composedRange.location + composedRange.length - cursorUTF16))
            let searchRange = NSRange(location: cursorUTF16, length: safeLength)
            var foundRange = findTolerantRange(of: seg.text, in: nsText, haystackString: transcript, searchRange: searchRange)
            if foundRange == nil && safeLength < remaining {
                // Fall back to the full remaining text when unaligned/edited text exceeds the short local window.
                let fullRemainingRange = NSRange(location: cursorUTF16, length: remaining)
                foundRange = findTolerantRange(of: seg.text, in: nsText, haystackString: transcript, searchRange: fullRemainingRange)
            }
            if let range = foundRange {
                matched.append(TranscriptCue(
                    start: seg.start,
                    end: seg.end,
                    utf16Range: range,
                    isApproximate: false
                ))
                cursorUTF16 = range.location + range.length
            }
        }
        return matched
    }

    private static func findTolerantRange(
        of needle: String,
        in haystack: NSString,
        haystackString: String,
        searchRange: NSRange
    ) -> NSRange? {
        let trimmed = needle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, searchRange.length > 0 else { return nil }

        // Fast exact / case-insensitive match first.
        let direct = haystack.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
        if direct.location != NSNotFound && direct.length > 0 {
            return direct
        }

        // Collapse whitespace in needle into regex pattern allowing flexible whitespace runs.
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return nil }
        let escaped = words.map { NSRegularExpression.escapedPattern(for: $0) }
        let pattern = escaped.joined(separator: "\\s+")
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let hit = regex.firstMatch(in: haystackString, options: [], range: searchRange),
           hit.range.location != NSNotFound && hit.range.length > 0 {
            return hit.range
        }

        // Fallback: match the opening and closing tokens (handles minor punctuation variance).
        if words.count >= 4 {
            let head = NSRegularExpression.escapedPattern(for: words[0])
            let tail = NSRegularExpression.escapedPattern(for: words[words.count - 1])
            let approxPattern = head + "[\\s\\S]{0,\(max(60, trimmed.count + 40))}?" + tail
            if let regex = try? NSRegularExpression(pattern: approxPattern, options: [.caseInsensitive]),
               let hit = regex.firstMatch(in: haystackString, options: [], range: searchRange),
               hit.range.location != NSNotFound && hit.range.length > 0 {
                return hit.range
            }
        }
        return nil
    }

    // MARK: - Natural Text Splitting

    private static let sentenceTerminators = Set<Character>([".", "!", "?", "。", "！", "？"])
    private static let clausePunctuation = Set<Character>([";", ":", ",", "，", "、"])

    private static func splitIntoNaturalRanges(text: String, baseOffset: Int) -> [NSRange] {
        let chars = Array(text)
        let nsText = text as NSString
        guard !chars.isEmpty else { return [] }

        // First split on explicit newlines.
        var paragraphs: [NSRange] = []
        var lineStartUTF16 = 0
        var cursorUTF16 = 0
        for ch in chars {
            let chLen = String(ch).utf16.count
            if ch.isNewline {
                let raw = NSRange(location: lineStartUTF16, length: cursorUTF16 - lineStartUTF16)
                if let trimmed = trimRange(raw, in: nsText) {
                    paragraphs.append(trimmed)
                }
                lineStartUTF16 = cursorUTF16 + chLen
            }
            cursorUTF16 += chLen
        }
        let tailRaw = NSRange(location: lineStartUTF16, length: nsText.length - lineStartUTF16)
        if let trimmed = trimRange(tailRaw, in: nsText) {
            paragraphs.append(trimmed)
        }

        var result: [NSRange] = []
        for para in paragraphs {
            let paraStr = nsText.substring(with: para)
            let sentences = splitParagraph(paraStr, baseOffset: para.location, in: nsText)
            for s in sentences {
                result.append(NSRange(location: baseOffset + s.location, length: s.length))
            }
        }
        return result
    }

    private static func splitParagraph(_ para: String, baseOffset: Int, in fullNS: NSString) -> [NSRange] {
        let chars = Array(para)
        guard !chars.isEmpty else { return [] }

        var sentenceRanges: [NSRange] = []
        var segStart = 0
        var cursor = 0
        var idx = 0

        while idx < chars.count {
            let ch = chars[idx]
            let chLen = String(ch).utf16.count
            let nextEnd = cursor + chLen

            let isSentenceEnd: Bool
            if sentenceTerminators.contains(ch) {
                // Avoid splitting abbreviations/decimals like "3.14" or "e.g." inside a token.
                if ch == "." {
                    let prevIsDigit = idx > 0 && chars[idx - 1].isNumber
                    let nextIsDigit = idx + 1 < chars.count && chars[idx + 1].isNumber
                    var probe = idx + 1
                    while probe < chars.count && "\"')]}」』”’".contains(chars[probe]) {
                        probe += 1
                    }
                    let nextIsSpaceOrEnd = probe >= chars.count || chars[probe].isWhitespace
                    isSentenceEnd = !(prevIsDigit && nextIsDigit) && nextIsSpaceOrEnd
                } else {
                    isSentenceEnd = true
                }
            } else {
                isSentenceEnd = false
            }

            if isSentenceEnd {
                // Consume trailing closing quotes/brackets immediately after terminator.
                var endIdx = idx + 1
                var endUTF16 = nextEnd
                while endIdx < chars.count && "\"')]}」』”’.!?".contains(chars[endIdx]) {
                    if sentenceTerminators.contains(chars[endIdx]) || "\"')]}」』”’".contains(chars[endIdx]) {
                        endUTF16 += String(chars[endIdx]).utf16.count
                        endIdx += 1
                    } else {
                        break
                    }
                }
                let raw = NSRange(location: baseOffset + segStart, length: endUTF16 - segStart)
                if let trimmed = trimRange(raw, in: fullNS) {
                    sentenceRanges.append(trimmed)
                }
                segStart = endUTF16
                cursor = endUTF16
                idx = endIdx
                continue
            }

            cursor = nextEnd
            idx += 1
        }
        if segStart < (para as NSString).length {
            let raw = NSRange(location: baseOffset + segStart, length: (para as NSString).length - segStart)
            if let trimmed = trimRange(raw, in: fullNS) {
                sentenceRanges.append(trimmed)
            }
        }

        // Merge tiny fragments and split overly long sentences cleanly.
        var refined: [NSRange] = []
        for s in sentenceRanges {
            let sStr = fullNS.substring(with: s)
            if sStr.count > targetCueMaxChars {
                refined.append(contentsOf: splitLongChunk(sStr, baseOffset: s.location, in: fullNS))
            } else {
                refined.append(s)
            }
        }

        // Merge consecutive tiny fragments (e.g., short interjections like "Okay.") when safe.
        // Never merge complete CJK sentences ending in fullwidth terminators.
        var merged: [NSRange] = []
        for range in refined {
            if let last = merged.last {
                let lastStr = fullNS.substring(with: last)
                let curStr = fullNS.substring(with: range)
                let combinedLen = (range.location + range.length) - last.location
                let lastIsCJKTerminated = lastStr.last.map { "。！？".contains($0) } ?? false
                let curIsCJKTerminated = curStr.last.map { "。！？".contains($0) } ?? false
                let isTinyLast = !lastIsCJKTerminated && lastStr.count < 18
                let isTinyCur = !curIsCJKTerminated && curStr.count < 18
                if (isTinyLast || isTinyCur) && combinedLen <= targetCueMaxChars {
                    merged[merged.count - 1] = NSRange(location: last.location, length: combinedLen)
                    continue
                }
            }
            merged.append(range)
        }
        return merged
    }

    private static func splitLongChunk(_ chunk: String, baseOffset: Int, in fullNS: NSString) -> [NSRange] {
        // First try clause punctuation.
        let chars = Array(chunk)
        var clauseRanges: [NSRange] = []
        var segStart = 0
        var cursor = 0
        for ch in chars {
            let chLen = String(ch).utf16.count
            let nextEnd = cursor + chLen
            if clausePunctuation.contains(ch) && (cursor - segStart) >= targetCueMinChars / 2 {
                let raw = NSRange(location: baseOffset + segStart, length: nextEnd - segStart)
                if let trimmed = trimRange(raw, in: fullNS) {
                    clauseRanges.append(trimmed)
                }
                segStart = nextEnd
            }
            cursor = nextEnd
        }
        let chunkUTF16Len = (chunk as NSString).length
        if segStart < chunkUTF16Len {
            let raw = NSRange(location: baseOffset + segStart, length: chunkUTF16Len - segStart)
            if let trimmed = trimRange(raw, in: fullNS) {
                clauseRanges.append(trimmed)
            }
        }

        if clauseRanges.count > 1 && clauseRanges.allSatisfy({ fullNS.substring(with: $0).count <= targetCueMaxChars }) {
            return clauseRanges
        }

        // Fallback: split any still-oversized range by word boundaries (or char count for CJK with no spaces).
        var result: [NSRange] = []
        for range in (clauseRanges.isEmpty ? [NSRange(location: baseOffset, length: chunkUTF16Len)] : clauseRanges) {
            let sub = fullNS.substring(with: range)
            if sub.count <= targetCueMaxChars {
                result.append(range)
                continue
            }
            if sub.contains(where: { $0.isWhitespace }) {
                result.append(contentsOf: splitByWords(sub, baseOffset: range.location, in: fullNS))
            } else {
                result.append(contentsOf: splitByCharWindow(sub, baseOffset: range.location, in: fullNS))
            }
        }
        return result
    }

    private static func splitByWords(_ text: String, baseOffset: Int, in fullNS: NSString) -> [NSRange] {
        let ns = text as NSString
        var wordRanges: [NSRange] = []
        var inWord = false
        var wordStart = 0
        var idx = 0
        for ch in text {
            let len = String(ch).utf16.count
            if ch.isWhitespace {
                if inWord {
                    wordRanges.append(NSRange(location: wordStart, length: idx - wordStart))
                    inWord = false
                }
            } else if !inWord {
                wordStart = idx
                inWord = true
            }
            idx += len
        }
        if inWord {
            wordRanges.append(NSRange(location: wordStart, length: ns.length - wordStart))
        }
        guard !wordRanges.isEmpty else { return [] }

        var result: [NSRange] = []
        var i = 0
        while i < wordRanges.count {
            let startLoc = wordRanges[i].location
            var endIdx = i
            var wordCount = 1
            while endIdx + 1 < wordRanges.count {
                let candidateEnd = wordRanges[endIdx + 1].location + wordRanges[endIdx + 1].length
                let candidateChars = candidateEnd - startLoc
                let remainingWords = wordRanges.count - (endIdx + 1)
                if wordCount >= targetWordChunkMax || candidateChars > targetCueMaxChars {
                    break
                }
                if wordCount >= targetWordChunkMin && candidateChars >= targetCueMinChars && remainingWords >= 4 {
                    break
                }
                endIdx += 1
                wordCount += 1
            }
            let endLoc = wordRanges[endIdx].location + wordRanges[endIdx].length
            let raw = NSRange(location: baseOffset + startLoc, length: endLoc - startLoc)
            if let trimmed = trimRange(raw, in: fullNS) {
                result.append(trimmed)
            }
            i = endIdx + 1
        }
        return result
    }

    private static func splitByCharWindow(_ text: String, baseOffset: Int, in fullNS: NSString) -> [NSRange] {
        let windowChars = 36
        var result: [NSRange] = []
        var startUTF16 = 0
        var countInWindow = 0
        var cursorUTF16 = 0
        for ch in text {
            cursorUTF16 += String(ch).utf16.count
            countInWindow += 1
            if countInWindow >= windowChars {
                let raw = NSRange(location: baseOffset + startUTF16, length: cursorUTF16 - startUTF16)
                if let trimmed = trimRange(raw, in: fullNS) {
                    result.append(trimmed)
                }
                startUTF16 = cursorUTF16
                countInWindow = 0
            }
        }
        let len = (text as NSString).length
        if startUTF16 < len {
            let raw = NSRange(location: baseOffset + startUTF16, length: len - startUTF16)
            if let trimmed = trimRange(raw, in: fullNS) {
                result.append(trimmed)
            }
        }
        return result
    }

    private static func trimRange(_ range: NSRange, in nsText: NSString) -> NSRange? {
        guard range.location >= 0, range.length > 0, range.location + range.length <= nsText.length else {
            return nil
        }
        let ws = CharacterSet.whitespacesAndNewlines
        var start = range.location
        var end = range.location + range.length
        while start < end {
            let unit = nsText.character(at: start)
            if let scalar = UnicodeScalar(unit), ws.contains(scalar) {
                start += 1
            } else {
                break
            }
        }
        while end > start {
            let unit = nsText.character(at: end - 1)
            if let scalar = UnicodeScalar(unit), ws.contains(scalar) {
                end -= 1
            } else {
                break
            }
        }
        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    private static func assignProportionalTimes(
        ranges: [NSRange],
        in nsText: NSString,
        start: TimeInterval,
        end: TimeInterval,
        isApproximate: Bool
    ) -> [TranscriptCue] {
        guard !ranges.isEmpty, end > start else { return [] }
        let weights = ranges.map { range -> Double in
            let sub = nsText.substring(with: range)
            let nonWS = sub.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }
            return Double(max(1, nonWS))
        }
        let totalWeight = weights.reduce(0, +)
        guard totalWeight > 0 else { return [] }

        let totalSpan = end - start
        var cues: [TranscriptCue] = []
        cues.reserveCapacity(ranges.count)
        var accWeight = 0.0
        var cursor = start
        for (idx, range) in ranges.enumerated() {
            accWeight += weights[idx]
            let nextEnd: TimeInterval
            if idx == ranges.count - 1 {
                nextEnd = end
            } else {
                nextEnd = min(end, start + totalSpan * (accWeight / totalWeight))
            }
            let cueEnd = max(cursor, nextEnd)
            if cueEnd > cursor {
                cues.append(TranscriptCue(
                    start: cursor,
                    end: min(end, cueEnd),
                    utf16Range: range,
                    isApproximate: isApproximate
                ))
            }
            cursor = min(end, cueEnd)
        }
        return cues
    }

    private static func sanitizeCues(_ cues: [TranscriptCue], maxLength: Int) -> [TranscriptCue] {
        let valid = cues.filter {
            $0.utf16Range.location >= 0
                && $0.utf16Range.length > 0
                && ($0.utf16Range.location + $0.utf16Range.length) <= maxLength
                && $0.start.isFinite
                && $0.end.isFinite
                && $0.end > $0.start
        }
        let sorted = valid.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.utf16Range.location < rhs.utf16Range.location
        }
        var nonOverlapping: [TranscriptCue] = []
        nonOverlapping.reserveCapacity(sorted.count)
        for cue in sorted {
            var current = cue
            if let prev = nonOverlapping.last, current.start < prev.end {
                if current.start > prev.start {
                    nonOverlapping[nonOverlapping.count - 1] = TranscriptCue(
                        start: prev.start,
                        end: current.start,
                        utf16Range: prev.utf16Range,
                        isApproximate: prev.isApproximate
                    )
                } else {
                    guard prev.end < current.end else { continue }
                    current = TranscriptCue(
                        start: prev.end,
                        end: current.end,
                        utf16Range: current.utf16Range,
                        isApproximate: current.isApproximate
                    )
                }
            }
            nonOverlapping.append(current)
        }
        return nonOverlapping
    }
}
