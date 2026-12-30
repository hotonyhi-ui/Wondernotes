import AppKit
import Foundation

enum LectureSearchSource: String, Equatable {
    case title
    case notes
    case summary
    case transcript

    var displayName: String {
        switch self {
        case .title: return "Title"
        case .notes: return "Notes"
        case .summary: return "Summary"
        case .transcript: return "Transcript"
        }
    }
}

struct LectureSearchHit: Equatable {
    let lecture: LectureRecord
    let source: LectureSearchSource?
    let snippet: String
    let matchCount: Int
}

enum LectureSearchMatch {
    static let highlightBackground = NSColor.systemYellow.withAlphaComponent(0.38)
    static let highlightForeground = NSColor.controlAccentColor

    static func hit(
        for lecture: LectureRecord,
        query: String,
        notes: String,
        summary: String,
        transcript: String
    ) -> LectureSearchHit {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return LectureSearchHit(lecture: lecture, source: nil, snippet: "", matchCount: 0)
        }

        let candidates: [(LectureSearchSource, String)] = [
            (.notes, notes),
            (.summary, summary),
            (.transcript, transcript),
        ]
        for (source, text) in candidates {
            let count = ranges(of: trimmed, in: text).count
            if count > 0 {
                let excerpt = snippet(aroundFirstMatchOf: trimmed, in: text)
                return LectureSearchHit(
                    lecture: lecture,
                    source: source,
                    snippet: "\(source.displayName)  ·  \(excerpt)",
                    matchCount: count
                )
            }
        }

        let titleCount = ranges(of: trimmed, in: lecture.displayTitle).count
            + ranges(of: trimmed, in: lecture.title).count
        if titleCount > 0 {
            return LectureSearchHit(lecture: lecture, source: .title, snippet: "", matchCount: 1)
        }

        return LectureSearchHit(lecture: lecture, source: nil, snippet: "", matchCount: 0)
    }

    static func snippet(aroundFirstMatchOf query: String, in text: String, radius: Int = 72) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let collapsedQuery = query
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = collapsed as NSString
        guard let match = ranges(of: collapsedQuery, in: collapsed).first else {
            let maxLength = max(0, radius * 2)
            guard ns.length > maxLength else {
                return collapsed
            }
            let end = alignedEndIndex(maxLength, in: ns)
            let truncated = ns.substring(with: NSRange(location: 0, length: end))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return truncated + "…"
        }
        let start = alignedStartIndex(max(0, match.location - radius), in: ns)
        let end = alignedEndIndex(min(ns.length, match.location + match.length + radius), in: ns)
        var excerpt = ns.substring(with: NSRange(location: start, length: max(0, end - start)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if start > 0 {
            excerpt = "…" + excerpt
        }
        if end < ns.length {
            excerpt += "…"
        }
        return excerpt
    }

    private static func alignedStartIndex(_ index: Int, in string: NSString) -> Int {
        guard index > 0, index < string.length else { return max(0, min(index, string.length)) }
        return string.rangeOfComposedCharacterSequence(at: index).location
    }

    private static func alignedEndIndex(_ index: Int, in string: NSString) -> Int {
        guard index > 0, index < string.length else { return max(0, min(index, string.length)) }
        let sequence = string.rangeOfComposedCharacterSequence(at: index)
        return index == sequence.location ? index : NSMaxRange(sequence)
    }

    static func ranges(of query: String, in text: String) -> [NSRange] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !text.isEmpty else { return [] }
        let ns = text as NSString
        var found: [NSRange] = []
        var search = NSRange(location: 0, length: ns.length)
        while search.length > 0 {
            let match = ns.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive], range: search)
            if match.location == NSNotFound { break }
            if match.length > 0 {
                found.append(match)
            }
            let next = match.location + max(match.length, 1)
            if next >= ns.length { break }
            search = NSRange(location: next, length: ns.length - next)
        }
        return found
    }

    @discardableResult
    static func highlight(query: String, in textView: NSTextView) -> Int {
        clearHighlights(in: textView)
        let matches = ranges(of: query, in: textView.string)
        guard let layoutManager = textView.layoutManager else { return 0 }
        for range in matches {
            layoutManager.addTemporaryAttributes(
                [
                    .backgroundColor: highlightBackground,
                    .foregroundColor: highlightForeground,
                ],
                forCharacterRange: range
            )
        }
        if let first = matches.first {
            textView.scrollRangeToVisible(first)
        }
        return matches.count
    }

    static func clearHighlights(in textView: NSTextView) {
        guard let layoutManager = textView.layoutManager else { return }
        let full = NSRange(location: 0, length: (textView.string as NSString).length)
        guard full.length > 0 else { return }
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: full)
    }

    static func attributedSnippet(_ snippet: String, query: String, baseColor: NSColor, font: NSFont) -> NSAttributedString {
        let attributed = NSMutableAttributedString(
            string: snippet,
            attributes: [
                .font: font,
                .foregroundColor: baseColor,
            ]
        )
        let separator = "  ·  "
        let nsSnippet = snippet as NSString
        let sepRange = nsSnippet.range(of: separator)
        let excerptStart = sepRange.location != NSNotFound ? NSMaxRange(sepRange) : 0
        let excerpt = nsSnippet.substring(from: excerptStart)
        let normalizedQuery = query
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        for range in ranges(of: normalizedQuery, in: excerpt) {
            let shifted = NSRange(location: excerptStart + range.location, length: range.length)
            attributed.addAttributes(
                [
                    .font: NSFont.systemFont(ofSize: font.pointSize, weight: .semibold),
                    .foregroundColor: highlightForeground,
                ],
                range: shifted
            )
        }
        return attributed
    }

    static func badgeText(source: LectureSearchSource, matchCount: Int) -> String {
        let noun = matchCount == 1 ? "match" : "matches"
        return "\(source.displayName) · \(matchCount) \(noun)"
    }
}
