import AVFoundation
import Foundation
import Speech

struct ReferenceTimedWord: Equatable, Sendable {
    let start: Double
    let end: Double
    let text: String
}

struct CachedWordEntry: Codable, Equatable, Sendable {
    let start: Double
    let end: Double
    let loc: Int
    let len: Int
}

struct CachedWordAlignment: Codable, Equatable, Sendable {
    let version: Int
    let transcriptHash: String
    let audioFileSize: UInt64
    let source: String
    let words: [CachedWordEntry]
}

enum TranscriptWordAligner {
    static let cacheVersion = 1

    static func wordsSidecarURL(forTranscriptURL transcriptURL: URL) -> URL {
        URL(fileURLWithPath: transcriptURL.path + ".words.json")
    }

    static func liveWordsSidecarURL(forAudioURL audioURL: URL) -> URL {
        audioURL.deletingPathExtension().appendingPathExtension("live.words.json")
    }

    /// Deterministic FNV-1a 64-bit hex hash so cache invalidation survives process restarts.
    static func transcriptHash(_ text: String) -> String {
        var hash: UInt64 = 14695981039346656037
        let prime: UInt64 = 1099511628211
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(format: "%016llx", hash)
    }

    static func audioFileSize(at url: URL) -> UInt64 {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let num = attrs[.size] as? NSNumber else {
            return 0
        }
        return num.uint64Value
    }

    static func loadCachedAlignment(
        from sidecarURL: URL,
        transcript: String,
        audioURL: URL
    ) -> [TranscriptWordToken]? {
        loadCachedAlignmentWithSource(from: sidecarURL, transcript: transcript, audioURL: audioURL)?.tokens
    }

    /// Speech-forced caches can be shown immediately. VAD caches stay on disk but
    /// must not skip a later SpeechTranscriber retry.
    static func loadImmediateCachedAlignment(
        from sidecarURL: URL,
        transcript: String,
        audioURL: URL
    ) -> [TranscriptWordToken]? {
        guard let cached = loadCachedAlignmentWithSource(from: sidecarURL, transcript: transcript, audioURL: audioURL) else {
            return nil
        }
        if cached.source == "audio-vad" {
            return nil
        }
        return cached.tokens
    }

    private static func loadCachedAlignmentWithSource(
        from sidecarURL: URL,
        transcript: String,
        audioURL: URL
    ) -> (tokens: [TranscriptWordToken], source: String)? {
        guard let values = try? sidecarURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true,
              let data = try? Data(contentsOf: sidecarURL),
              let cached = try? JSONDecoder().decode(CachedWordAlignment.self, from: data),
              cached.version == cacheVersion,
              cached.transcriptHash == transcriptHash(transcript),
              cached.audioFileSize == audioFileSize(at: audioURL),
              !cached.words.isEmpty else {
            return nil
        }

        let maxUTF16 = (transcript as NSString).length
        var tokens: [TranscriptWordToken] = []
        tokens.reserveCapacity(cached.words.count)
        for entry in cached.words {
            guard entry.loc >= 0,
                  entry.len > 0,
                  entry.loc + entry.len <= maxUTF16,
                  entry.start.isFinite,
                  entry.end.isFinite,
                  entry.start >= 0,
                  entry.end > entry.start else {
                return nil
            }
            tokens.append(TranscriptWordToken(
                start: entry.start,
                end: entry.end,
                utf16Range: NSRange(location: entry.loc, length: entry.len),
                cueIndex: 0
            ))
        }
        return (tokens, cached.source)
    }

    static func saveCachedAlignment(
        _ tokens: [TranscriptWordToken],
        source: String,
        transcript: String,
        audioURL: URL,
        to sidecarURL: URL
    ) {
        guard !tokens.isEmpty else { return }
        let entries = tokens.map {
            CachedWordEntry(start: $0.start, end: $0.end, loc: $0.utf16Range.location, len: $0.utf16Range.length)
        }
        let payload = CachedWordAlignment(
            version: cacheVersion,
            transcriptHash: transcriptHash(transcript),
            audioFileSize: audioFileSize(at: audioURL),
            source: source,
            words: entries
        )
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(payload) else { return }
        do {
            try data.write(to: sidecarURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: sidecarURL.path)
        } catch {
            // Best-effort cache write
        }
    }

    // MARK: - Forced Alignment via On-Device SpeechTranscriber

    static func alignAsync(
        transcript: String,
        audioURL: URL,
        duration: TimeInterval,
        localeHint: String? = nil,
        cacheURL: URL? = nil
    ) async -> [TranscriptWordToken] {
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              FileManager.default.fileExists(atPath: audioURL.path) else {
            return []
        }

        let selectedLocale = await selectInstalledLocale(transcript: transcript, localeHint: localeHint)
        if let cacheURL,
           let cached = loadCachedAlignmentWithSource(from: cacheURL, transcript: transcript, audioURL: audioURL) {
            if cached.source != "audio-vad" || selectedLocale == nil {
                return cached.tokens
            }
        }

        var effectiveDuration = duration.isFinite && duration > 0 ? duration : 0
        if effectiveDuration <= 0 {
            let asset = AVURLAsset(url: audioURL)
            if let loaded = try? await asset.load(.duration).seconds, loaded.isFinite && loaded > 0 {
                effectiveDuration = loaded
            }
        }

        // Try on-device SpeechTranscriber forced alignment using already-installed locales only.
        if let locale = selectedLocale,
           let refWords = await extractReferenceTimedWords(audioURL: audioURL, locale: locale),
           !refWords.isEmpty {
            let aligned = alignTranscript(transcript, to: refWords, duration: effectiveDuration)
            if !aligned.isEmpty {
                if let cacheURL {
                    saveCachedAlignment(aligned, source: "apple-speech", transcript: transcript, audioURL: audioURL, to: cacheURL)
                }
                return aligned
            }
        }

        // Fallback: audio-energy VAD skips leading/trailing/mid-lecture silence accurately.
        let vadTokens = alignWithAudioEnergyVAD(transcript: transcript, audioURL: audioURL, duration: effectiveDuration)
        if !vadTokens.isEmpty {
            if let cacheURL {
                saveCachedAlignment(vadTokens, source: "audio-vad", transcript: transcript, audioURL: audioURL, to: cacheURL)
            }
        }
        return vadTokens
    }

    private enum DetectedScript {
        case nonCJK
        case cantonese
        case chinese
        case japanese
        case korean
    }

    private static func parsedLanguageParts(_ identifier: String) -> (lang: String, script: String?, region: String?) {
        let language = Locale.Language(identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines))
        let lang = language.languageCode?.identifier.lowercased() ?? canonicalLocaleKey(identifier)
        let script = language.script?.identifier.lowercased()
        let region = language.region?.identifier.lowercased()
        return (lang, script, region)
    }

    static func selectInstalledLocale(transcript: String, localeHint: String?) async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        let installed = await SpeechTranscriber.installedLocales
        guard !installed.isEmpty else { return nil }

        let installedInfo = installed.map { locale in
            (locale: locale, key: canonicalLocaleKey(locale.identifier), parts: parsedLanguageParts(locale.identifier))
        }

        func matchInstalled(_ identifier: String, allowScriptMismatch: Bool = false) -> Locale? {
            let key = canonicalLocaleKey(identifier)
            let target = parsedLanguageParts(identifier)

            if let exact = installedInfo.first(where: { $0.key == key }) {
                return exact.locale
            }
            if let exactParts = installedInfo.first(where: {
                $0.parts.lang == target.lang
                    && $0.parts.script == target.script
                    && $0.parts.region == target.region
            }) {
                return exactParts.locale
            }
            if let targetRegion = target.region {
                // Match same language + region (respecting explicit script when present).
                if let match = installedInfo.first(where: {
                    guard $0.parts.lang == target.lang, $0.parts.region == targetRegion else { return false }
                    if let ts = target.script, let cs = $0.parts.script {
                        return ts == cs
                    }
                    return true
                }) {
                    return match.locale
                }
            }
            if let targetScript = target.script {
                if let match = installedInfo.first(where: {
                    $0.parts.lang == target.lang && $0.parts.script == targetScript
                }) {
                    return match.locale
                }
                if !allowScriptMismatch {
                    return nil
                }
            }
            return installedInfo.first(where: {
                guard $0.parts.lang == target.lang else { return false }
                if !allowScriptMismatch, let ts = target.script, let cs = $0.parts.script {
                    return ts == cs
                }
                return true
            })?.locale
        }

        let (cjkRatio, script) = detectScript(in: transcript)
        if cjkRatio >= 0.25 {
            let allowedHintLangs: Set<String>
            let candidates: [String]
            switch script {
            case .korean:
                allowedHintLangs = ["ko"]
                candidates = ["ko-KR", "ko"]
            case .japanese:
                allowedHintLangs = ["ja"]
                candidates = ["ja-JP", "ja"]
            case .cantonese:
                allowedHintLangs = ["zh", "yue"]
                candidates = ["zh-Hant-HK", "yue-Hant-HK", "zh-HK", "yue-HK", "yue-CN", "zh-Hant-TW", "zh-TW", "zh-Hant", "zh-Hans-CN", "zh-CN"]
            case .chinese:
                allowedHintLangs = ["zh", "yue"]
                candidates = ["zh-Hans-CN", "zh-CN", "zh-Hant-TW", "zh-TW", "zh-Hant-HK", "zh-HK", "yue-CN", "zh-Hans", "zh-Hant"]
            case .nonCJK:
                allowedHintLangs = []
                candidates = []
            }

            if let hint = localeHint, !hint.isEmpty {
                let hintParts = parsedLanguageParts(hint)
                if allowedHintLangs.contains(hintParts.lang),
                   let matched = matchInstalled(hint) {
                    return matched
                }
            }
            for id in candidates {
                if let matched = matchInstalled(id) { return matched }
            }
            // Do not fall back to an unrelated locale (e.g. en_US) for CJK text.
            return nil
        }

        if let hint = localeHint, !hint.isEmpty, let matched = matchInstalled(hint, allowScriptMismatch: true) {
            return matched
        }
        if let enUS = matchInstalled("en-US", allowScriptMismatch: true) {
            return enUS
        }
        return installed.first
    }

    private static func canonicalLocaleKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
    }

    private static func isCJKUnifiedOrExtScalar(_ v: UInt32) -> Bool {
        (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0xF900...0xFAFF).contains(v)
            || (0x20000...0x2A6DF).contains(v)
            || (0x2A700...0x2EBEF).contains(v)
            || (0x2F800...0x2FA1F).contains(v)
            || (0x30000...0x323AF).contains(v)
    }

    private static func detectScript(in text: String) -> (cjkRatio: Double, script: DetectedScript) {
        var hanCount = 0
        var kanaCount = 0
        var hangulCount = 0
        var alphaCount = 0
        for ch in text {
            var hasHan = false
            var hasKana = false
            var hasHangul = false
            for s in ch.unicodeScalars {
                let v = s.value
                if (0xAC00...0xD7AF).contains(v) {
                    hasHangul = true
                } else if (0x3040...0x30FF).contains(v) {
                    hasKana = true
                } else if isCJKUnifiedOrExtScalar(v) {
                    hasHan = true
                }
            }
            if hasHangul {
                hangulCount += 1
            } else if hasKana {
                kanaCount += 1
            } else if hasHan {
                hanCount += 1
            } else if ch.isLetter {
                alphaCount += 1
            }
        }
        let cjkCount = hanCount + kanaCount + hangulCount
        let total = cjkCount + alphaCount
        let ratio = total > 0 ? Double(cjkCount) / Double(total) : 0
        guard ratio >= 0.25, cjkCount > 0 else {
            return (ratio, .nonCJK)
        }
        if hangulCount > 0 && Double(hangulCount) / Double(cjkCount) >= 0.2 {
            return (ratio, .korean)
        }
        if kanaCount > 0 && Double(kanaCount) / Double(cjkCount) >= 0.1 {
            return (ratio, .japanese)
        }
        let cantoneseMarkers = Set<Character>(["係", "嘅", "佢", "咗", "唔", "啲", "嚟", "喺", "睇", "咩", "咁", "冇", "嗰", "邊"])
        let markerHits = text.reduce(0) { $0 + (cantoneseMarkers.contains($1) ? 1 : 0) }
        return (ratio, markerHits >= 2 ? .cantonese : .chinese)
    }

    private static func extractReferenceTimedWords(audioURL: URL, locale: Locale) async -> [ReferenceTimedWord]? {
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            return nil
        }
        do {
            let transcriber = SpeechTranscriber(locale: supported, preset: .timeIndexedTranscriptionWithAlternatives)
            let audioFile = try AVAudioFile(forReading: audioURL)
            let analyzer = try await SpeechAnalyzer(
                inputAudioFile: audioFile,
                modules: [transcriber],
                finishAfterFile: true
            )

            let words: [ReferenceTimedWord] = try await withThrowingTaskGroup(of: [ReferenceTimedWord]?.self) { group in
                group.addTask {
                    var collected: [ReferenceTimedWord] = []
                    for try await result in transcriber.results {
                        try Task.checkCancellation()
                        guard result.isFinal else { continue }
                        for run in result.text.runs {
                            let s = String(result.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !s.isEmpty, let tr = run.audioTimeRange else { continue }
                            let start = tr.start.seconds
                            let end = tr.end.seconds
                            guard start.isFinite, end.isFinite, start >= 0, end > start else { continue }
                            collected.append(ReferenceTimedWord(start: start, end: end, text: s))
                        }
                    }
                    return collected
                }
                group.addTask {
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                    return nil
                }

                var collectedWords: [ReferenceTimedWord] = []
                do {
                    for try await output in group {
                        if let output {
                            collectedWords = output
                        }
                    }
                } catch {
                    group.cancelAll()
                    await analyzer.cancelAndFinishNow()
                    throw error
                }
                return collectedWords
            }
            return words.isEmpty ? nil : words
        } catch {
            return nil
        }
    }

    // MARK: - Banded Monotonic DP Sequence Alignment

    private struct AtomicRefUnit {
        let start: Double
        let end: Double
        let norm: String
        let isCJK: Bool
    }

    private struct NormalizedDisplayToken {
        let utf16Range: NSRange
        let norm: String
        let isCJK: Bool
        let weight: Double
    }

    static func alignTranscript(
        _ transcript: String,
        to referenceWords: [ReferenceTimedWord],
        duration: TimeInterval
    ) -> [TranscriptWordToken] {
        let displayRanges = TranscriptPlaybackSync.tokenizeDisplayWordRanges(in: transcript)
        guard !displayRanges.isEmpty, !referenceWords.isEmpty else { return [] }

        let nsText = transcript as NSString
        let displayTokens: [NormalizedDisplayToken] = displayRanges.map { range in
            let raw = nsText.substring(with: range)
            let norm = normalizeForMatching(raw)
            let isCJK = norm.contains(where: isCJKScalar)
            var weight = Double(max(1, raw.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }))
            if let last = raw.last {
                if ".!?。！？".contains(last) { weight += 1.6 }
                else if ",;:，、".contains(last) { weight += 0.7 }
            }
            return NormalizedDisplayToken(utf16Range: range, norm: norm, isCJK: isCJK, weight: weight)
        }

        // Expand any multi-word / multi-char reference words into atomic comparable units.
        let validRefs = referenceWords.filter {
            $0.start.isFinite && $0.end.isFinite && $0.start >= 0 && $0.end > $0.start
        }
        guard !validRefs.isEmpty else { return [] }
        var refUnits: [AtomicRefUnit] = []
        refUnits.reserveCapacity(validRefs.count)
        for ref in validRefs.sorted(by: { $0.start < $1.start }) {
            let subRanges = TranscriptPlaybackSync.tokenizeDisplayWordRanges(in: ref.text)
            if subRanges.isEmpty { continue }
            let refNS = ref.text as NSString
            let span = ref.end - ref.start
            if subRanges.count == 1 {
                let norm = normalizeForMatching(refNS.substring(with: subRanges[0]))
                if !norm.isEmpty {
                    refUnits.append(AtomicRefUnit(start: ref.start, end: ref.end, norm: norm, isCJK: norm.contains(where: isCJKScalar)))
                }
            } else {
                let parts = subRanges.map { normalizeForMatching(refNS.substring(with: $0)) }.filter { !$0.isEmpty }
                guard !parts.isEmpty else { continue }
                let step = span / Double(parts.count)
                for (i, part) in parts.enumerated() {
                    let s = ref.start + Double(i) * step
                    let e = (i == parts.count - 1) ? ref.end : (s + step)
                    refUnits.append(AtomicRefUnit(start: s, end: max(s + 0.001, e), norm: part, isCJK: part.contains(where: isCJKScalar)))
                }
            }
        }
        guard !refUnits.isEmpty else { return [] }

        let anchors = bandedDPAlign(displayTokens, refUnits)
        let minRequiredAnchors = max(2, Int((Double(displayTokens.count) * 0.08).rounded(.up)))
        guard anchors.count >= minRequiredAnchors else { return [] }

        let maxEndTime = max(duration.isFinite ? duration : 0, refUnits.last?.end ?? 0)
        var starts = [Double](repeating: 0, count: displayTokens.count)
        var ends = [Double](repeating: 0, count: displayTokens.count)

        // Assign exact timestamps to anchored tokens.
        for (ti, ri) in anchors {
            starts[ti] = refUnits[ri].start
            ends[ti] = max(refUnits[ri].start + 0.02, refUnits[ri].end)
        }

        // Fill leading unanchored tokens tightly before first anchor so leading silence is preserved!
        let (firstTI, firstRI) = anchors[0]
        if firstTI > 0 {
            let anchorStart = refUnits[firstRI].start
            let estSpan = min(anchorStart, Double(firstTI) * 0.35)
            let leadStart = max(0, anchorStart - estSpan)
            fillSpan(startIdx: 0, endIdxExclusive: firstTI, from: leadStart, to: anchorStart, tokens: displayTokens, starts: &starts, ends: &ends)
        }

        // Fill gaps between consecutive anchors weighted by character count + punctuation pause.
        for k in 0..<(anchors.count - 1) {
            let (tiA, _) = anchors[k]
            let (tiB, _) = anchors[k + 1]
            if tiB > tiA + 1 {
                let gapStart = ends[tiA]
                let gapEnd = max(gapStart, starts[tiB])
                fillSpan(startIdx: tiA + 1, endIdxExclusive: tiB, from: gapStart, to: gapEnd, tokens: displayTokens, starts: &starts, ends: &ends)
            }
        }

        // Fill trailing unanchored tokens tightly after last anchor.
        let (lastTI, lastRI) = anchors[anchors.count - 1]
        if lastTI + 1 < displayTokens.count {
            let trailStart = refUnits[lastRI].end
            let remaining = displayTokens.count - (lastTI + 1)
            let trailEnd = min(maxEndTime, trailStart + Double(remaining) * 0.38)
            fillSpan(startIdx: lastTI + 1, endIdxExclusive: displayTokens.count, from: trailStart, to: max(trailStart, trailEnd), tokens: displayTokens, starts: &starts, ends: &ends)
        }

        // Enforce strict monotonicity & positive duration.
        var output: [TranscriptWordToken] = []
        output.reserveCapacity(displayTokens.count)
        var prevStart = 0.0
        for i in 0..<displayTokens.count {
            let s = max(prevStart, starts[i])
            let e = max(s + 0.02, ends[i])
            output.append(TranscriptWordToken(
                start: s,
                end: e,
                utf16Range: displayTokens[i].utf16Range,
                cueIndex: 0
            ))
            prevStart = s
        }
        return output
    }

    private static func fillSpan(
        startIdx: Int,
        endIdxExclusive: Int,
        from: Double,
        to: Double,
        tokens: [NormalizedDisplayToken],
        starts: inout [Double],
        ends: inout [Double]
    ) {
        guard endIdxExclusive > startIdx else { return }
        let safeFrom = max(0, from)
        let safeTo = max(safeFrom, to)
        let span = safeTo - safeFrom
        let weights = (startIdx..<endIdxExclusive).map { tokens[$0].weight }
        let totalWeight = max(1.0, weights.reduce(0, +))
        var cursor = safeFrom
        for offset in 0..<(endIdxExclusive - startIdx) {
            let idx = startIdx + offset
            let isLast = offset == (endIdxExclusive - startIdx - 1)
            let dur = span * (weights[offset] / totalWeight)
            let nextEnd = isLast ? safeTo : min(safeTo, cursor + dur)
            starts[idx] = cursor
            ends[idx] = max(cursor, nextEnd)
            cursor = nextEnd
        }
    }

    private static func bandedDPAlign(
        _ tTokens: [NormalizedDisplayToken],
        _ rUnits: [AtomicRefUnit]
    ) -> [(Int, Int)] {
        let m = tTokens.count
        let n = rUnits.count
        guard m > 0, n > 0 else { return [] }
        let minBridgeBand = (n / max(1, m)) + 2
        let fullCoverBand = (m <= 128) ? max(m, n) : 0
        let band = min(max(m, n), max(fullCoverBand, minBridgeBand, min(500, max(120, abs(m - n) / 4 + 80))))

        // Use two rolling rows for DP scores and a compact UInt8 table for traceback.
        let negInf = Int.min / 4
        let stride = 2 * band + 1
        var prevRow = [Int](repeating: negInf, count: stride)
        var currRow = [Int](repeating: negInf, count: stride)
        var back = [UInt8](repeating: 0, count: (m + 1) * stride) // 1=diag-match, 2=diag-skip, 3=up, 4=left

        // Map (i, j) around scaled diagonal center = i * n / max(1, m).
        @inline(__always)
        func center(_ i: Int) -> Int {
            m > 0 ? (i * n) / m : 0
        }
        @inline(__always)
        func offset(_ i: Int, _ j: Int) -> Int? {
            let off = j - center(i) + band
            guard off >= 0 && off < stride else { return nil }
            return off
        }
        @inline(__always)
        func backIdx(_ i: Int, _ j: Int) -> Int? {
            guard let off = offset(i, j) else { return nil }
            return i * stride + off
        }

        // Initialize row 0 (center(0) == 0).
        prevRow[band] = 0
        let initMaxJ = min(n, band)
        if initMaxJ >= 1 {
            for j in 1...initMaxJ {
                prevRow[band + j] = -j
                back[band + j] = 4
            }
        }

        for i in 1...m {
            for k in 0..<stride {
                currRow[k] = negInf
            }
            let c = center(i)
            let jMin = max(0, c - band)
            let jMax = min(n, c + band)
            if jMin == 0, let curOff = offset(i, 0), let upOff = offset(i - 1, 0), prevRow[upOff] > negInf {
                currRow[curOff] = prevRow[upOff] - 1
                back[i * stride + curOff] = 3
            }
            let jStart = max(1, jMin)
            if jStart <= jMax {
                for j in jStart...jMax {
                    guard let curOff = offset(i, j) else { continue }
                    var best = negInf
                    var dir: UInt8 = 0

                    if let diagOff = offset(i - 1, j - 1), prevRow[diagOff] > negInf {
                        let s = matchScore(tTokens[i - 1], rUnits[j - 1])
                        let val = prevRow[diagOff] + s
                        if val > best {
                            best = val
                            dir = s > 0 ? 1 : 2
                        }
                    }
                    if let upOff = offset(i - 1, j), prevRow[upOff] > negInf {
                        let val = prevRow[upOff] - 1
                        if val > best {
                            best = val
                            dir = 3
                        }
                    }
                    if let leftOff = offset(i, j - 1), currRow[leftOff] > negInf {
                        let val = currRow[leftOff] - 1
                        if val > best {
                            best = val
                            dir = 4
                        }
                    }
                    currRow[curOff] = best
                    back[i * stride + curOff] = dir
                }
            }
            swap(&prevRow, &currRow)
        }

        var i = m
        var j = n
        guard backIdx(i, j) != nil else { return [] }

        var anchors: [(Int, Int)] = []
        while i > 0 && j > 0 {
            guard let cur = backIdx(i, j) else { break }
            let dir = back[cur]
            if dir == 1 {
                anchors.append((i - 1, j - 1))
                i -= 1
                j -= 1
            } else if dir == 2 {
                i -= 1
                j -= 1
            } else if dir == 3 {
                i -= 1
            } else if dir == 4 {
                j -= 1
            } else {
                break
            }
        }
        anchors.reverse()
        return anchors
    }

    private static func matchScore(_ t: NormalizedDisplayToken, _ r: AtomicRefUnit) -> Int {
        guard !t.norm.isEmpty && !r.norm.isEmpty else { return -1 }
        if t.norm == r.norm {
            return 4
        }
        if !t.isCJK && !r.isCJK {
            let maxLen = max(t.norm.count, r.norm.count)
            if maxLen >= 5 && abs(t.norm.count - r.norm.count) <= 2 {
                if levenshtein(t.norm, r.norm, maxDist: 2) <= 2 {
                    return 2
                }
            }
        }
        return -2
    }

    private static func levenshtein(_ a: String, _ b: String, maxDist: Int) -> Int {
        let ac = Array(a)
        let bc = Array(b)
        if abs(ac.count - bc.count) > maxDist { return maxDist + 1 }
        var prev = Array(0...bc.count)
        var curr = [Int](repeating: 0, count: bc.count + 1)
        for i in 1...ac.count {
            curr[0] = i
            var rowMin = curr[0]
            for j in 1...bc.count {
                let cost = ac[i - 1] == bc[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
                if curr[j] < rowMin { rowMin = curr[j] }
            }
            if rowMin > maxDist { return maxDist + 1 }
            swap(&prev, &curr)
        }
        return prev[bc.count]
    }

    static func normalizeForMatching(_ raw: String) -> String {
        let stripped = raw.lowercased().filter { ch in
            ch.isLetter || ch.isNumber
        }
        guard !stripped.isEmpty else { return "" }
        if stripped.contains(where: isCJKScalar) {
            let mutable = NSMutableString(string: stripped)
            CFStringTransform(mutable, nil, "Traditional-Simplified" as CFString, false)
            return mutable as String
        }
        return stripped
    }

    private static func isCJKScalar(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { s in
            let v = s.value
            return isCJKUnifiedOrExtScalar(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v)
        }
    }

    // MARK: - Audio-Energy VAD Fallback

    static func alignWithAudioEnergyVAD(
        transcript: String,
        audioURL: URL,
        duration: TimeInterval
    ) -> [TranscriptWordToken] {
        let ranges = TranscriptPlaybackSync.tokenizeDisplayWordRanges(in: transcript)
        guard !ranges.isEmpty else { return [] }

        guard let file = try? AVAudioFile(forReading: audioURL) else { return [] }
        let sr = file.processingFormat.sampleRate
        guard sr.isFinite && sr > 0 else { return [] }
        let safeDuration = (duration.isFinite && duration > 0) ? duration : 0
        let winSec = 0.1
        let winFrames = AVAudioFrameCount(max(1, sr * winSec))
        guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: winFrames) else { return [] }

        var rmsWindows: [(start: Double, end: Double, rms: Double)] = []
        var totalFramesRead: Int64 = 0
        do {
            while file.framePosition < file.length {
                try file.read(into: buf, frameCount: winFrames)
                if buf.frameLength == 0 { break }
                let startSec = Double(totalFramesRead) / sr
                totalFramesRead += Int64(buf.frameLength)
                let endSec = Double(totalFramesRead) / sr
                let count = Int(buf.frameLength)
                var sumSq = 0.0
                let channelCount = Int(buf.format.channelCount)
                var totalSamples = 0
                if let floatChannels = buf.floatChannelData, channelCount > 0 {
                    for c in 0..<channelCount {
                        let ch = floatChannels[c]
                        for i in 0..<count {
                            let v = Double(ch[i])
                            if v.isFinite {
                                sumSq += v * v
                                totalSamples += 1
                            }
                        }
                    }
                }
                let rms = totalSamples > 0 ? sqrt(sumSq / Double(totalSamples)) : 0.0
                rmsWindows.append((startSec, endSec, rms))
            }
        } catch {
            return []
        }
        let cursor = Double(totalFramesRead) / sr
        guard !rmsWindows.isEmpty else { return [] }

        let sortedRMS = rmsWindows.map(\.rms).sorted()
        let p20 = sortedRMS[min(sortedRMS.count - 1, sortedRMS.count / 5)]
        let threshold = max(0.006, p20 * 2.5)

        // Collect active speech intervals and merge gaps < 0.35s.
        var intervals: [(start: Double, end: Double)] = []
        for w in rmsWindows where w.rms >= threshold {
            if let last = intervals.last, (w.start - last.end) < 0.35 {
                intervals[intervals.count - 1].end = w.end
            } else {
                intervals.append((w.start, w.end))
            }
        }
        if intervals.isEmpty {
            let fallbackDur = max(safeDuration, cursor)
            guard fallbackDur.isFinite && fallbackDur > 0 else { return [] }
            intervals = [(0, fallbackDur)]
        }

        let totalActiveTime = intervals.reduce(0.0) { $0 + ($1.end - $1.start) }
        guard totalActiveTime.isFinite && totalActiveTime > 0 else { return [] }

        let nsText = transcript as NSString
        let weights = ranges.map { range -> Double in
            let s = nsText.substring(with: range)
            return Double(max(1, s.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }))
        }
        let totalWeight = max(1.0, weights.reduce(0, +))

        func mapStartOffsetWithInterval(_ activeOffset: Double) -> (time: Double, intervalEnd: Double) {
            var remaining = max(0, min(totalActiveTime, activeOffset))
            for (idx, iv) in intervals.enumerated() {
                let len = iv.end - iv.start
                let isLast = idx == intervals.count - 1
                if (isLast && remaining <= len) || (!isLast && remaining + 1e-6 < len) {
                    return (iv.start + min(len, remaining), iv.end)
                }
                remaining = max(0, remaining - len)
            }
            let lastEnd = intervals.last?.end ?? totalActiveTime
            return (lastEnd, lastEnd)
        }

        func mapEndOffset(_ activeOffset: Double) -> Double {
            var remaining = max(0, min(totalActiveTime, activeOffset))
            for iv in intervals {
                let len = iv.end - iv.start
                if remaining <= len {
                    return iv.start + remaining
                }
                remaining -= len
            }
            return intervals.last?.end ?? totalActiveTime
        }

        var tokens: [TranscriptWordToken] = []
        tokens.reserveCapacity(ranges.count)
        var accWeight = 0.0
        var prevStart = 0.0
        for (idx, range) in ranges.enumerated() {
            let startFrac = accWeight / totalWeight
            accWeight += weights[idx]
            let endFrac = accWeight / totalWeight
            let startMapped = mapStartOffsetWithInterval(startFrac * totalActiveTime)
            let rawEnd = mapEndOffset(endFrac * totalActiveTime)
            let clampedEnd = min(startMapped.intervalEnd, max(startMapped.time + 0.02, rawEnd))
            let rawStart = clampedEnd > startMapped.time ? startMapped.time : max(0, clampedEnd - 0.001)
            let s = max(prevStart, rawStart)
            let e = max(s + 0.001, clampedEnd)
            tokens.append(TranscriptWordToken(start: s, end: e, utf16Range: range, cueIndex: 0))
            prevStart = s
        }
        return tokens
    }
}
