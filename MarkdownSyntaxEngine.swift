import AppKit
import Foundation

// MARK: - Obsidian Markdown Syntax Engine (Pure Swift, UTF-16 NSRange, Lossless Raw Markdown)

enum ObsidianMarkdownEngine {
    // MARK: - Public Types

    struct EditResult: Equatable {
        let replaceRange: NSRange
        let replacement: String
        let newSelection: NSRange
    }

    enum CalloutFoldState: Equatable {
        case none
        case expanded
        case collapsed
    }

    enum TableAlignment: Equatable {
        case left
        case center
        case right
    }

    enum HighlightColor: String, Equatable, CaseIterable {
        case defaultYellow
        case red
        case orange
        case yellow
        case green
        case blue
        case purple
    }

    enum BlockKind: Equatable {
        case frontmatterFence(markerRange: NSRange)
        case frontmatterBody
        case heading(level: Int, markerRange: NSRange, contentRange: NSRange)
        case calloutHeader(
            type: String,
            foldState: CalloutFoldState,
            markerRange: NSRange,
            badgeRange: NSRange,
            foldMarkerRange: NSRange?,
            titleRange: NSRange,
            depth: Int
        )
        case calloutBody(type: String, markerRange: NSRange, contentRange: NSRange, depth: Int)
        case codeFence(markerRange: NSRange, languageRange: NSRange?)
        case codeBlockBody
        case mathFence(markerRange: NSRange)
        case mathBlockBody
        case commentBlockFence(markerRange: NSRange)
        case commentBlockBody
        case tableHeader(cellRanges: [NSRange])
        case tableSeparator(alignments: [TableAlignment])
        case tableRow(cellRanges: [NSRange], rowIndex: Int)
        case blockquote(markerRange: NSRange, contentRange: NSRange, depth: Int)
        case checklist(
            indentWidth: Int,
            markerRange: NSRange,
            checkboxRange: NSRange,
            statusChar: Character,
            isChecked: Bool,
            contentRange: NSRange
        )
        case unorderedList(indentWidth: Int, markerRange: NSRange, contentRange: NSRange)
        case orderedList(indentWidth: Int, number: Int, delimiter: Character, markerRange: NSRange, contentRange: NSRange)
        case footnoteDefinition(labelRange: NSRange, contentRange: NSRange)
        case horizontalRule(markerRange: NSRange)
        case paragraph
    }

    struct ParsedLine: Equatable {
        let lineRange: NSRange      // Excludes trailing newline
        let fullLineRange: NSRange  // Includes trailing newline if present
        let blockKind: BlockKind
    }

    struct FencedCodeBlock: Equatable {
        let lineRange: NSRange      // Start of opening fence line to end of closing line (or EOF)
        let language: String?
    }

    struct CalloutBlock: Equatable {
        let type: String
        let foldState: CalloutFoldState
        let headerLineRange: NSRange
        let blockRange: NSRange
        let depth: Int
    }

    struct TableBlock: Equatable {
        let lineRange: NSRange
        let columnCount: Int
        let alignments: [TableAlignment]
        let rowLineRanges: [NSRange]
    }

    struct MathBlock: Equatable {
        let lineRange: NSRange
    }

    struct CommentBlock: Equatable {
        let lineRange: NSRange
    }

    enum InlineToken: Equatable {
        case escapedChar(fullRange: NSRange, slashRange: NSRange, charRange: NSRange)
        case inlineCode(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case inlineMath(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case inlineComment(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case highlight(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange, color: HighlightColor)
        case wikilink(fullRange: NSRange, openMarker: NSRange, displayRange: NSRange, closeMarker: NSRange, target: String, isEmbed: Bool)
        case link(fullRange: NSRange, openMarker: NSRange, labelRange: NSRange, closeMarker: NSRange, urlString: String)
        case footnoteRef(fullRange: NSRange, openMarker: NSRange, labelRange: NSRange, closeMarker: NSRange)
        case timestamp(fullRange: NSRange, seconds: TimeInterval)
        case tag(fullRange: NSRange, name: String)
        case boldItalic(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case bold(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case italic(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)
        case strikethrough(fullRange: NSRange, openMarker: NSRange, contentRange: NSRange, closeMarker: NSRange)

        var fullRange: NSRange {
            switch self {
            case let .escapedChar(fullRange, _, _),
                 let .inlineCode(fullRange, _, _, _),
                 let .inlineMath(fullRange, _, _, _),
                 let .inlineComment(fullRange, _, _, _),
                 let .highlight(fullRange, _, _, _, _),
                 let .wikilink(fullRange, _, _, _, _, _),
                 let .link(fullRange, _, _, _, _),
                 let .footnoteRef(fullRange, _, _, _),
                 let .timestamp(fullRange, _),
                 let .tag(fullRange, _),
                 let .boldItalic(fullRange, _, _, _),
                 let .bold(fullRange, _, _, _),
                 let .italic(fullRange, _, _, _),
                 let .strikethrough(fullRange, _, _, _):
                return fullRange
            }
        }
    }

    struct ParsedDocument: Equatable {
        let lines: [ParsedLine]
        let frontmatterBlock: NSRange?
        let fencedCodeBlocks: [FencedCodeBlock]
        let calloutBlocks: [CalloutBlock]
        let tableBlocks: [TableBlock]
        let mathBlocks: [MathBlock]
        let commentBlocks: [CommentBlock]
        let inlineTokens: [InlineToken]
    }

    struct TriggerQuery: Equatable {
        let triggerRange: NSRange
        let query: String
    }

    enum BlockSnippet: String, Equatable {
        case h1, h2, h3, todo, bullet, number, callout, tip, warning, code, math, table, quote, hr, comment, footnote
    }

    // MARK: - Constants

    private static let calloutAliases: [String: String] = [
        "note": "note",
        "abstract": "abstract", "summary": "abstract", "tldr": "abstract",
        "info": "info",
        "todo": "todo",
        "tip": "tip", "hint": "tip", "important": "tip",
        "success": "success", "check": "success", "done": "success",
        "question": "question", "help": "question", "faq": "question",
        "warning": "warning", "caution": "warning", "attention": "warning",
        "failure": "failure", "fail": "failure", "missing": "failure",
        "danger": "danger", "error": "danger",
        "bug": "bug",
        "example": "example",
        "quote": "quote", "cite": "quote",
    ]

    private static let highlightEmojiPrefixes: [(emoji: String, color: HighlightColor)] = [
        ("🔴", .red),
        ("🟠", .orange),
        ("🟡", .yellow),
        ("🟢", .green),
        ("🔵", .blue),
        ("🟣", .purple),
    ]

    private static let escapableChars: Set<unichar> = [
        0x2A, // '*'
        0x5F, // '_'
        0x23, // '#'
        0x60, // '`'
        0x7E, // '~'
        0x7C, // '|'
        0x3D, // '='
        0x24, // '$'
        0x5B, // '['
        0x5C, // '\\'
    ]

    private static let validChecklistStatusUnits: Set<unichar> = [
        0x20, // ' '
        0x78, // 'x'
        0x58, // 'X'
        0x2D, // '-'
        0x3F, // '?'
        0x3E, // '>'
        0x21, // '!'
    ]

    private static func canonicalCalloutType(_ raw: String) -> String {
        let lower = raw.lowercased()
        return calloutAliases[lower] ?? lower
    }

    // MARK: - Line Splitting Helper

    private struct RawLine {
        let lineRange: NSRange
        let fullLineRange: NSRange
        let text: String
    }

    private static func collectRawLines(from ns: NSString) -> [RawLine] {
        let totalLength = ns.length
        guard totalLength > 0 else { return [] }

        var rawLines: [RawLine] = []
        var cursor = 0
        while cursor < totalLength {
            let fullLineRange = ns.lineRange(for: NSRange(location: cursor, length: 0))
            var contentLength = fullLineRange.length
            while contentLength > 0 {
                let c = ns.character(at: fullLineRange.location + contentLength - 1)
                if c == 0x0A || c == 0x0D {
                    contentLength -= 1
                } else {
                    break
                }
            }
            let lineRange = NSRange(location: fullLineRange.location, length: contentLength)
            rawLines.append(RawLine(
                lineRange: lineRange,
                fullLineRange: fullLineRange,
                text: ns.substring(with: lineRange)
            ))
            let nextCursor = NSMaxRange(fullLineRange)
            if nextCursor <= cursor { break }
            cursor = nextCursor
        }

        // Preserve trailing empty line after final line terminator to match NSTextView line topology.
        if totalLength > 0 {
            let lastUnit = ns.character(at: totalLength - 1)
            if lastUnit == 0x0A || lastUnit == 0x0D {
                let emptyRange = NSRange(location: totalLength, length: 0)
                rawLines.append(RawLine(lineRange: emptyRange, fullLineRange: emptyRange, text: ""))
            }
        }

        return rawLines
    }

    private static func findFrontmatterEndIndex(in rawLines: [RawLine]) -> Int? {
        guard rawLines.count >= 2 else { return nil }
        let first = trimTrailingWhitespace(rawLines[0].text)
        guard first == "---" else { return nil }
        for idx in 1..<rawLines.count {
            if trimTrailingWhitespace(rawLines[idx].text) == "---" {
                return idx
            }
        }
        return nil
    }

    private static func trimTrailingWhitespace(_ s: String) -> String {
        var end = s.endIndex
        while end > s.startIndex {
            let prev = s.index(before: end)
            let ch = s[prev]
            if ch == " " || ch == "\t" {
                end = prev
            } else {
                break
            }
        }
        return String(s[..<end])
    }

    // MARK: - Parser

    static func parse(text: String) -> ParsedDocument {
        let ns = text as NSString
        let totalLength = ns.length
        guard totalLength > 0 else {
            return ParsedDocument(
                lines: [],
                frontmatterBlock: nil,
                fencedCodeBlocks: [],
                calloutBlocks: [],
                tableBlocks: [],
                mathBlocks: [],
                commentBlocks: [],
                inlineTokens: []
            )
        }

        let rawLines = collectRawLines(from: ns)
        var lines: [ParsedLine] = []
        lines.reserveCapacity(rawLines.count)

        var frontmatterBlock: NSRange?
        var fencedBlocks: [FencedCodeBlock] = []
        var calloutBlocks: [CalloutBlock] = []
        var tableBlocks: [TableBlock] = []
        var mathBlocks: [MathBlock] = []
        var commentBlocks: [CommentBlock] = []
        var inlineTokens: [InlineToken] = []

        // Frontmatter: only if line 0 is `---` and a closing `---` exists later.
        let frontmatterEndIndex = findFrontmatterEndIndex(in: rawLines)
        if let endIdx = frontmatterEndIndex {
            let endLoc = NSMaxRange(rawLines[endIdx].lineRange)
            frontmatterBlock = NSRange(location: 0, length: endLoc)
        }

        // Multi-line block states
        var inCodeFence = false
        var activeFenceStart = 0
        var activeFenceChar: unichar = 0x60
        var activeFenceLength = 3
        var activeFenceLanguage: String?

        var inMathBlock = false
        var activeMathStart = 0

        var inCommentBlock = false
        var activeCommentStart = 0

        // Callout stack stores indices into `calloutBlocks` so emission stays in document order.
        var activeCalloutIndices: [Int] = []

        func closeCallouts(deeperThanOrEqual depth: Int) {
            while let lastIdx = activeCalloutIndices.last, calloutBlocks[lastIdx].depth >= depth {
                activeCalloutIndices.removeLast()
            }
        }

        func closeAllCallouts() {
            activeCalloutIndices.removeAll()
        }

        func extendActiveCallouts(toEnd endLocation: Int) {
            for idx in activeCalloutIndices {
                let existing = calloutBlocks[idx]
                let newLength = max(existing.blockRange.length, endLocation - existing.blockRange.location)
                calloutBlocks[idx] = CalloutBlock(
                    type: existing.type,
                    foldState: existing.foldState,
                    headerLineRange: existing.headerLineRange,
                    blockRange: NSRange(location: existing.blockRange.location, length: newLength),
                    depth: existing.depth
                )
            }
        }

        var lineIdx = 0
        while lineIdx < rawLines.count {
            let raw = rawLines[lineIdx]
            let lineRange = raw.lineRange
            let fullLineRange = raw.fullLineRange
            let lineString = raw.text

            // 1. Frontmatter
            if let fmEnd = frontmatterEndIndex, lineIdx <= fmEnd {
                let kind: BlockKind = (lineIdx == 0 || lineIdx == fmEnd)
                    ? .frontmatterFence(markerRange: lineRange)
                    : .frontmatterBody
                lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: kind))
                lineIdx += 1
                continue
            }

            // 2. Inside fenced code block
            if inCodeFence {
                if let closing = fencePrefixInfo(lineString),
                   closing.char == activeFenceChar,
                   closing.count >= activeFenceLength,
                   closing.isClosingOnly {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .codeFence(markerRange: lineRange, languageRange: nil)))
                    let blockEnd = NSMaxRange(lineRange)
                    fencedBlocks.append(FencedCodeBlock(
                        lineRange: NSRange(location: activeFenceStart, length: blockEnd - activeFenceStart),
                        language: activeFenceLanguage
                    ))
                    inCodeFence = false
                    activeFenceLanguage = nil
                } else {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .codeBlockBody))
                }
                lineIdx += 1
                continue
            }

            // 3. Inside multi-line math block
            if inMathBlock {
                let trimmed = lineString.trimmingCharacters(in: .whitespaces)
                if trimmed == "$$" {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .mathFence(markerRange: lineRange)))
                    let blockEnd = NSMaxRange(lineRange)
                    mathBlocks.append(MathBlock(lineRange: NSRange(location: activeMathStart, length: blockEnd - activeMathStart)))
                    inMathBlock = false
                } else {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .mathBlockBody))
                }
                lineIdx += 1
                continue
            }

            // 4. Inside multi-line comment block
            if inCommentBlock {
                if isBlockCommentClosing(lineString) {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .commentBlockFence(markerRange: lineRange)))
                    let blockEnd = NSMaxRange(lineRange)
                    commentBlocks.append(CommentBlock(lineRange: NSRange(location: activeCommentStart, length: blockEnd - activeCommentStart)))
                    inCommentBlock = false
                } else {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .commentBlockBody))
                }
                lineIdx += 1
                continue
            }

            // 5. Opening code fence
            if let info = fencePrefixInfo(lineString), info.canOpen {
                closeAllCallouts()
                inCodeFence = true
                activeFenceStart = lineRange.location
                activeFenceChar = info.char
                activeFenceLength = info.count
                let langRange = info.languageLocalRange.map {
                    NSRange(location: lineRange.location + $0.location, length: $0.length)
                }
                activeFenceLanguage = langRange.map { ns.substring(with: $0) }
                lines.append(ParsedLine(
                    lineRange: lineRange,
                    fullLineRange: fullLineRange,
                    blockKind: .codeFence(markerRange: lineRange, languageRange: langRange)
                ))
                lineIdx += 1
                continue
            }

            // 6. Display math block (single-line or multi-line opening)
            if let mathState = matchMathFenceStart(lineString) {
                closeAllCallouts()
                if mathState == .singleLine {
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .mathFence(markerRange: lineRange)))
                    mathBlocks.append(MathBlock(lineRange: lineRange))
                } else {
                    inMathBlock = true
                    activeMathStart = lineRange.location
                    lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .mathFence(markerRange: lineRange)))
                }
                lineIdx += 1
                continue
            }

            // 7. Block comment opening (line starts with `%%` and has no closing `%%` on same line)
            if isBlockCommentOpening(lineString) {
                closeAllCallouts()
                inCommentBlock = true
                activeCommentStart = lineRange.location
                lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: .commentBlockFence(markerRange: lineRange)))
                lineIdx += 1
                continue
            }

            // 8. Pipe table (header + separator + contiguous data rows)
            if lineIdx + 1 < rawLines.count,
               let headerCells = parseTableRowCells(lineString: lineString, lineRange: lineRange),
               let alignments = parseTableSeparatorAlignments(rawLines[lineIdx + 1].text),
               headerCells.count == alignments.count {
                closeAllCallouts()

                let headerLine = rawLines[lineIdx]
                let sepLine = rawLines[lineIdx + 1]
                lines.append(ParsedLine(
                    lineRange: headerLine.lineRange,
                    fullLineRange: headerLine.fullLineRange,
                    blockKind: .tableHeader(cellRanges: headerCells)
                ))
                for cellRange in headerCells where cellRange.length > 0 {
                    inlineTokens.append(contentsOf: parseInlineTokens(in: ns.substring(with: cellRange), baseOffset: cellRange.location))
                }

                lines.append(ParsedLine(
                    lineRange: sepLine.lineRange,
                    fullLineRange: sepLine.fullLineRange,
                    blockKind: .tableSeparator(alignments: alignments)
                ))

                var rowLineRanges: [NSRange] = [headerLine.lineRange, sepLine.lineRange]
                var tableEnd = NSMaxRange(sepLine.lineRange)
                var dataRowIndex = 0
                var nextIdx = lineIdx + 2

                while nextIdx < rawLines.count {
                    let rowRaw = rawLines[nextIdx]
                    if rowRaw.text.trimmingCharacters(in: .whitespaces).isEmpty { break }
                    guard hasUnescapedPipe(rowRaw.text),
                          let cells = parseTableRowCells(lineString: rowRaw.text, lineRange: rowRaw.lineRange) else {
                        break
                    }
                    lines.append(ParsedLine(
                        lineRange: rowRaw.lineRange,
                        fullLineRange: rowRaw.fullLineRange,
                        blockKind: .tableRow(cellRanges: cells, rowIndex: dataRowIndex)
                    ))
                    for cellRange in cells where cellRange.length > 0 {
                        inlineTokens.append(contentsOf: parseInlineTokens(in: ns.substring(with: cellRange), baseOffset: cellRange.location))
                    }
                    rowLineRanges.append(rowRaw.lineRange)
                    tableEnd = NSMaxRange(rowRaw.lineRange)
                    dataRowIndex += 1
                    nextIdx += 1
                }

                let tableRange = NSRange(location: headerLine.lineRange.location, length: tableEnd - headerLine.lineRange.location)
                tableBlocks.append(TableBlock(
                    lineRange: tableRange,
                    columnCount: alignments.count,
                    alignments: alignments,
                    rowLineRanges: rowLineRanges
                ))

                lineIdx = nextIdx
                continue
            }

            // 9. Callout / Blockquote / Standard block parsing
            let baseBlockKind = parseBlockKind(lineString: lineString, lineRange: lineRange)
            let resolvedKind: BlockKind

            switch baseBlockKind {
            case let .calloutHeader(type, foldState, _, _, _, titleRange, depth):
                closeCallouts(deeperThanOrEqual: depth)
                // Extend any enclosing outer callout to cover this nested header.
                extendActiveCallouts(toEnd: NSMaxRange(lineRange))
                let newIndex = calloutBlocks.count
                calloutBlocks.append(CalloutBlock(
                    type: type,
                    foldState: foldState,
                    headerLineRange: lineRange,
                    blockRange: lineRange,
                    depth: depth
                ))
                activeCalloutIndices.append(newIndex)
                resolvedKind = baseBlockKind
                if titleRange.length > 0 {
                    inlineTokens.append(contentsOf: parseInlineTokens(in: ns.substring(with: titleRange), baseOffset: titleRange.location))
                }

            case let .blockquote(markerRange, contentRange, depth):
                while let lastIdx = activeCalloutIndices.last, calloutBlocks[lastIdx].depth > depth {
                    activeCalloutIndices.removeLast()
                }
                if let topIdx = activeCalloutIndices.last {
                    let activeType = calloutBlocks[topIdx].type
                    extendActiveCallouts(toEnd: NSMaxRange(lineRange))
                    resolvedKind = .calloutBody(
                        type: activeType,
                        markerRange: markerRange,
                        contentRange: contentRange,
                        depth: depth
                    )
                } else {
                    resolvedKind = baseBlockKind
                }
                if contentRange.length > 0 {
                    inlineTokens.append(contentsOf: parseInlineTokens(in: ns.substring(with: contentRange), baseOffset: contentRange.location))
                }

            default:
                closeAllCallouts()
                resolvedKind = baseBlockKind
                if let inlineScope = inlineSearchRange(for: resolvedKind, lineRange: lineRange), inlineScope.length > 0 {
                    inlineTokens.append(contentsOf: parseInlineTokens(in: ns.substring(with: inlineScope), baseOffset: inlineScope.location))
                }
            }

            lines.append(ParsedLine(lineRange: lineRange, fullLineRange: fullLineRange, blockKind: resolvedKind))
            lineIdx += 1
        }

        // Flush unclosed multi-line blocks at EOF
        if inCodeFence {
            fencedBlocks.append(FencedCodeBlock(
                lineRange: NSRange(location: activeFenceStart, length: totalLength - activeFenceStart),
                language: activeFenceLanguage
            ))
        }
        if inMathBlock {
            mathBlocks.append(MathBlock(
                lineRange: NSRange(location: activeMathStart, length: totalLength - activeMathStart)
            ))
        }
        if inCommentBlock {
            commentBlocks.append(CommentBlock(
                lineRange: NSRange(location: activeCommentStart, length: totalLength - activeCommentStart)
            ))
        }

        return ParsedDocument(
            lines: lines,
            frontmatterBlock: frontmatterBlock,
            fencedCodeBlocks: fencedBlocks,
            calloutBlocks: calloutBlocks,
            tableBlocks: tableBlocks,
            mathBlocks: mathBlocks,
            commentBlocks: commentBlocks,
            inlineTokens: inlineTokens
        )
    }

    // MARK: - Block Helpers

    private struct FenceInfo {
        let char: unichar
        let count: Int
        let canOpen: Bool
        let isClosingOnly: Bool
        let languageLocalRange: NSRange?
    }

    private static func fencePrefixInfo(_ line: String) -> FenceInfo? {
        let ns = line as NSString
        let len = ns.length
        var idx = 0
        while idx < len && (ns.character(at: idx) == 0x20 || ns.character(at: idx) == 0x09) {
            idx += 1
        }
        guard idx < len else { return nil }
        let first = ns.character(at: idx)
        guard first == 0x60 || first == 0x7E else { return nil } // '`' or '~'
        var count = 0
        while idx + count < len && ns.character(at: idx + count) == first {
            count += 1
        }
        guard count >= 3 else { return nil }

        let afterFence = idx + count
        var restStart = afterFence
        while restStart < len && (ns.character(at: restStart) == 0x20 || ns.character(at: restStart) == 0x09) {
            restStart += 1
        }
        let isClosingOnly = (restStart == len)

        // CommonMark: backtick fence info string cannot contain backticks.
        var canOpen = true
        if first == 0x60 {
            for pos in afterFence..<len {
                if ns.character(at: pos) == 0x60 {
                    canOpen = false
                    break
                }
            }
        }

        var langRange: NSRange?
        if restStart < len {
            var langEnd = restStart
            while langEnd < len {
                let c = ns.character(at: langEnd)
                if c == 0x20 || c == 0x09 { break }
                langEnd += 1
            }
            if langEnd > restStart {
                langRange = NSRange(location: restStart, length: langEnd - restStart)
            }
        }

        return FenceInfo(
            char: first,
            count: count,
            canOpen: canOpen,
            isClosingOnly: isClosingOnly,
            languageLocalRange: langRange
        )
    }

    private enum MathFenceStart {
        case singleLine
        case multiLine
    }

    private static func matchMathFenceStart(_ line: String) -> MathFenceStart? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("$$") else { return nil }
        if trimmed == "$$" {
            return .multiLine
        }
        // Single-line display math: `$$expr$$` with no unescaped `$$` inside `expr`.
        let afterOpen = String(trimmed.dropFirst(2))
        if afterOpen.hasSuffix("$$") && afterOpen.count >= 2 && !isEscapedSuffix(afterOpen, suffix: "$$") {
            let inner = String(afterOpen.dropLast(2))
            if containsUnescapedDoubleDollar(in: inner) {
                return nil
            }
            return .singleLine
        }
        // If an unescaped `$$` appears mid-line followed by trailing text (e.g. `$$a$$ + $$b$$`),
        // do not open an unclosed multi-line math block.
        if containsUnescapedDoubleDollar(in: afterOpen) {
            return nil
        }
        return .multiLine
    }

    private static func isEscapedSuffix(_ s: String, suffix: String) -> Bool {
        guard s.count > suffix.count else { return false }
        var idx = s.index(s.endIndex, offsetBy: -suffix.count)
        var backslashes = 0
        while idx > s.startIndex {
            let prev = s.index(before: idx)
            if s[prev] == "\\" {
                backslashes += 1
                idx = prev
            } else {
                break
            }
        }
        return backslashes % 2 == 1
    }

    private static func containsUnescapedDoubleDollar(in s: String) -> Bool {
        let ns = s as NSString
        var i = 0
        while i + 1 < ns.length {
            if ns.character(at: i) == 0x5C {
                i += 2
                continue
            }
            if ns.character(at: i) == 0x24 && ns.character(at: i + 1) == 0x24 {
                return true
            }
            i += 1
        }
        return false
    }

    private static func isBlockCommentOpening(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("%%") else { return false }
        let rest = trimmed.dropFirst(2)
        return !rest.contains("%%")
    }

    private static func isBlockCommentClosing(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed == "%%"
            || trimmed.hasPrefix("%%")
            || (trimmed.hasSuffix("%%") && !isEscapedSuffix(trimmed, suffix: "%%"))
    }

    private static func hasUnescapedPipe(_ line: String) -> Bool {
        let ns = line as NSString
        var i = 0
        while i < ns.length {
            let c = ns.character(at: i)
            if c == 0x5C {
                i += 2
                continue
            }
            if c == 0x7C { // '|'
                return true
            }
            i += 1
        }
        return false
    }

    private static func splitTableSegments(_ line: String) -> [NSRange]? {
        let ns = line as NSString
        let len = ns.length
        guard len > 0 else { return nil }

        // Find unescaped pipes while ignoring outer whitespace.
        var leading = 0
        while leading < len && (ns.character(at: leading) == 0x20 || ns.character(at: leading) == 0x09) {
            leading += 1
        }
        var trailing = len
        while trailing > leading && (ns.character(at: trailing - 1) == 0x20 || ns.character(at: trailing - 1) == 0x09) {
            trailing -= 1
        }
        guard trailing > leading else { return nil }

        var pipePositions: [Int] = []
        var i = leading
        while i < trailing {
            let c = ns.character(at: i)
            if c == 0x5C {
                i += 2
                continue
            }
            if c == 0x7C {
                pipePositions.append(i)
            }
            i += 1
        }
        guard !pipePositions.isEmpty else { return nil }

        var startIdx = leading
        var endIdx = trailing
        var innerPipes = pipePositions

        if innerPipes.first == leading {
            startIdx = leading + 1
            innerPipes.removeFirst()
        }
        if let lastPipe = innerPipes.last, lastPipe == trailing - 1 {
            endIdx = trailing - 1
            innerPipes.removeLast()
        }

        // Reject degenerate single lone pipe line `|`
        if startIdx == endIdx && innerPipes.isEmpty {
            return nil
        }

        var segments: [NSRange] = []
        var segStart = startIdx
        for pipePos in innerPipes {
            segments.append(NSRange(location: segStart, length: pipePos - segStart))
            segStart = pipePos + 1
        }
        segments.append(NSRange(location: segStart, length: endIdx - segStart))
        return segments
    }

    private static func parseTableRowCells(lineString: String, lineRange: NSRange) -> [NSRange]? {
        guard let rawSegments = splitTableSegments(lineString) else { return nil }
        let ns = lineString as NSString
        return rawSegments.map { seg in
            var s = seg.location
            var e = NSMaxRange(seg)
            while s < e && (ns.character(at: s) == 0x20 || ns.character(at: s) == 0x09) {
                s += 1
            }
            while e > s && (ns.character(at: e - 1) == 0x20 || ns.character(at: e - 1) == 0x09) {
                e -= 1
            }
            if s == e {
                // Place empty-cell range cleanly inside padding when spaces exist (for Tab caret placement).
                let anchor = seg.length >= 2 ? seg.location + 1 : seg.location
                return NSRange(location: lineRange.location + anchor, length: 0)
            }
            return NSRange(location: lineRange.location + s, length: e - s)
        }
    }

    private static func parseTableSeparatorAlignments(_ lineString: String) -> [TableAlignment]? {
        guard let rawSegments = splitTableSegments(lineString) else { return nil }
        let ns = lineString as NSString
        var alignments: [TableAlignment] = []
        alignments.reserveCapacity(rawSegments.count)

        for seg in rawSegments {
            let cell = ns.substring(with: seg).trimmingCharacters(in: .whitespaces)
            guard !cell.isEmpty else { return nil }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            var inner = cell[...]
            if startsColon { inner = inner.dropFirst() }
            if endsColon && !inner.isEmpty { inner = inner.dropLast() }
            guard inner.count >= 2, inner.allSatisfy({ $0 == "-" }) else {
                return nil
            }
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.right)
            } else {
                alignments.append(.left)
            }
        }
        return alignments.isEmpty ? nil : alignments
    }

    private static func leadingIndentWidth(_ ns: NSString, start: Int, maxLen: Int) -> (chars: Int, visualSpaces: Int) {
        var idx = 0
        var visual = 0
        while idx < maxLen {
            let c = ns.character(at: start + idx)
            if c == 0x20 { // space
                visual += 1
                idx += 1
            } else if c == 0x09 { // tab
                visual += 2
                idx += 1
            } else {
                break
            }
        }
        return (idx, visual)
    }

    private static func parseBlockKind(lineString: String, lineRange: NSRange) -> BlockKind {
        let ns = lineString as NSString
        let len = ns.length
        guard len > 0 else { return .paragraph }

        let base = lineRange.location

        // Horizontal rule: 3+ -, _, or * (ignoring spaces/tabs)
        if isHorizontalRule(lineString) {
            return .horizontalRule(markerRange: lineRange)
        }

        // Heading: ^(#{1,6})(\s+)(.*)$
        if ns.character(at: 0) == 0x23 { // '#'
            var hashes = 0
            while hashes < len && hashes < 7 && ns.character(at: hashes) == 0x23 {
                hashes += 1
            }
            if hashes >= 1 && hashes <= 6 && hashes < len {
                var after = hashes
                while after < len && (ns.character(at: after) == 0x20 || ns.character(at: after) == 0x09) {
                    after += 1
                }
                if after > hashes {
                    let markerRange = NSRange(location: base, length: after)
                    let contentRange = NSRange(location: base + after, length: len - after)
                    return .heading(level: hashes, markerRange: markerRange, contentRange: contentRange)
                }
            }
        }

        // Footnote definition: ^\[\^([^\s\]]+)\]:(?:\s+(.*))?$
        if ns.character(at: 0) == 0x5B && len >= 5 && ns.character(at: 1) == 0x5E {
            var idx = 2
            while idx < len {
                let c = ns.character(at: idx)
                if c == 0x5D { break }
                if c == 0x20 || c == 0x09 || c == 0x5B { idx = len; break }
                idx += 1
            }
            if idx > 2 && idx + 1 < len && ns.character(at: idx) == 0x5D && ns.character(at: idx + 1) == 0x3A {
                let afterColon = idx + 2
                if afterColon == len || ns.character(at: afterColon) == 0x20 || ns.character(at: afterColon) == 0x09 {
                    var contentStart = afterColon
                    while contentStart < len && (ns.character(at: contentStart) == 0x20 || ns.character(at: contentStart) == 0x09) {
                        contentStart += 1
                    }
                    let labelRange = NSRange(location: base, length: afterColon)
                    let contentRange = NSRange(location: base + contentStart, length: len - contentStart)
                    return .footnoteDefinition(labelRange: labelRange, contentRange: contentRange)
                }
            }
        }

        let indent = leadingIndentWidth(ns, start: 0, maxLen: len)
        let afterIndent = indent.chars

        // Callout header & blockquote: ^\s*(>+\s?)
        if afterIndent < len && ns.character(at: afterIndent) == 0x3E { // '>'
            var idx = afterIndent
            var depth = 0
            while idx < len {
                let c = ns.character(at: idx)
                if c == 0x3E {
                    depth += 1
                    idx += 1
                    if idx < len && (ns.character(at: idx) == 0x20 || ns.character(at: idx) == 0x09) {
                        idx += 1
                    }
                } else {
                    break
                }
            }
            let safeDepth = max(1, depth)
            let markerRange = NSRange(location: base, length: idx)
            let contentRange = NSRange(location: base + idx, length: len - idx)

            if let callout = matchCalloutHeaderContent(ns, from: idx, limit: len, baseOffset: base) {
                return .calloutHeader(
                    type: callout.type,
                    foldState: callout.foldState,
                    markerRange: markerRange,
                    badgeRange: callout.badgeRange,
                    foldMarkerRange: callout.foldMarkerRange,
                    titleRange: callout.titleRange,
                    depth: safeDepth
                )
            }
            return .blockquote(markerRange: markerRange, contentRange: contentRange, depth: safeDepth)
        }

        // Checklist & unordered list: ^\s*[-*+]\s+
        if afterIndent + 1 < len {
            let bullet = ns.character(at: afterIndent)
            let next = ns.character(at: afterIndent + 1)
            if (bullet == 0x2D || bullet == 0x2A || bullet == 0x2B) && (next == 0x20 || next == 0x09) {
                var idx = afterIndent + 1
                while idx < len && (ns.character(at: idx) == 0x20 || ns.character(at: idx) == 0x09) {
                    idx += 1
                }
                if idx + 2 < len,
                   ns.character(at: idx) == 0x5B, // '['
                   ns.character(at: idx + 2) == 0x5D { // ']'
                    let stateUnit = ns.character(at: idx + 1)
                    if validChecklistStatusUnits.contains(stateUnit) {
                        let afterBracket = idx + 3
                        let hasSpaceAfter = afterBracket < len && (ns.character(at: afterBracket) == 0x20 || ns.character(at: afterBracket) == 0x09)
                        if hasSpaceAfter || afterBracket == len {
                            var contentStart = afterBracket
                            if hasSpaceAfter {
                                while contentStart < len && (ns.character(at: contentStart) == 0x20 || ns.character(at: contentStart) == 0x09) {
                                    contentStart += 1
                                }
                            }
                            let statusChar = Character(UnicodeScalar(stateUnit) ?? " ")
                            let isChecked = (stateUnit == 0x78 || stateUnit == 0x58 || stateUnit == 0x2D)
                            let checkboxRange = NSRange(location: base + idx, length: 3)
                            let markerRange = NSRange(location: base, length: contentStart)
                            let contentRange = NSRange(location: base + contentStart, length: len - contentStart)
                            return .checklist(
                                indentWidth: indent.visualSpaces,
                                markerRange: markerRange,
                                checkboxRange: checkboxRange,
                                statusChar: statusChar,
                                isChecked: isChecked,
                                contentRange: contentRange
                            )
                        }
                    }
                }
                let markerRange = NSRange(location: base, length: idx)
                let contentRange = NSRange(location: base + idx, length: len - idx)
                return .unorderedList(indentWidth: indent.visualSpaces, markerRange: markerRange, contentRange: contentRange)
            }
        }

        // Ordered list: ^\s*\d+[.)]\s+
        var numEnd = afterIndent
        while numEnd < len {
            let c = ns.character(at: numEnd)
            if c >= 0x30 && c <= 0x39 {
                numEnd += 1
            } else {
                break
            }
        }
        if numEnd > afterIndent && numEnd + 1 < len {
            let delimUnit = ns.character(at: numEnd)
            if delimUnit == 0x2E || delimUnit == 0x29 { // '.' or ')'
                let afterDelim = numEnd + 1
                if ns.character(at: afterDelim) == 0x20 || ns.character(at: afterDelim) == 0x09 {
                    var contentStart = afterDelim + 1
                    while contentStart < len && (ns.character(at: contentStart) == 0x20 || ns.character(at: contentStart) == 0x09) {
                        contentStart += 1
                    }
                    let numberString = ns.substring(with: NSRange(location: afterIndent, length: numEnd - afterIndent))
                    let number = Int(numberString) ?? 1
                    let delimiter: Character = delimUnit == 0x2E ? "." : ")"
                    let markerRange = NSRange(location: base, length: contentStart)
                    let contentRange = NSRange(location: base + contentStart, length: len - contentStart)
                    return .orderedList(
                        indentWidth: indent.visualSpaces,
                        number: number,
                        delimiter: delimiter,
                        markerRange: markerRange,
                        contentRange: contentRange
                    )
                }
            }
        }

        return .paragraph
    }

    private struct CalloutHeaderMatch {
        let type: String
        let foldState: CalloutFoldState
        let badgeRange: NSRange
        let foldMarkerRange: NSRange?
        let titleRange: NSRange
    }

    private static func matchCalloutHeaderContent(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> CalloutHeaderMatch? {
        guard start + 3 < limit,
              ns.character(at: start) == 0x5B,     // '['
              ns.character(at: start + 1) == 0x21  // '!'
        else { return nil }

        var idx = start + 2
        while idx < limit {
            let c = ns.character(at: idx)
            if c == 0x5D { break } // ']'
            let isValid = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x5F
            if !isValid { return nil }
            idx += 1
        }
        guard idx > start + 2, idx < limit, ns.character(at: idx) == 0x5D else { return nil }

        let rawType = ns.substring(with: NSRange(location: start + 2, length: idx - (start + 2)))
        let type = canonicalCalloutType(rawType)

        var badgeEnd = idx + 1
        var foldState: CalloutFoldState = .none
        var foldMarkerRange: NSRange?
        if badgeEnd < limit {
            let next = ns.character(at: badgeEnd)
            if next == 0x2B { // '+'
                foldState = .expanded
                foldMarkerRange = NSRange(location: baseOffset + badgeEnd, length: 1)
                badgeEnd += 1
            } else if next == 0x2D { // '-'
                foldState = .collapsed
                foldMarkerRange = NSRange(location: baseOffset + badgeEnd, length: 1)
                badgeEnd += 1
            }
        }

        // After badge (+ optional +/-) must be EOL or whitespace.
        if badgeEnd < limit {
            let afterBadge = ns.character(at: badgeEnd)
            guard afterBadge == 0x20 || afterBadge == 0x09 else { return nil }
        }

        var titleStart = badgeEnd
        while titleStart < limit && (ns.character(at: titleStart) == 0x20 || ns.character(at: titleStart) == 0x09) {
            titleStart += 1
        }

        let badgeRange = NSRange(location: baseOffset + start, length: badgeEnd - start)
        let titleRange = NSRange(location: baseOffset + titleStart, length: limit - titleStart)
        return CalloutHeaderMatch(
            type: type,
            foldState: foldState,
            badgeRange: badgeRange,
            foldMarkerRange: foldMarkerRange,
            titleRange: titleRange
        )
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        var marker: Character?
        var count = 0
        for ch in line {
            if ch == " " || ch == "\t" { continue }
            if ch == "-" || ch == "_" || ch == "*" {
                if let m = marker, m != ch { return false }
                marker = ch
                count += 1
            } else {
                return false
            }
        }
        return count >= 3
    }

    private static func inlineSearchRange(for blockKind: BlockKind, lineRange: NSRange) -> NSRange? {
        switch blockKind {
        case .frontmatterFence, .frontmatterBody,
             .codeFence, .codeBlockBody,
             .mathFence, .mathBlockBody,
             .commentBlockFence, .commentBlockBody,
             .tableSeparator,
             .horizontalRule:
            return nil
        case .tableHeader, .tableRow, .calloutHeader:
            // Handled explicitly per cell / titleRange.
            return nil
        case let .heading(_, _, contentRange),
             let .calloutBody(_, _, contentRange, _),
             let .blockquote(_, contentRange, _),
             let .checklist(_, _, _, _, _, contentRange),
             let .unorderedList(_, _, contentRange),
             let .orderedList(_, _, _, _, contentRange),
             let .footnoteDefinition(_, contentRange):
            return contentRange
        case .paragraph:
            return lineRange
        }
    }

    // MARK: - Inline Token Parser

    private static func isWordChar(_ c: unichar) -> Bool {
        return (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F
    }

    private static func isTagChar(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII {
            let v = scalar.value
            return (v >= 0x30 && v <= 0x39)
                || (v >= 0x41 && v <= 0x5A)
                || (v >= 0x61 && v <= 0x7A)
                || v == 0x5F // '_'
                || v == 0x2D // '-'
                || v == 0x2F // '/'
        }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    private static func parseInlineTokens(in text: String, baseOffset: Int, nestingDepth: Int = 0) -> [InlineToken] {
        let ns = text as NSString
        let len = ns.length
        guard len > 0 else { return [] }

        var tokens: [InlineToken] = []
        var i = 0

        while i < len {
            let c = ns.character(at: i)

            // 1. Escaped character
            if c == 0x5C && i + 1 < len { // '\'
                let next = ns.character(at: i + 1)
                if escapableChars.contains(next) {
                    tokens.append(.escapedChar(
                        fullRange: NSRange(location: baseOffset + i, length: 2),
                        slashRange: NSRange(location: baseOffset + i, length: 1),
                        charRange: NSRange(location: baseOffset + i + 1, length: 1)
                    ))
                    i += 2
                    continue
                }
                i += 2
                continue
            }

            // 2. Inline code: `...` or ``...`` — highest precedence after escapes
            if c == 0x60 { // '`'
                var tickCount = 0
                while i + tickCount < len && ns.character(at: i + tickCount) == 0x60 {
                    tickCount += 1
                }
                if let closePos = findClosingBackticks(ns, count: tickCount, from: i + tickCount, limit: len),
                   closePos > i + tickCount {
                    let fullRange = NSRange(location: baseOffset + i, length: (closePos + tickCount) - i)
                    let openRange = NSRange(location: baseOffset + i, length: tickCount)
                    let contentRange = NSRange(location: baseOffset + i + tickCount, length: closePos - (i + tickCount))
                    let closeRange = NSRange(location: baseOffset + closePos, length: tickCount)
                    tokens.append(.inlineCode(
                        fullRange: fullRange,
                        openMarker: openRange,
                        contentRange: contentRange,
                        closeMarker: closeRange
                    ))
                    i = closePos + tickCount
                    continue
                }
                i += tickCount
                continue
            }

            // 3. Inline math: $expr$ (skip $$ runs; no space after open or before close; no newline)
            if c == 0x24 { // '$'
                if i + 1 < len && ns.character(at: i + 1) == 0x24 {
                    var run = 0
                    while i + run < len && ns.character(at: i + run) == 0x24 {
                        run += 1
                    }
                    i += run
                    continue
                }
                if let mathMatch = matchInlineMath(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(mathMatch.token)
                    i = mathMatch.nextIndex
                    continue
                }
                i += 1
                continue
            }

            // 4. Inline comment: %%...%%
            if c == 0x25 && i + 1 < len && ns.character(at: i + 1) == 0x25 { // '%%'
                if let closePos = findClosingPair(ns, char: 0x25, from: i + 2, limit: len) {
                    let fullRange = NSRange(location: baseOffset + i, length: (closePos + 2) - i)
                    let openRange = NSRange(location: baseOffset + i, length: 2)
                    let contentRange = NSRange(location: baseOffset + i + 2, length: closePos - (i + 2))
                    let closeRange = NSRange(location: baseOffset + closePos, length: 2)
                    tokens.append(.inlineComment(
                        fullRange: fullRange,
                        openMarker: openRange,
                        contentRange: contentRange,
                        closeMarker: closeRange
                    ))
                    i = closePos + 2
                    continue
                }
                i += 2
                continue
            }

            // 5. Highlight: ==text== and colored emoji highlights (==🔴text==, etc.)
            if c == 0x3D && i + 1 < len && ns.character(at: i + 1) == 0x3D { // '=='
                if let highlightMatch = matchHighlight(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(highlightMatch.token)
                    i = highlightMatch.nextIndex
                    continue
                }
                i += 2
                continue
            }

            // 6. Embed wikilink: ![[Target]] / ![[Target|Alias]]
            if c == 0x21 && i + 2 < len && ns.character(at: i + 1) == 0x5B && ns.character(at: i + 2) == 0x5B {
                if let wikiMatch = matchWikilink(ns, from: i, limit: len, baseOffset: baseOffset, isEmbed: true) {
                    tokens.append(wikiMatch.token)
                    i = wikiMatch.nextIndex
                    continue
                }
            }

            // 7. Wikilink, Footnote ref, Markdown link, Audio timestamp
            if c == 0x5B { // '['
                if i + 1 < len && ns.character(at: i + 1) == 0x5B {
                    if let wikiMatch = matchWikilink(ns, from: i, limit: len, baseOffset: baseOffset, isEmbed: false) {
                        tokens.append(wikiMatch.token)
                        i = wikiMatch.nextIndex
                        continue
                    }
                }
                if let fnMatch = matchFootnoteRef(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(fnMatch.token)
                    i = fnMatch.nextIndex
                    continue
                }
                if let linkMatch = matchLink(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(linkMatch.token)
                    i = linkMatch.nextIndex
                    continue
                }
                if let stampMatch = matchTimestamp(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(stampMatch.token)
                    i = stampMatch.nextIndex
                    continue
                }
                i += 1
                continue
            }

            // 8. Tags: #tag, #nested/tag, #kebab-case, #camelCase, #y1984 (reject #1984)
            if c == 0x23 { // '#'
                let validBoundary = (i == 0) || ns.character(at: i - 1) == 0x20 || ns.character(at: i - 1) == 0x09
                if validBoundary, let tagMatch = matchTag(ns, from: i, limit: len, baseOffset: baseOffset) {
                    tokens.append(tagMatch.token)
                    i = tagMatch.nextIndex
                    continue
                }
                i += 1
                continue
            }

            // 9. Strikethrough: ~~...~~
            if c == 0x7E && i + 1 < len && ns.character(at: i + 1) == 0x7E { // '~~'
                if let closePos = findClosingPair(ns, char: 0x7E, from: i + 2, limit: len), closePos > i + 2 {
                    let fullRange = NSRange(location: baseOffset + i, length: (closePos + 2) - i)
                    let openRange = NSRange(location: baseOffset + i, length: 2)
                    let contentRange = NSRange(location: baseOffset + i + 2, length: closePos - (i + 2))
                    let closeRange = NSRange(location: baseOffset + closePos, length: 2)
                    tokens.append(.strikethrough(
                        fullRange: fullRange,
                        openMarker: openRange,
                        contentRange: contentRange,
                        closeMarker: closeRange
                    ))
                    i = closePos + 2
                    continue
                }
            }

            // 10. Bold-italic (*** / ___), Bold (** / __), Italic (* / _)
            if c == 0x2A || c == 0x5F { // '*' or '_'
                let isUnderscore = (c == 0x5F)
                let prevIsWord = isUnderscore && i > 0 && isWordChar(ns.character(at: i - 1))

                if !prevIsWord {
                    var runLen = 0
                    while i + runLen < len && ns.character(at: i + runLen) == c && runLen < 3 {
                        runLen += 1
                    }

                    var matched = false
                    for attempt in stride(from: runLen, through: 1, by: -1) {
                        let startContent = i + attempt
                        guard startContent < len else { continue }
                        let firstContentChar = ns.character(at: startContent)
                        if firstContentChar == 0x20 || firstContentChar == 0x09 { continue }

                        if let closePos = findClosingDelim(
                            ns,
                            char: c,
                            count: attempt,
                            from: startContent,
                            limit: len,
                            checkWordBoundary: isUnderscore
                        ), closePos > startContent {
                            let lastContentChar = ns.character(at: closePos - 1)
                            if lastContentChar == 0x20 || lastContentChar == 0x09 { continue }

                            let fullRange = NSRange(location: baseOffset + i, length: (closePos + attempt) - i)
                            let openRange = NSRange(location: baseOffset + i, length: attempt)
                            let contentRange = NSRange(location: baseOffset + startContent, length: closePos - startContent)
                            let closeRange = NSRange(location: baseOffset + closePos, length: attempt)
                            let token: InlineToken
                            if attempt == 3 {
                                token = .boldItalic(fullRange: fullRange, openMarker: openRange, contentRange: contentRange, closeMarker: closeRange)
                            } else if attempt == 2 {
                                token = .bold(fullRange: fullRange, openMarker: openRange, contentRange: contentRange, closeMarker: closeRange)
                            } else {
                                token = .italic(fullRange: fullRange, openMarker: openRange, contentRange: contentRange, closeMarker: closeRange)
                            }
                            tokens.append(token)
                            if nestingDepth < 8 {
                                let innerText = ns.substring(with: NSRange(location: startContent, length: closePos - startContent))
                                tokens.append(contentsOf: parseInlineTokens(
                                    in: innerText,
                                    baseOffset: baseOffset + startContent,
                                    nestingDepth: nestingDepth + 1
                                ))
                            }
                            i = closePos + attempt
                            matched = true
                            break
                        }
                    }
                    if matched { continue }
                }
            }

            i += 1
        }

        return tokens
    }

    private static func findClosingBackticks(_ ns: NSString, count: Int, from start: Int, limit: Int) -> Int? {
        var idx = start
        while idx < limit {
            if ns.character(at: idx) == 0x60 {
                var run = 0
                while idx + run < limit && ns.character(at: idx + run) == 0x60 {
                    run += 1
                }
                if run == count {
                    return idx
                }
                idx += run
            } else {
                idx += 1
            }
        }
        return nil
    }

    private static func findClosingPair(_ ns: NSString, char: unichar, from start: Int, limit: Int) -> Int? {
        var idx = start
        while idx + 1 < limit {
            if ns.character(at: idx) == 0x5C {
                idx += 2
                continue
            }
            if ns.character(at: idx) == char && ns.character(at: idx + 1) == char {
                return idx
            }
            idx += 1
        }
        return nil
    }

    private static let maxInlineScanDistance = 512

    private static func findClosingDelim(
        _ ns: NSString,
        char: unichar,
        count: Int,
        from start: Int,
        limit: Int,
        checkWordBoundary: Bool
    ) -> Int? {
        let effectiveLimit = min(limit, start + maxInlineScanDistance)
        var idx = start
        var openBold = 0
        var openItalic = 0
        var openItalicFromTripleStart = false

        while idx + count <= effectiveLimit {
            let cur = ns.character(at: idx)
            if cur == 0x5C {
                idx += 2
                continue
            }
            if cur == 0x60 {
                var tickCount = 0
                while idx + tickCount < effectiveLimit && ns.character(at: idx + tickCount) == 0x60 {
                    tickCount += 1
                }
                if let closeTick = findClosingBackticks(ns, count: tickCount, from: idx + tickCount, limit: effectiveLimit) {
                    idx = closeTick + tickCount
                    continue
                }
                idx += tickCount
                continue
            }
            if cur == 0x24 {
                if idx + 1 < effectiveLimit && ns.character(at: idx + 1) == 0x24 {
                    idx += 2
                    continue
                }
                if let mathClose = findInlineMathClose(ns, from: idx, limit: effectiveLimit) {
                    idx = mathClose + 1
                    continue
                }
            }
            if cur == 0x25 && idx + 1 < effectiveLimit && ns.character(at: idx + 1) == 0x25 {
                if let commentClose = findClosingPair(ns, char: 0x25, from: idx + 2, limit: effectiveLimit) {
                    idx = commentClose + 2
                    continue
                }
            }
            if cur == char {
                var run = 0
                while idx + run < effectiveLimit && ns.character(at: idx + run) == char {
                    run += 1
                }
                let isAtStart = (idx == start)
                let prevChar: unichar? = isAtStart ? nil : ns.character(at: idx - 1)
                let prevIsWhitespace = prevChar == 0x20 || prevChar == 0x09
                let nextChar: unichar? = (idx + run < limit) ? ns.character(at: idx + run) : nil
                let nextIsWhitespace = (nextChar == nil) || nextChar == 0x20 || nextChar == 0x09
                let canOpenByBoundary = !checkWordBoundary || isAtStart || (prevChar.map { !isWordChar($0) } ?? true)

                func canClose(at closeEnd: Int) -> Bool {
                    !checkWordBoundary || closeEnd >= limit || !isWordChar(ns.character(at: closeEnd))
                }

                if count == 3 {
                    if run == 3 && !isAtStart && !prevIsWhitespace && openBold == 0 && openItalic == 0 && canClose(at: idx + 3) {
                        return idx
                    }
                    if run >= 3 {
                        var remaining = run
                        if !isAtStart && !prevIsWhitespace {
                            if openBold > 0 && remaining >= 2 {
                                openBold -= 1
                                remaining -= 2
                            }
                            if openItalic > 0 && remaining >= 1 {
                                openItalic -= 1
                                remaining -= 1
                            }
                            if remaining >= 3 && openBold == 0 && openItalic == 0 {
                                let closePos = idx + (run - 3)
                                if canClose(at: closePos + 3) {
                                    return closePos
                                }
                            }
                        }
                        if !nextIsWhitespace && canOpenByBoundary {
                            if remaining >= 3 {
                                openBold += 1
                                openItalic += 1
                            } else if remaining == 2 {
                                openBold += 1
                            } else if remaining == 1 {
                                openItalic += 1
                            }
                        }
                    } else if run == 2 {
                        if !isAtStart && !prevIsWhitespace && openBold > 0 {
                            openBold -= 1
                        } else if !nextIsWhitespace && canOpenByBoundary {
                            openBold += 1
                        }
                    } else if run == 1 {
                        if !isAtStart && !prevIsWhitespace && openItalic > 0 {
                            openItalic -= 1
                        } else if (isAtStart || prevIsWhitespace) && !nextIsWhitespace && canOpenByBoundary {
                            openItalic += 1
                        }
                    }
                    idx += run
                    continue
                }

                if count == 2 {
                    if run == 1 {
                        if isAtStart {
                            if !nextIsWhitespace && canOpenByBoundary {
                                openItalic += 1
                                openItalicFromTripleStart = true
                            }
                        } else if !prevIsWhitespace && openItalic > 0 {
                            openItalic -= 1
                            if openItalic == 0 {
                                openItalicFromTripleStart = false
                            }
                        } else if prevIsWhitespace && !nextIsWhitespace && canOpenByBoundary {
                            openItalic += 1
                        }
                        idx += run
                        continue
                    }
                    if run == 2 {
                        if !isAtStart && !prevIsWhitespace {
                            if openBold > 0 {
                                openBold -= 1
                                idx += run
                                continue
                            }
                            if !openItalicFromTripleStart && canClose(at: idx + 2) {
                                return idx
                            }
                        }
                        if !nextIsWhitespace && canOpenByBoundary {
                            openBold += 1
                        }
                        idx += run
                        continue
                    }
                    // run >= 3
                    if isAtStart {
                        if !nextIsWhitespace && canOpenByBoundary {
                            openBold += 1
                            openItalic += 1
                        }
                        idx += run
                        continue
                    }
                    var remaining = run
                    if !prevIsWhitespace {
                        if openBold > 0 && remaining >= 2 {
                            openBold -= 1
                            remaining -= 2
                        }
                        if openItalic > 0 && remaining >= 1 {
                            openItalic -= 1
                            remaining -= 1
                            if openItalic == 0 {
                                openItalicFromTripleStart = false
                            }
                        }
                        if openBold == 0 && !openItalicFromTripleStart && remaining >= 2 {
                            let closePos = idx + (run - 2)
                            if canClose(at: closePos + 2) {
                                return closePos
                            }
                        }
                    }
                    if !nextIsWhitespace && canOpenByBoundary {
                        if remaining >= 3 {
                            openBold += 1
                            openItalic += 1
                        } else if remaining == 2 {
                            openBold += 1
                        } else if remaining == 1 {
                            openItalic += 1
                        }
                    }
                    idx += run
                    continue
                }

                // count == 1
                if run == 1 {
                    if !isAtStart && !prevIsWhitespace {
                        if openItalic > 0 {
                            openItalic -= 1
                        } else if canClose(at: idx + 1) {
                            return idx
                        }
                    } else if (isAtStart || prevIsWhitespace) && !nextIsWhitespace && canOpenByBoundary {
                        openItalic += 1
                    }
                    idx += run
                    continue
                }
                if run == 2 {
                    if !isAtStart && !prevIsWhitespace && openBold > 0 {
                        openBold -= 1
                    } else if !nextIsWhitespace && canOpenByBoundary {
                        openBold += 1
                    }
                    idx += run
                    continue
                }
                // run >= 3
                if isAtStart {
                    if !nextIsWhitespace && canOpenByBoundary {
                        openBold += 1
                        openItalic += 1
                    }
                    idx += run
                    continue
                }
                var remaining = run
                var pos = idx
                if !prevIsWhitespace {
                    if openBold > 0 && remaining >= 2 {
                        openBold -= 1
                        remaining -= 2
                        pos += 2
                    }
                    if openItalic > 0 && remaining >= 1 {
                        openItalic -= 1
                        remaining -= 1
                        pos += 1
                    }
                    if remaining >= 1 && openItalic == 0 && canClose(at: pos + 1) {
                        return pos
                    }
                }
                if !nextIsWhitespace && canOpenByBoundary {
                    if remaining >= 3 {
                        openBold += 1
                        openItalic += 1
                    } else if remaining == 2 {
                        openBold += 1
                    } else if remaining == 1 {
                        openItalic += 1
                    }
                }
                idx += run
                continue
            }
            idx += 1
        }
        return nil
    }

    private static func findInlineMathClose(_ ns: NSString, from start: Int, limit: Int) -> Int? {
        let contentStart = start + 1
        guard contentStart < limit else { return nil }
        let first = ns.character(at: contentStart)
        if first == 0x20 || first == 0x09 || first == 0x0A || first == 0x0D || first == 0x24 {
            return nil
        }
        let effectiveLimit = min(limit, contentStart + maxInlineScanDistance)
        var idx = contentStart
        while idx < effectiveLimit {
            let c = ns.character(at: idx)
            if c == 0x0A || c == 0x0D { return nil }
            if c == 0x5C {
                idx += 2
                continue
            }
            if c == 0x24 {
                if idx + 1 < limit && ns.character(at: idx + 1) == 0x24 {
                    return nil
                }
                let prev = ns.character(at: idx - 1)
                if prev == 0x20 || prev == 0x09 {
                    idx += 1
                    continue
                }
                return idx > contentStart ? idx : nil
            }
            idx += 1
        }
        return nil
    }

    private static func matchInlineMath(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        guard let closePos = findInlineMathClose(ns, from: start, limit: limit) else {
            return nil
        }
        let fullRange = NSRange(location: baseOffset + start, length: (closePos + 1) - start)
        let openRange = NSRange(location: baseOffset + start, length: 1)
        let contentRange = NSRange(location: baseOffset + start + 1, length: closePos - (start + 1))
        let closeRange = NSRange(location: baseOffset + closePos, length: 1)
        return (.inlineMath(fullRange: fullRange, openMarker: openRange, contentRange: contentRange, closeMarker: closeRange), closePos + 1)
    }

    private static func matchHighlight(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        var openLen = 2
        var color: HighlightColor = .defaultYellow

        let afterEq = start + 2
        if afterEq < limit {
            for entry in highlightEmojiPrefixes {
                let emojiLen = (entry.emoji as NSString).length
                if afterEq + emojiLen <= limit,
                   ns.substring(with: NSRange(location: afterEq, length: emojiLen)) == entry.emoji {
                    openLen = 2 + emojiLen
                    color = entry.color
                    break
                }
            }
        }

        let contentStart = start + openLen
        guard contentStart < limit,
              let closePos = findClosingPair(ns, char: 0x3D, from: contentStart, limit: limit),
              closePos > contentStart else {
            return nil
        }

        let fullRange = NSRange(location: baseOffset + start, length: (closePos + 2) - start)
        let openRange = NSRange(location: baseOffset + start, length: openLen)
        let contentRange = NSRange(location: baseOffset + contentStart, length: closePos - contentStart)
        let closeRange = NSRange(location: baseOffset + closePos, length: 2)
        return (.highlight(fullRange: fullRange, openMarker: openRange, contentRange: contentRange, closeMarker: closeRange, color: color), closePos + 2)
    }

    private static func matchWikilink(
        _ ns: NSString,
        from start: Int,
        limit: Int,
        baseOffset: Int,
        isEmbed: Bool
    ) -> (token: InlineToken, nextIndex: Int)? {
        let prefixLen = isEmbed ? 3 : 2
        let innerStart = start + prefixLen
        guard innerStart < limit else { return nil }

        var idx = innerStart
        var closePos: Int?
        var pipePos: Int?

        while idx + 1 < limit {
            let c = ns.character(at: idx)
            if c == 0x0A || c == 0x0D || c == 0x5B { return nil }
            if c == 0x7C && pipePos == nil {
                pipePos = idx
            }
            if c == 0x5D && ns.character(at: idx + 1) == 0x5D {
                closePos = idx
                break
            }
            idx += 1
        }

        guard let endBrackets = closePos, endBrackets > innerStart else { return nil }

        let fullRange = NSRange(location: baseOffset + start, length: (endBrackets + 2) - start)
        let closeMarker = NSRange(location: baseOffset + endBrackets, length: 2)

        if let pipe = pipePos {
            guard pipe > innerStart else { return nil }
            let target = ns.substring(with: NSRange(location: innerStart, length: pipe - innerStart)).trimmingCharacters(in: .whitespaces)
            guard !target.isEmpty else { return nil }
            let openMarker = NSRange(location: baseOffset + start, length: (pipe + 1) - start)
            let displayRange = NSRange(location: baseOffset + pipe + 1, length: endBrackets - (pipe + 1))
            guard displayRange.length > 0 else { return nil }
            return (.wikilink(fullRange: fullRange, openMarker: openMarker, displayRange: displayRange, closeMarker: closeMarker, target: target, isEmbed: isEmbed), endBrackets + 2)
        } else {
            let target = ns.substring(with: NSRange(location: innerStart, length: endBrackets - innerStart)).trimmingCharacters(in: .whitespaces)
            guard !target.isEmpty else { return nil }
            let openMarker = NSRange(location: baseOffset + start, length: prefixLen)
            let displayRange = NSRange(location: baseOffset + innerStart, length: endBrackets - innerStart)
            return (.wikilink(fullRange: fullRange, openMarker: openMarker, displayRange: displayRange, closeMarker: closeMarker, target: target, isEmbed: isEmbed), endBrackets + 2)
        }
    }

    private static func matchFootnoteRef(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        guard start + 3 < limit, ns.character(at: start + 1) == 0x5E else { return nil } // '^'
        var idx = start + 2
        while idx < limit {
            let c = ns.character(at: idx)
            if c == 0x5D { break }
            if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x5B { return nil }
            idx += 1
        }
        guard idx > start + 2, idx < limit, ns.character(at: idx) == 0x5D else { return nil }

        let fullRange = NSRange(location: baseOffset + start, length: (idx + 1) - start)
        let openMarker = NSRange(location: baseOffset + start, length: 2)
        let labelRange = NSRange(location: baseOffset + start + 2, length: idx - (start + 2))
        let closeMarker = NSRange(location: baseOffset + idx, length: 1)
        return (.footnoteRef(fullRange: fullRange, openMarker: openMarker, labelRange: labelRange, closeMarker: closeMarker), idx + 1)
    }

    private static func matchLink(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        let labelLimit = min(limit, start + 1 + maxInlineScanDistance)
        var closeBracket: Int?
        var idx = start + 1
        while idx < labelLimit {
            let c = ns.character(at: idx)
            if c == 0x5C {
                idx += 2
                continue
            }
            if c == 0x5B { return nil }
            if c == 0x5D {
                closeBracket = idx
                break
            }
            idx += 1
        }
        guard let rb = closeBracket, rb + 1 < limit, ns.character(at: rb + 1) == 0x28 else {
            return nil
        }

        let urlStart = rb + 2
        guard urlStart < limit else { return nil }
        let urlLimit = min(limit, urlStart + 2048)

        var closeParen: Int?
        let isAngleURL = ns.character(at: urlStart) == 0x3C // '<'
        if isAngleURL {
            idx = urlStart + 1
            while idx < urlLimit {
                let c = ns.character(at: idx)
                if c == 0x0A || c == 0x0D { return nil }
                if c == 0x3E { // '>'
                    var afterAngle = idx + 1
                    while afterAngle < limit && (ns.character(at: afterAngle) == 0x20 || ns.character(at: afterAngle) == 0x09) {
                        afterAngle += 1
                    }
                    if afterAngle < limit && ns.character(at: afterAngle) == 0x29 {
                        closeParen = afterAngle
                        break
                    }
                    return nil
                }
                idx += 1
            }
        } else {
            var depth = 1
            idx = urlStart
            while idx < urlLimit {
                let c = ns.character(at: idx)
                if c == 0x5C {
                    idx += 2
                    continue
                }
                if c == 0x28 { depth += 1 }
                else if c == 0x29 {
                    depth -= 1
                    if depth == 0 {
                        closeParen = idx
                        break
                    }
                }
                idx += 1
            }
        }
        guard let rp = closeParen else { return nil }

        let rawURL = ns.substring(with: NSRange(location: urlStart, length: rp - urlStart)).trimmingCharacters(in: .whitespaces)
        let urlString: String
        if isAngleURL, rawURL.hasPrefix("<"), rawURL.hasSuffix(">"), rawURL.count >= 2 {
            urlString = String(rawURL.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        } else {
            urlString = rawURL
        }
        guard !urlString.isEmpty else { return nil }

        let fullRange = NSRange(location: baseOffset + start, length: (rp + 1) - start)
        let openMarker = NSRange(location: baseOffset + start, length: 1)
        let labelRange = NSRange(location: baseOffset + start + 1, length: rb - (start + 1))
        let closeMarker = NSRange(location: baseOffset + rb, length: (rp + 1) - rb)
        return (.link(fullRange: fullRange, openMarker: openMarker, labelRange: labelRange, closeMarker: closeMarker, urlString: urlString), rp + 1)
    }

    private static func matchTimestamp(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        let maxLen = min(10, limit - start) // Longest valid token is [HH:MM:SS]
        var closeBracket: Int?
        for offset in 1..<maxLen {
            let c = ns.character(at: start + offset)
            if c == 0x5D {
                closeBracket = start + offset
                break
            }
            if c == 0x5B || c == 0x0A || c == 0x0D {
                return nil
            }
        }
        guard let rb = closeBracket else { return nil }
        let tokenRange = NSRange(location: start, length: (rb + 1) - start)
        let tokenText = ns.substring(with: tokenRange)
        guard let seconds = MarkdownSummaryRenderer.parseTimestampSeconds(tokenText) else {
            return nil
        }
        let fullRange = NSRange(location: baseOffset + start, length: tokenRange.length)
        return (.timestamp(fullRange: fullRange, seconds: seconds), rb + 1)
    }

    private static func matchTag(_ ns: NSString, from start: Int, limit: Int, baseOffset: Int) -> (token: InlineToken, nextIndex: Int)? {
        guard start + 1 < limit else { return nil }
        let afterHashRange = NSRange(location: start + 1, length: limit - (start + 1))
        let suffix = ns.substring(with: afterHashRange)

        var collected = ""
        var utf16Len = 0

        for scalar in suffix.unicodeScalars {
            guard isTagChar(scalar) else { break }
            if collected.isEmpty && scalar == "/" { return nil }
            collected.unicodeScalars.append(scalar)
            utf16Len += scalar.utf16.count
        }

        // Trim trailing '/' so `#tag/` doesn't swallow punctuation slash
        while collected.hasSuffix("/") {
            collected.removeLast()
            utf16Len -= 1
        }

        let hasNonDigit = collected.unicodeScalars.contains { $0.value < 0x30 || $0.value > 0x39 }
        guard !collected.isEmpty, hasNonDigit else { return nil }
        let fullRange = NSRange(location: baseOffset + start, length: 1 + utf16Len)
        return (.tag(fullRange: fullRange, name: collected), start + 1 + utf16Len)
    }

    // MARK: - Edit Transformations

    static func handleReturn(in text: String, selectedRange: NSRange) -> EditResult? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        guard selectedRange.location >= 0 && selectedRange.location <= ns.length else { return nil }

        let lineFullRange = ns.lineRange(for: NSRange(location: selectedRange.location, length: 0))
        let lineRange = strippingLineEnding(ns, fullLineRange: lineFullRange)
        let doc = parse(text: text)
        guard let parsedLine = doc.lines.first(where: { $0.lineRange == lineRange }) else { return nil }
        let block = parsedLine.blockKind

        let nl = preferredLineEnding(in: ns, near: selectedRange.location)
        switch block {
        case let .checklist(_, markerRange, _, _, _, contentRange):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let trimmedBody = ns.substring(with: contentRange).trimmingCharacters(in: .whitespaces)
            if trimmedBody.isEmpty {
                return EditResult(
                    replaceRange: markerRange,
                    replacement: "",
                    newSelection: NSRange(location: markerRange.location, length: 0)
                )
            }
            let prefix = ns.substring(with: markerRange)
            let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
            let bulletChar = prefix.dropFirst(indent.count).first ?? "-"
            let insertion = "\(nl)\(indent)\(bulletChar) [ ] "
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        case let .unorderedList(_, markerRange, contentRange):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let trimmedBody = ns.substring(with: contentRange).trimmingCharacters(in: .whitespaces)
            if trimmedBody.isEmpty {
                return EditResult(
                    replaceRange: markerRange,
                    replacement: "",
                    newSelection: NSRange(location: markerRange.location, length: 0)
                )
            }
            let prefix = ns.substring(with: markerRange)
            let insertion = "\(nl)\(prefix)"
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        case let .orderedList(_, number, delimiter, markerRange, contentRange):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let trimmedBody = ns.substring(with: contentRange).trimmingCharacters(in: .whitespaces)
            if trimmedBody.isEmpty {
                return EditResult(
                    replaceRange: markerRange,
                    replacement: "",
                    newSelection: NSRange(location: markerRange.location, length: 0)
                )
            }
            let prefix = ns.substring(with: markerRange)
            let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
            let insertion = "\(nl)\(indent)\(number + 1)\(delimiter) "
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        case let .calloutHeader(_, _, markerRange, badgeRange, _, _, _):
            if selectedRange.location < NSMaxRange(badgeRange) { return nil }
            let prefix = ns.substring(with: markerRange)
            let insertion = "\(nl)\(prefix)"
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        case let .calloutBody(_, markerRange, contentRange, _),
             let .blockquote(markerRange, contentRange, _):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let body = ns.substring(with: contentRange).trimmingCharacters(in: .whitespaces)
            if body.isEmpty {
                return EditResult(
                    replaceRange: markerRange,
                    replacement: "",
                    newSelection: NSRange(location: markerRange.location, length: 0)
                )
            }
            let prefix = ns.substring(with: markerRange)
            let insertion = "\(nl)\(prefix)"
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        default:
            return nil
        }
    }

    static func handleShiftReturn(in text: String, selectedRange: NSRange) -> EditResult? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        guard selectedRange.location >= 0 && selectedRange.location <= ns.length else { return nil }

        let lineFullRange = ns.lineRange(for: NSRange(location: selectedRange.location, length: 0))
        let lineRange = strippingLineEnding(ns, fullLineRange: lineFullRange)
        let doc = parse(text: text)
        guard let parsedLine = doc.lines.first(where: { $0.lineRange == lineRange }) else { return nil }
        let block = parsedLine.blockKind

        let nl = preferredLineEnding(in: ns, near: selectedRange.location)
        switch block {
        case let .checklist(_, markerRange, _, _, _, _),
             let .unorderedList(_, markerRange, _),
             let .orderedList(_, _, _, markerRange, _):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let prefix = ns.substring(with: markerRange)
            let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
            let insertion = "\(nl)\(indent)  "
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        case let .calloutBody(_, markerRange, _, _),
             let .blockquote(markerRange, _, _):
            if selectedRange.location < NSMaxRange(markerRange) { return nil }
            let prefix = ns.substring(with: markerRange)
            let insertion = "\(nl)\(prefix)"
            return EditResult(
                replaceRange: selectedRange,
                replacement: insertion,
                newSelection: NSRange(location: selectedRange.location + (insertion as NSString).length, length: 0)
            )

        default:
            return nil
        }
    }

    static func handleTab(in text: String, selectedRange: NSRange, isShift: Bool) -> EditResult? {
        let ns = text as NSString
        guard selectedRange.location >= 0 && NSMaxRange(selectedRange) <= ns.length else { return nil }

        // Table cell navigation takes precedence when caret/selection lies inside a pipe table.
        let doc = parse(text: text)
        if let tableResult = handleTableTab(ns: ns, doc: doc, selectedRange: selectedRange, isShift: isShift) {
            return tableResult
        }

        let touchedRange = lineSpanRange(in: ns, for: selectedRange)
        let lines = splitLineRanges(in: ns, within: touchedRange)
        guard !lines.isEmpty else { return nil }

        let isMultiLine = lines.count > 1
        let anyStructured = lines.contains { range in
            let kind = parseBlockKind(lineString: ns.substring(with: range), lineRange: range)
            switch kind {
            case .checklist, .unorderedList, .orderedList, .blockquote, .calloutHeader, .calloutBody:
                return true
            default:
                return false
            }
        }
        let anyIndented = lines.contains { range in
            range.length > 0 && (ns.character(at: range.location) == 0x20 || ns.character(at: range.location) == 0x09)
        }

        if isShift {
            guard anyStructured || isMultiLine || anyIndented else { return nil }
        } else {
            guard anyStructured || isMultiLine else { return nil }
        }

        let originalBlock = ns.substring(with: touchedRange)
        let slices = collectLineSlices(in: ns, within: touchedRange)
        var outChunks: [String] = []
        outChunks.reserveCapacity(slices.count)

        var firstLineDelta = 0
        var totalDelta = 0

        for (index, slice) in slices.enumerated() {
            let rawLine = slice.content
            if isShift {
                if rawLine.hasPrefix("  ") {
                    outChunks.append(String(rawLine.dropFirst(2)) + slice.lineEnding)
                    if index == 0 { firstLineDelta = -2 }
                    totalDelta -= 2
                } else if rawLine.hasPrefix(" ") || rawLine.hasPrefix("\t") {
                    outChunks.append(String(rawLine.dropFirst(1)) + slice.lineEnding)
                    if index == 0 { firstLineDelta = -1 }
                    totalDelta -= 1
                } else {
                    outChunks.append(rawLine + slice.lineEnding)
                }
            } else {
                outChunks.append("  " + rawLine + slice.lineEnding)
                if index == 0 { firstLineDelta = 2 }
                totalDelta += 2
            }
        }

        let replacement = outChunks.joined()
        if replacement == originalBlock {
            return nil
        }

        let newLoc = max(touchedRange.location, selectedRange.location + firstLineDelta)
        let actualFirstShift = newLoc - selectedRange.location
        let newLen = max(0, selectedRange.length + totalDelta - actualFirstShift)
        let replacementLen = (replacement as NSString).length
        let clampedLoc = min(newLoc, touchedRange.location + replacementLen)
        let clampedLen = min(newLen, max(0, touchedRange.location + replacementLen - clampedLoc))

        return EditResult(
            replaceRange: touchedRange,
            replacement: replacement,
            newSelection: NSRange(location: clampedLoc, length: clampedLen)
        )
    }

    private static func handleTableTab(
        ns: NSString,
        doc: ParsedDocument,
        selectedRange: NSRange,
        isShift: Bool
    ) -> EditResult? {
        let caret = selectedRange.location
        guard let table = doc.tableBlocks.first(where: {
            caret >= $0.lineRange.location && caret <= NSMaxRange($0.lineRange)
        }) else {
            return nil
        }

        var cellNavList: [NSRange] = []
        var activeLineCells: [NSRange] = []
        for parsedLine in doc.lines {
            guard parsedLine.lineRange.location >= table.lineRange.location &&
                  NSMaxRange(parsedLine.lineRange) <= NSMaxRange(table.lineRange) else { continue }
            switch parsedLine.blockKind {
            case let .tableHeader(cells),
                 let .tableRow(cells, _):
                cellNavList.append(contentsOf: cells)
                if caret >= parsedLine.lineRange.location && caret <= NSMaxRange(parsedLine.lineRange) {
                    activeLineCells = cells
                }
            default:
                continue
            }
        }
        guard !cellNavList.isEmpty else { return nil }

        // Locate current cell index by exact containment first, then by nearest cell on the active row.
        var currentIndex: Int?
        for (idx, cell) in cellNavList.enumerated() {
            if caret >= cell.location && caret <= NSMaxRange(cell) {
                currentIndex = idx
                break
            }
        }
        if currentIndex == nil, !activeLineCells.isEmpty {
            let lineCellMatch = activeLineCells.enumerated().min { lhs, rhs in
                let d1 = min(abs(caret - lhs.element.location), abs(caret - NSMaxRange(lhs.element)))
                let d2 = min(abs(caret - rhs.element.location), abs(caret - NSMaxRange(rhs.element)))
                return d1 < d2
            }?.element
            if let match = lineCellMatch {
                currentIndex = cellNavList.firstIndex(of: match)
            }
        }

        guard let curIdx = currentIndex else {
            // Caret is on separator line — jump to first data cell (or last header cell on Shift-Tab).
            let lastHeaderIdx = max(0, min(table.columnCount - 1, cellNavList.count - 1))
            let fallback = cellNavList.last ?? cellNavList[0]
            let target = isShift
                ? cellNavList[lastHeaderIdx]
                : (cellNavList.count > table.columnCount ? cellNavList[table.columnCount] : fallback)
            return EditResult(replaceRange: NSRange(location: caret, length: 0), replacement: "", newSelection: target)
        }

        if isShift {
            let target = curIdx > 0 ? cellNavList[curIdx - 1] : cellNavList[0]
            return EditResult(replaceRange: NSRange(location: caret, length: 0), replacement: "", newSelection: target)
        } else {
            if curIdx + 1 < cellNavList.count {
                let target = cellNavList[curIdx + 1]
                return EditResult(replaceRange: NSRange(location: caret, length: 0), replacement: "", newSelection: target)
            }
            // Last cell of last row: append a new empty row and move caret into its first cell.
            let cols = max(1, table.columnCount)
            let newRow = "|" + Array(repeating: "   ", count: cols).joined(separator: "|") + "|"
            let insertLoc = NSMaxRange(table.lineRange)
            let nl = preferredLineEnding(in: ns, near: table.lineRange.location)
            let insertion = nl + newRow
            return EditResult(
                replaceRange: NSRange(location: insertLoc, length: 0),
                replacement: insertion,
                newSelection: NSRange(location: insertLoc + (nl as NSString).length + 2, length: 0) // "<nl>| " -> inside first cell
            )
        }
    }

    static func toggleInlineWrap(in text: String, selectedRange: NSRange, open: String, close: String) -> EditResult {
        let ns = text as NSString
        let openLen = (open as NSString).length
        let closeLen = (close as NSString).length
        let selStart = max(0, min(selectedRange.location, ns.length))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), ns.length))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)

        let isSingleEmphasisDelim = (open == close) && (open == "*" || open == "_")

        if selStart >= openLen && selEnd + closeLen <= ns.length {
            let before = ns.substring(with: NSRange(location: selStart - openLen, length: openLen))
            let after = ns.substring(with: NSRange(location: selEnd, length: closeLen))
            if before == open && after == close {
                let shouldUnwrap: Bool
                if isSingleEmphasisDelim, let unit = open.utf16.first {
                    var beforeCount = 0
                    var pos = selStart - 1
                    while pos >= 0 && ns.character(at: pos) == unit {
                        beforeCount += 1
                        if pos == 0 { break }
                        pos -= 1
                    }
                    var afterCount = 0
                    var aPos = selEnd
                    while aPos < ns.length && ns.character(at: aPos) == unit {
                        afterCount += 1
                        aPos += 1
                    }
                    shouldUnwrap = (beforeCount % 2 == 1) && (afterCount % 2 == 1)
                } else {
                    shouldUnwrap = true
                }
                if shouldUnwrap {
                    let inner = ns.substring(with: safeSel)
                    return EditResult(
                        replaceRange: NSRange(location: selStart - openLen, length: openLen + safeSel.length + closeLen),
                        replacement: inner,
                        newSelection: NSRange(location: selStart - openLen, length: safeSel.length)
                    )
                }
            }
        }

        if safeSel.length >= openLen + closeLen {
            let selected = ns.substring(with: safeSel)
            if selected.hasPrefix(open) && selected.hasSuffix(close) {
                let shouldUnwrap: Bool
                if isSingleEmphasisDelim, let unit = open.utf16.first {
                    let selNS = selected as NSString
                    var leadCount = 0
                    while leadCount < selNS.length && selNS.character(at: leadCount) == unit {
                        leadCount += 1
                    }
                    var trailCount = 0
                    while trailCount < selNS.length - leadCount && selNS.character(at: selNS.length - 1 - trailCount) == unit {
                        trailCount += 1
                    }
                    shouldUnwrap = (leadCount % 2 == 1) && (trailCount % 2 == 1)
                } else {
                    shouldUnwrap = true
                }
                if shouldUnwrap {
                    let innerRange = NSRange(location: safeSel.location + openLen, length: safeSel.length - openLen - closeLen)
                    let inner = ns.substring(with: innerRange)
                    return EditResult(
                        replaceRange: safeSel,
                        replacement: inner,
                        newSelection: NSRange(location: safeSel.location, length: innerRange.length)
                    )
                }
            }
        }

        let selected = ns.substring(with: safeSel)
        let replacement = open + selected + close
        return EditResult(
            replaceRange: safeSel,
            replacement: replacement,
            newSelection: NSRange(location: safeSel.location + openLen, length: safeSel.length)
        )
    }

    static func insertLink(in text: String, selectedRange: NSRange) -> EditResult {
        let ns = text as NSString
        let selStart = max(0, min(selectedRange.location, ns.length))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), ns.length))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)
        let selected = ns.substring(with: safeSel)

        if selected.hasPrefix("http://") || selected.hasPrefix("https://") {
            let replacement = "[](\(selected))"
            return EditResult(
                replaceRange: safeSel,
                replacement: replacement,
                newSelection: NSRange(location: safeSel.location + 1, length: 0)
            )
        } else if safeSel.length > 0 {
            let replacement = "[\(selected)](url)"
            let urlLoc = safeSel.location + 1 + safeSel.length + 2
            return EditResult(
                replaceRange: safeSel,
                replacement: replacement,
                newSelection: NSRange(location: urlLoc, length: 3)
            )
        } else {
            return EditResult(
                replaceRange: safeSel,
                replacement: "[](url)",
                newSelection: NSRange(location: safeSel.location + 1, length: 0)
            )
        }
    }

    static func toggleCheckboxLines(in text: String, selectedRange: NSRange) -> EditResult {
        let ns = text as NSString
        let touchedRange = lineSpanRange(in: ns, for: selectedRange)
        let slices = collectLineSlices(in: ns, within: touchedRange)

        var transformed: [String] = []
        transformed.reserveCapacity(slices.count)

        for slice in slices {
            let rawLine = slice.content
            let r = NSRange(location: 0, length: (rawLine as NSString).length)
            let kind = parseBlockKind(lineString: rawLine, lineRange: r)
            let lineNS = rawLine as NSString
            let updatedLine: String
            switch kind {
            case let .checklist(_, _, checkboxRange, _, isChecked, _):
                let nextState = isChecked ? "[ ]" : "[x]"
                updatedLine = lineNS.replacingCharacters(in: checkboxRange, with: nextState)
            case let .unorderedList(_, markerRange, contentRange):
                let prefix = lineNS.substring(with: markerRange)
                let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
                let bullet = prefix.dropFirst(indent.count).first ?? "-"
                let content = lineNS.substring(with: contentRange)
                updatedLine = "\(indent)\(bullet) [ ] \(content)"
            case let .orderedList(_, _, _, markerRange, contentRange):
                let prefix = lineNS.substring(with: markerRange)
                let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
                let content = lineNS.substring(with: contentRange)
                updatedLine = "\(indent)- [ ] \(content)"
            default:
                let indent = String(rawLine.prefix(while: { $0 == " " || $0 == "\t" }))
                let content = String(rawLine.dropFirst(indent.count))
                updatedLine = "\(indent)- [ ] \(content)"
            }
            transformed.append(updatedLine + slice.lineEnding)
        }

        let replacement = transformed.joined()
        let replacementLen = (replacement as NSString).length
        let newSelection: NSRange
        if selectedRange.length == 0 {
            let delta = replacementLen - touchedRange.length
            newSelection = NSRange(location: max(touchedRange.location, selectedRange.location + delta), length: 0)
        } else {
            newSelection = NSRange(location: touchedRange.location, length: replacementLen)
        }
        return EditResult(replaceRange: touchedRange, replacement: replacement, newSelection: newSelection)
    }

    static func toggleCheckbox(at checkboxRange: NSRange, in text: String) -> EditResult? {
        let ns = text as NSString
        guard checkboxRange.location >= 0, NSMaxRange(checkboxRange) <= ns.length, checkboxRange.length == 3 else {
            return nil
        }
        let current = ns.substring(with: checkboxRange)
        switch current {
        case "[ ]", "[?]", "[>]", "[!]":
            return EditResult(
                replaceRange: checkboxRange,
                replacement: "[x]",
                newSelection: NSRange(location: checkboxRange.location, length: 0)
            )
        case "[x]", "[X]", "[-]":
            return EditResult(
                replaceRange: checkboxRange,
                replacement: "[ ]",
                newSelection: NSRange(location: checkboxRange.location, length: 0)
            )
        default:
            return nil
        }
    }

    static func toggleCalloutFold(at headerLineRange: NSRange, in text: String) -> EditResult? {
        let ns = text as NSString
        guard headerLineRange.location >= 0, NSMaxRange(headerLineRange) <= ns.length else { return nil }
        let lineString = ns.substring(with: headerLineRange)
        let block = parseBlockKind(lineString: lineString, lineRange: headerLineRange)
        guard case let .calloutHeader(_, foldState, _, badgeRange, foldMarkerRange, _, _) = block else {
            return nil
        }
        switch foldState {
        case .expanded:
            guard let fm = foldMarkerRange else { return nil }
            return EditResult(replaceRange: fm, replacement: "-", newSelection: NSRange(location: fm.location, length: 0))
        case .collapsed:
            guard let fm = foldMarkerRange else { return nil }
            return EditResult(replaceRange: fm, replacement: "+", newSelection: NSRange(location: fm.location, length: 0))
        case .none:
            let insertLoc = NSMaxRange(badgeRange)
            return EditResult(
                replaceRange: NSRange(location: insertLoc, length: 0),
                replacement: "-",
                newSelection: NSRange(location: insertLoc, length: 0)
            )
        }
    }

    static func changeCalloutType(in text: String, headerLineRange: NSRange, newType: String) -> EditResult? {
        let ns = text as NSString
        guard headerLineRange.location >= 0, NSMaxRange(headerLineRange) <= ns.length else { return nil }
        let trimmedType = newType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmedType.isEmpty else { return nil }

        let lineString = ns.substring(with: headerLineRange)
        let block = parseBlockKind(lineString: lineString, lineRange: headerLineRange)
        guard case let .calloutHeader(_, _, _, badgeRange, foldMarkerRange, _, _) = block else {
            return nil
        }

        // `[!<type>]` ends before `]` (and before fold marker `+`/`-` if present).
        let foldLen = foldMarkerRange?.length ?? 0
        let typeStart = badgeRange.location + 2 // skip "[!"
        let typeEnd = NSMaxRange(badgeRange) - foldLen - 1 // before "]"
        guard typeEnd >= typeStart else { return nil }

        let typeRange = NSRange(location: typeStart, length: typeEnd - typeStart)
        let newLen = (trimmedType as NSString).length
        return EditResult(
            replaceRange: typeRange,
            replacement: trimmedType,
            newSelection: NSRange(location: typeStart + newLen, length: 0)
        )
    }

    static func wrapSelectionOnDelimiter(in text: String, selectedRange: NSRange, typed: String) -> EditResult? {
        guard selectedRange.length > 0 else { return nil }
        let pair: (String, String)?
        switch typed {
        case "*": pair = ("*", "*")
        case "_": pair = ("_", "_")
        case "`": pair = ("`", "`")
        case "~": pair = ("~", "~")
        case "=": pair = ("=", "=")
        case "[": pair = ("[", "]")
        case "(": pair = ("(", ")")
        case "{": pair = ("{", "}")
        case "\"": pair = ("\"", "\"")
        case "$": pair = ("$", "$")
        default: pair = nil
        }
        guard let (open, close) = pair else { return nil }
        let ns = text as NSString
        guard selectedRange.location >= 0 && NSMaxRange(selectedRange) <= ns.length else { return nil }
        let inner = ns.substring(with: selectedRange)
        let replacement = open + inner + close
        return EditResult(
            replaceRange: selectedRange,
            replacement: replacement,
            newSelection: NSRange(location: selectedRange.location + (open as NSString).length, length: selectedRange.length)
        )
    }

    static func autoPairOnTypedChar(in text: String, selectedRange: NSRange, typed: String) -> EditResult? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        let loc = selectedRange.location
        guard loc >= 0 && loc <= ns.length else { return nil }

        // Triple backtick at start of line -> fenced code block
        if typed == "`" {
            let lineFull = ns.lineRange(for: NSRange(location: loc, length: 0))
            let beforeCaret = ns.substring(with: NSRange(location: lineFull.location, length: loc - lineFull.location))
            if beforeCaret.hasSuffix("``") && beforeCaret.dropLast(2).allSatisfy({ $0 == " " || $0 == "\t" }) {
                let replaceStart = loc - 2
                // Consume a matching auto-paired trailing backtick right after caret if present.
                let trailingTickLen = (loc < ns.length && ns.character(at: loc) == 0x60) ? 1 : 0
                let replaceRange = NSRange(location: replaceStart, length: 2 + trailingTickLen)
                let replacement = "```\n\n```"
                return EditResult(
                    replaceRange: replaceRange,
                    replacement: replacement,
                    newSelection: NSRange(location: replaceStart + 4, length: 0)
                )
            }
        }

        // Smart overtype when next character already matches closing delimiter
        let overtypeChars: Set<String> = ["]", ")", "}", "\"", "`", "$"]
        if overtypeChars.contains(typed), loc < ns.length {
            let nextChar = ns.substring(with: NSRange(location: loc, length: 1))
            if nextChar == typed {
                return EditResult(
                    replaceRange: NSRange(location: loc, length: 0),
                    replacement: "",
                    newSelection: NSRange(location: loc + 1, length: 0)
                )
            }
        }

        switch typed {
        case "[":
            return EditResult(replaceRange: selectedRange, replacement: "[]", newSelection: NSRange(location: loc + 1, length: 0))
        case "(":
            return EditResult(replaceRange: selectedRange, replacement: "()", newSelection: NSRange(location: loc + 1, length: 0))
        case "{":
            return EditResult(replaceRange: selectedRange, replacement: "{}", newSelection: NSRange(location: loc + 1, length: 0))
        case "\"":
            if loc > 0 && isWordChar(ns.character(at: loc - 1)) {
                return nil
            }
            return EditResult(replaceRange: selectedRange, replacement: "\"\"", newSelection: NSRange(location: loc + 1, length: 0))
        case "`":
            return EditResult(replaceRange: selectedRange, replacement: "``", newSelection: NSRange(location: loc + 1, length: 0))
        case "$":
            if loc > 0 && ns.character(at: loc - 1) == 0x24 {
                return nil
            }
            return EditResult(replaceRange: selectedRange, replacement: "$$", newSelection: NSRange(location: loc + 1, length: 0))
        default:
            return nil
        }
    }

    static func smartBackspace(in text: String, selectedRange: NSRange) -> EditResult? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        let loc = selectedRange.location
        guard loc >= 1 && loc <= ns.length else { return nil }

        // Check double-character delimiter pairs first: **, ~~, ==
        if loc >= 2 && loc + 2 <= ns.length {
            let before2 = ns.substring(with: NSRange(location: loc - 2, length: 2))
            let after2 = ns.substring(with: NSRange(location: loc, length: 2))
            if (before2 == "**" && after2 == "**")
                || (before2 == "~~" && after2 == "~~")
                || (before2 == "==" && after2 == "==") {
                return EditResult(
                    replaceRange: NSRange(location: loc - 2, length: 4),
                    replacement: "",
                    newSelection: NSRange(location: loc - 2, length: 0)
                )
            }
        }

        // Single-character empty pairs: (), [], {}, "", ``, $$
        if loc + 1 <= ns.length {
            let before = ns.character(at: loc - 1)
            let after = ns.character(at: loc)
            let isPair = (before == 0x28 && after == 0x29) // ()
                || (before == 0x5B && after == 0x5D)       // []
                || (before == 0x7B && after == 0x7D)       // {}
                || (before == 0x22 && after == 0x22)       // ""
                || (before == 0x60 && after == 0x60)       // ``
                || (before == 0x24 && after == 0x24)       // $$
            if isPair {
                return EditResult(
                    replaceRange: NSRange(location: loc - 1, length: 2),
                    replacement: "",
                    newSelection: NSRange(location: loc - 1, length: 0)
                )
            }
        }

        return nil
    }

    static func smartPasteURL(in text: String, selectedRange: NSRange, pastedText: String) -> EditResult? {
        guard selectedRange.length > 0 else { return nil }
        let ns = text as NSString
        guard selectedRange.location >= 0 && NSMaxRange(selectedRange) <= ns.length else { return nil }

        let trimmedURL = pastedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isWebURL(trimmedURL) else { return nil }

        let selected = ns.substring(with: selectedRange)
        if selected.contains("\n") || selected.contains("\r") || isWebURL(selected.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return nil
        }

        let formattedURL = trimmedURL.contains(" ") ? "<\(trimmedURL)>" : trimmedURL
        let replacement = "[\(selected)](\(formattedURL))"
        let replacementLen = (replacement as NSString).length
        return EditResult(
            replaceRange: selectedRange,
            replacement: replacement,
            newSelection: NSRange(location: selectedRange.location + replacementLen, length: 0)
        )
    }

    private static func isWebURL(_ candidate: String) -> Bool {
        let lower = candidate.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        guard !candidate.contains("\n"), !candidate.contains("\r") else { return false }
        let encoded = candidate.replacingOccurrences(of: " ", with: "%20")
        guard let url = URL(string: encoded),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return false
        }
        return true
    }

    static func deleteCurrentLines(in text: String, selectedRange: NSRange) -> EditResult {
        let ns = text as NSString
        guard ns.length > 0 else {
            return EditResult(
                replaceRange: NSRange(location: 0, length: 0),
                replacement: "",
                newSelection: NSRange(location: 0, length: 0)
            )
        }

        var deleteRange = lineSpanRange(in: ns, for: selectedRange)
        let endsWithLineBreak = deleteRange.length > 0 && {
            let last = ns.character(at: NSMaxRange(deleteRange) - 1)
            return last == 0x0A || last == 0x0D
        }()
        // If deleting final line without trailing line break and a preceding line break exists, remove it too (\r\n, \n, or \r).
        if NSMaxRange(deleteRange) == ns.length,
           deleteRange.location > 0,
           !endsWithLineBreak {
            let prev = ns.character(at: deleteRange.location - 1)
            if prev == 0x0A {
                let extra = (deleteRange.location >= 2 && ns.character(at: deleteRange.location - 2) == 0x0D) ? 2 : 1
                deleteRange = NSRange(location: deleteRange.location - extra, length: deleteRange.length + extra)
            } else if prev == 0x0D {
                deleteRange = NSRange(location: deleteRange.location - 1, length: deleteRange.length + 1)
            }
        }

        let nextCaret = min(deleteRange.location, max(0, ns.length - deleteRange.length))
        return EditResult(
            replaceRange: deleteRange,
            replacement: "",
            newSelection: NSRange(location: nextCaret, length: 0)
        )
    }

    static func moveLines(in text: String, selectedRange: NSRange, up: Bool) -> EditResult? {
        let ns = text as NSString
        guard ns.length > 0 else { return nil }

        let blockFullRange = lineSpanRange(in: ns, for: selectedRange)
        let selOffsetInBlock = max(0, selectedRange.location - blockFullRange.location)
        let selLen = max(0, min(selectedRange.length, NSMaxRange(blockFullRange) - (blockFullRange.location + selOffsetInBlock)))

        if up {
            guard blockFullRange.location > 0 else { return nil }
            let prevLineFull = ns.lineRange(for: NSRange(location: blockFullRange.location - 1, length: 0))
            let prevParts = lineContentAndEnding(in: ns, fullLineRange: prevLineFull)
            let blockParts = lineContentAndEnding(in: ns, fullLineRange: blockFullRange)

            let sepAfterBlock = blockParts.ending.isEmpty ? prevParts.ending : blockParts.ending
            let sepAfterPrev = blockParts.ending.isEmpty ? "" : prevParts.ending
            let replacement = blockParts.content + sepAfterBlock + prevParts.content + sepAfterPrev
            let replaceRange = NSRange(location: prevLineFull.location, length: NSMaxRange(blockFullRange) - prevLineFull.location)
            let maxBlockOffset = (blockParts.content as NSString).length + (blockParts.ending.isEmpty ? 0 : (sepAfterBlock as NSString).length)
            let newSelLoc = prevLineFull.location + min(selOffsetInBlock, maxBlockOffset)
            let clampedLen = min(selLen, max(0, (replacement as NSString).length - (newSelLoc - replaceRange.location)))
            return EditResult(
                replaceRange: replaceRange,
                replacement: replacement,
                newSelection: NSRange(location: newSelLoc, length: clampedLen)
            )
        } else {
            let blockEnd = NSMaxRange(blockFullRange)
            guard blockEnd < ns.length else { return nil }
            let nextLineFull = ns.lineRange(for: NSRange(location: blockEnd, length: 0))
            let nextParts = lineContentAndEnding(in: ns, fullLineRange: nextLineFull)
            let blockParts = lineContentAndEnding(in: ns, fullLineRange: blockFullRange)

            let sepAfterNext = nextParts.ending.isEmpty ? blockParts.ending : nextParts.ending
            let sepAfterBlock = nextParts.ending.isEmpty ? "" : blockParts.ending
            let replacement = nextParts.content + sepAfterNext + blockParts.content + sepAfterBlock
            let replaceRange = NSRange(location: blockFullRange.location, length: NSMaxRange(nextLineFull) - blockFullRange.location)
            let movedBlockStart = blockFullRange.location + (nextParts.content as NSString).length + (sepAfterNext as NSString).length
            let maxBlockOffset = (blockParts.content as NSString).length + (sepAfterBlock as NSString).length
            let newSelLoc = movedBlockStart + min(selOffsetInBlock, maxBlockOffset)
            let clampedLen = min(selLen, max(0, (replacement as NSString).length - (newSelLoc - replaceRange.location)))
            return EditResult(
                replaceRange: replaceRange,
                replacement: replacement,
                newSelection: NSRange(location: newSelLoc, length: clampedLen)
            )
        }
    }

    static func lineRangeForEmptySelectionCopyOrCut(in text: String, selectedRange: NSRange) -> NSRange? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        guard ns.length > 0, selectedRange.location >= 0, selectedRange.location <= ns.length else {
            return nil
        }
        let lineRange = ns.lineRange(for: NSRange(location: selectedRange.location, length: 0))
        return lineRange.length > 0 ? lineRange : nil
    }

    static func insertBlockSnippet(in text: String, selectedRange: NSRange, snippet: BlockSnippet) -> EditResult {
        let ns = text as NSString
        let selStart = max(0, min(selectedRange.location, ns.length))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), ns.length))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)

        if safeSel.length > 0 {
            let selected = ns.substring(with: safeSel)
            let nl = preferredLineEnding(in: ns, near: safeSel.location)
            let nlLen = (nl as NSString).length
            switch snippet {
            case .h1:
                return setHeadingLevel(1, in: text, selectedRange: safeSel)
            case .h2:
                return setHeadingLevel(2, in: text, selectedRange: safeSel)
            case .h3:
                return setHeadingLevel(3, in: text, selectedRange: safeSel)
            case .todo:
                return toggleCheckboxLines(in: text, selectedRange: safeSel)
            case .bullet:
                return toggleBlockPrefix(.bullet, in: text, selectedRange: safeSel)
            case .number:
                return toggleBlockPrefix(.ordered, in: text, selectedRange: safeSel)
            case .callout:
                let quoted = prefixLines(selected, with: "> ")
                let replacement = "> [!note] Note\(nl)\(quoted)"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 10, length: 4))
            case .tip:
                let quoted = prefixLines(selected, with: "> ")
                let replacement = "> [!tip] Tip\(nl)\(quoted)"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 9, length: 3))
            case .warning:
                let quoted = prefixLines(selected, with: "> ")
                let replacement = "> [!warning] Warning\(nl)\(quoted)"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 13, length: 7))
            case .quote:
                let replacement = prefixLines(selected, with: "> ")
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart, length: (replacement as NSString).length))
            case .code:
                let replacement = "```\(nl)\(selected)\(nl)```"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 3, length: 0))
            case .math:
                let replacement = "$$\(nl)\(selected)\(nl)$$"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 2 + nlLen, length: (selected as NSString).length))
            case .comment:
                let replacement = "%%\(nl)\(selected)\(nl)%%"
                return EditResult(replaceRange: safeSel, replacement: replacement, newSelection: NSRange(location: selStart + 2 + nlLen, length: (selected as NSString).length))
            case .table, .hr, .footnote:
                let insertLoc = selEnd
                let prevChar: unichar? = insertLoc > 0 ? ns.character(at: insertLoc - 1) : nil
                let leadingNL = (prevChar != nil && prevChar != 0x0A && prevChar != 0x0D) ? nl : ""
                let leadingLen = (leadingNL as NSString).length
                let (body, caretOffset, caretLen): (String, Int, Int) = {
                    switch snippet {
                    case .table:    return ("| Column 1 | Column 2 |\(nl)| --- | --- |\(nl)|   |   |", 2, 8)
                    case .hr:       return ("---\(nl)", 3 + nlLen, 0)
                    case .footnote: return ("[^1]: ", 6, 0)
                    default:        return ("", 0, 0)
                    }
                }()
                let replacement = leadingNL + body
                return EditResult(
                    replaceRange: NSRange(location: insertLoc, length: 0),
                    replacement: replacement,
                    newSelection: NSRange(location: insertLoc + leadingLen + caretOffset, length: caretLen)
                )
            }
        }

        let lineFull = ns.length > 0 ? ns.lineRange(for: NSRange(location: selStart, length: 0)) : NSRange(location: 0, length: 0)
        let lineContent = ns.substring(with: strippingLineEnding(ns, fullLineRange: lineFull))
        let atStartOfEmptyLine = lineContent.trimmingCharacters(in: .whitespaces).isEmpty
        let nl = preferredLineEnding(in: ns, near: selStart)
        let nlLen = (nl as NSString).length
        let leadingNL = atStartOfEmptyLine || selStart == 0 ? "" : nl
        let leadingLen = (leadingNL as NSString).length

        let (body, caretOffset, caretLen): (String, Int, Int) = {
            switch snippet {
            case .h1:       return ("# ", 2, 0)
            case .h2:       return ("## ", 3, 0)
            case .h3:       return ("### ", 4, 0)
            case .todo:     return ("- [ ] ", 6, 0)
            case .bullet:   return ("- ", 2, 0)
            case .number:   return ("1. ", 3, 0)
            case .callout:  return ("> [!note] Note\(nl)> ", 10, 4)
            case .tip:      return ("> [!tip] Tip\(nl)> ", 9, 3)
            case .warning:  return ("> [!warning] Warning\(nl)> ", 13, 7)
            case .code:     return ("```\(nl)\(nl)```", 3 + nlLen, 0)
            case .math:     return ("$$\(nl)\(nl)$$", 2 + nlLen, 0)
            case .table:    return ("| Column 1 | Column 2 |\(nl)| --- | --- |\(nl)|   |   |", 2, 8)
            case .quote:    return ("> ", 2, 0)
            case .hr:       return ("---\(nl)", 3 + nlLen, 0)
            case .comment:  return ("%%\(nl)\(nl)%%", 2 + nlLen, 0)
            case .footnote: return ("[^1]: ", 6, 0)
            }
        }()

        let replacement = leadingNL + body
        return EditResult(
            replaceRange: safeSel,
            replacement: replacement,
            newSelection: NSRange(location: selStart + leadingLen + caretOffset, length: caretLen)
        )
    }

    private static func prefixLines(_ text: String, with prefix: String) -> String {
        let ns = text as NSString
        let slices = collectLineSlices(in: ns, within: NSRange(location: 0, length: ns.length))
        return slices.map { prefix + $0.content + $0.lineEnding }.joined()
    }

    // MARK: - Trigger Queries

    static func slashCommandQuery(in text: String, selectedRange: NSRange) -> TriggerQuery? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        let caret = selectedRange.location
        guard caret >= 1 && caret <= ns.length else { return nil }

        let lineFull = ns.lineRange(for: NSRange(location: caret, length: 0))
        var idx = caret - 1
        while idx >= lineFull.location {
            let c = ns.character(at: idx)
            if c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D {
                return nil
            }
            if c == 0x2F { // '/'
                let validBoundary = (idx == lineFull.location)
                    || ns.character(at: idx - 1) == 0x20
                    || ns.character(at: idx - 1) == 0x09
                guard validBoundary else { return nil }
                let triggerRange = NSRange(location: idx, length: caret - idx)
                let query = ns.substring(with: NSRange(location: idx + 1, length: caret - (idx + 1)))
                return TriggerQuery(triggerRange: triggerRange, query: query)
            }
            if idx == lineFull.location { break }
            idx -= 1
        }
        return nil
    }

    static func wikilinkQuery(in text: String, selectedRange: NSRange) -> TriggerQuery? {
        guard selectedRange.length == 0 else { return nil }
        let ns = text as NSString
        let caret = selectedRange.location
        guard caret >= 2 && caret <= ns.length else { return nil }

        let lineFull = ns.lineRange(for: NSRange(location: caret, length: 0))
        var idx = caret - 1
        while idx >= lineFull.location {
            let c = ns.character(at: idx)
            if c == 0x0A || c == 0x0D { return nil }
            if c == 0x5D && idx > lineFull.location && ns.character(at: idx - 1) == 0x5D {
                return nil
            }
            if c == 0x5B && idx > lineFull.location && ns.character(at: idx - 1) == 0x5B {
                let openPos = idx - 1
                let triggerRange = NSRange(location: openPos, length: caret - openPos)
                let query = ns.substring(with: NSRange(location: openPos + 2, length: caret - (openPos + 2)))
                return TriggerQuery(triggerRange: triggerRange, query: query)
            }
            if idx == lineFull.location { break }
            idx -= 1
        }
        return nil
    }

    // MARK: - Editing Toolbar Helpers

    enum BlockToggleKind: Equatable {
        case bullet
        case ordered
        case blockquote
    }

    struct ActiveFormatState: Equatable {
        var isBold: Bool = false
        var isItalic: Bool = false
        var isStrikethrough: Bool = false
        var isInlineCode: Bool = false
        var isHighlight: Bool = false
        var highlightColor: HighlightColor? = nil
        var headingLevel: Int = 0
        var isBullet: Bool = false
        var isOrdered: Bool = false
        var isChecklist: Bool = false
        var isBlockquote: Bool = false
        var calloutType: String? = nil
    }

    static func highlightEmoji(for color: HighlightColor) -> String? {
        switch color {
        case .defaultYellow: return nil
        case .red: return "🔴"
        case .orange: return "🟠"
        case .yellow: return "🟡"
        case .green: return "🟢"
        case .blue: return "🔵"
        case .purple: return "🟣"
        }
    }

    static func setHeadingLevel(_ level: Int, in text: String, selectedRange: NSRange) -> EditResult {
        let clampedLevel = max(0, min(6, level))
        let ns = text as NSString
        let touchedRange = lineSpanRange(in: ns, for: selectedRange)
        let slices = collectLineSlices(in: ns, within: touchedRange)

        var transformed: [String] = []
        transformed.reserveCapacity(slices.count)
        let targetPrefix = clampedLevel > 0 ? String(repeating: "#", count: clampedLevel) + " " : ""
        var firstDelta = 0

        for (index, slice) in slices.enumerated() {
            let rawLine = slice.content
            let lineNS = rawLine as NSString
            let kind = parseBlockKind(lineString: rawLine, lineRange: NSRange(location: 0, length: lineNS.length))
            let newLine: String
            if case let .heading(_, markerRange, contentRange) = kind {
                let content = lineNS.substring(with: contentRange)
                newLine = targetPrefix + content
                if index == 0 { firstDelta = (targetPrefix as NSString).length - markerRange.length }
            } else {
                newLine = targetPrefix + rawLine
                if index == 0 { firstDelta = (targetPrefix as NSString).length }
            }
            transformed.append(newLine + slice.lineEnding)
        }

        let replacement = transformed.joined()
        let replacementLen = (replacement as NSString).length
        let newSelection: NSRange
        if selectedRange.length == 0 {
            let loc = max(touchedRange.location, min(touchedRange.location + replacementLen, selectedRange.location + firstDelta))
            newSelection = NSRange(location: loc, length: 0)
        } else {
            newSelection = NSRange(location: touchedRange.location, length: replacementLen)
        }
        return EditResult(replaceRange: touchedRange, replacement: replacement, newSelection: newSelection)
    }

    static func toggleBlockPrefix(_ kind: BlockToggleKind, in text: String, selectedRange: NSRange) -> EditResult {
        let ns = text as NSString
        let touchedRange = lineSpanRange(in: ns, for: selectedRange)
        let slices = collectLineSlices(in: ns, within: touchedRange)

        func matchesKind(_ rawLine: String) -> NSRange? {
            let lineNS = rawLine as NSString
            let parsed = parseBlockKind(lineString: rawLine, lineRange: NSRange(location: 0, length: lineNS.length))
            switch (kind, parsed) {
            case let (.bullet, .unorderedList(_, markerRange, _)):
                return markerRange
            case let (.ordered, .orderedList(_, _, _, markerRange, _)):
                return markerRange
            case let (.blockquote, .blockquote(markerRange, _, _)):
                return markerRange
            case let (.blockquote, .calloutHeader(_, _, markerRange, _, _, _, _)):
                return markerRange
            case let (.blockquote, .calloutBody(_, markerRange, _, _)):
                return markerRange
            default:
                return nil
            }
        }

        let allAlreadyMatch = !slices.isEmpty && slices.allSatisfy { matchesKind($0.content) != nil }

        var transformed: [String] = []
        transformed.reserveCapacity(slices.count)
        var orderNumber = 1
        var firstDelta = 0

        for (index, slice) in slices.enumerated() {
            let rawLine = slice.content
            let lineNS = rawLine as NSString
            let updatedLine: String
            if allAlreadyMatch, let markerRange = matchesKind(rawLine) {
                updatedLine = lineNS.replacingCharacters(in: markerRange, with: "")
                if index == 0 { firstDelta = -markerRange.length }
            } else {
                let parsed = parseBlockKind(lineString: rawLine, lineRange: NSRange(location: 0, length: lineNS.length))
                let prefix: String
                switch kind {
                case .bullet: prefix = "- "
                case .ordered:
                    prefix = "\(orderNumber). "
                    orderNumber += 1
                case .blockquote: prefix = "> "
                }
                switch (kind, parsed) {
                case let (.bullet, .checklist(_, markerRange, _, _, _, contentRange)),
                     let (.bullet, .orderedList(_, _, _, markerRange, contentRange)),
                     let (.bullet, .unorderedList(_, markerRange, contentRange)),
                     let (.ordered, .checklist(_, markerRange, _, _, _, contentRange)),
                     let (.ordered, .unorderedList(_, markerRange, contentRange)),
                     let (.ordered, .orderedList(_, _, _, markerRange, contentRange)):
                    let indent = lineNS.substring(with: NSRange(location: 0, length: min(markerRange.length, rawLine.prefix(while: { $0 == " " || $0 == "\t" }).utf16.count)))
                    let content = lineNS.substring(with: contentRange)
                    updatedLine = indent + prefix + content
                    if index == 0 { firstDelta = (updatedLine as NSString).length - lineNS.length }
                default:
                    if kind == .blockquote, matchesKind(rawLine) != nil {
                        updatedLine = rawLine
                    } else {
                        let indent = String(rawLine.prefix(while: { $0 == " " || $0 == "\t" }))
                        let body = String(rawLine.dropFirst(indent.count))
                        updatedLine = (kind == .blockquote ? prefix + rawLine : indent + prefix + body)
                        if index == 0 { firstDelta = (prefix as NSString).length }
                    }
                }
            }
            transformed.append(updatedLine + slice.lineEnding)
        }

        let replacement = transformed.joined()
        let replacementLen = (replacement as NSString).length
        let newSelection: NSRange
        if selectedRange.length == 0 {
            let loc = max(touchedRange.location, min(touchedRange.location + replacementLen, selectedRange.location + firstDelta))
            newSelection = NSRange(location: loc, length: 0)
        } else {
            newSelection = NSRange(location: touchedRange.location, length: replacementLen)
        }
        return EditResult(replaceRange: touchedRange, replacement: replacement, newSelection: newSelection)
    }

    static func applyHighlightColor(_ color: HighlightColor, in text: String, selectedRange: NSRange) -> EditResult {
        let ns = text as NSString
        let selStart = max(0, min(selectedRange.location, ns.length))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), ns.length))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)

        let doc = parse(text: text)
        for token in doc.inlineTokens {
            guard case let .highlight(fullRange, openMarker, contentRange, closeMarker, existingColor) = token else {
                continue
            }
            let matches = safeSel.length == 0
                ? (safeSel.location >= fullRange.location && safeSel.location <= NSMaxRange(fullRange))
                : (safeSel.location >= fullRange.location && NSMaxRange(safeSel) <= NSMaxRange(fullRange))
            if matches {
                let inner = ns.substring(with: contentRange)
                if existingColor == color {
                    // Same color -> unwrap cleanly
                    return EditResult(
                        replaceRange: fullRange,
                        replacement: inner,
                        newSelection: NSRange(location: fullRange.location, length: contentRange.length)
                    )
                }
                // Swap color emoji cleanly inside existing ==...==
                let openStr = "==" + (highlightEmoji(for: color) ?? "")
                let replacement = openStr + inner + "=="
                let openLen = (openStr as NSString).length
                _ = openMarker; _ = closeMarker
                return EditResult(
                    replaceRange: fullRange,
                    replacement: replacement,
                    newSelection: NSRange(location: fullRange.location + openLen, length: contentRange.length)
                )
            }
        }

        let openStr = "==" + (highlightEmoji(for: color) ?? "")
        return toggleInlineWrap(in: text, selectedRange: safeSel, open: openStr, close: "==")
    }

    static func insertCallout(type: String, in text: String, selectedRange: NSRange) -> EditResult {
        let normalized = canonicalCalloutType(type)
        let ns = text as NSString
        let selStart = max(0, min(selectedRange.location, ns.length))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), ns.length))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)

        if safeSel.length > 0 {
            let touchedRange = lineSpanRange(in: ns, for: safeSel)
            let slices = collectLineSlices(in: ns, within: touchedRange)
            let nl = slices.first(where: { !$0.lineEnding.isEmpty })?.lineEnding ?? preferredLineEnding(in: ns, near: touchedRange.location)
            let body = slices.map { "> " + $0.content + $0.lineEnding }.joined()
            let header = "> [!\(normalized)] "
            let replacement = header + nl + body
            let headerLen = (header as NSString).length
            return EditResult(
                replaceRange: touchedRange,
                replacement: replacement,
                newSelection: NSRange(location: touchedRange.location + headerLen, length: 0)
            )
        }

        let nl = preferredLineEnding(in: ns, near: selStart)
        let prevChar: unichar? = selStart > 0 ? ns.character(at: selStart - 1) : nil
        let prefix = (prevChar != nil && prevChar != 0x0A && prevChar != 0x0D) ? nl : ""
        let header = "\(prefix)> [!\(normalized)] "
        let replacement = "\(header)\(nl)> "
        return EditResult(
            replaceRange: safeSel,
            replacement: replacement,
            newSelection: NSRange(location: selStart + (header as NSString).length, length: 0)
        )
    }

    static func activeFormatState(in text: String, selectedRange: NSRange, document: ParsedDocument? = nil) -> ActiveFormatState {
        var state = ActiveFormatState()
        let ns = text as NSString
        let totalLen = ns.length
        guard totalLen >= 0 else { return state }

        let selStart = max(0, min(selectedRange.location, totalLen))
        let selEnd = max(selStart, min(NSMaxRange(selectedRange), totalLen))
        let safeSel = NSRange(location: selStart, length: selEnd - selStart)

        let doc = document ?? parse(text: text)

        var matchedHeadingLevel: Int?
        var headingSelectionIsUniform = true
        var matchedAnyLine = false
        for line in doc.lines {
            let matches: Bool
            if safeSel.length == 0 {
                if line.fullLineRange.length == 0 {
                    matches = safeSel.location == line.lineRange.location
                } else if safeSel.location == totalLen && NSMaxRange(line.lineRange) == totalLen {
                    matches = true
                } else {
                    matches = safeSel.location >= line.lineRange.location && safeSel.location < NSMaxRange(line.fullLineRange)
                }
            } else {
                matches = NSIntersectionRange(safeSel, line.fullLineRange).length > 0
            }
            guard matches else { continue }
            matchedAnyLine = true
            switch line.blockKind {
            case let .heading(level, _, _):
                if let matchedHeadingLevel, matchedHeadingLevel != level {
                    headingSelectionIsUniform = false
                } else {
                    matchedHeadingLevel = level
                }
                if safeSel.length == 0 {
                    state.headingLevel = level
                }
            case .unorderedList:
                state.isBullet = true
                headingSelectionIsUniform = false
            case .orderedList:
                state.isOrdered = true
                headingSelectionIsUniform = false
            case .checklist:
                state.isChecklist = true
                headingSelectionIsUniform = false
            case .blockquote:
                state.isBlockquote = true
                headingSelectionIsUniform = false
            case let .calloutHeader(type, _, _, _, _, _, _),
                 let .calloutBody(type, _, _, _):
                state.calloutType = type
                state.isBlockquote = true
                headingSelectionIsUniform = false
            default:
                headingSelectionIsUniform = false
            }
            if safeSel.length == 0 { break }
        }
        if safeSel.length > 0, headingSelectionIsUniform, matchedAnyLine, let matchedHeadingLevel {
            state.headingLevel = matchedHeadingLevel
        }

        for token in doc.inlineTokens {
            let full = token.fullRange
            let overlaps = safeSel.length == 0
                ? (safeSel.location >= full.location && safeSel.location <= NSMaxRange(full))
                : NSIntersectionRange(safeSel, full).length > 0
            guard overlaps else { continue }
            switch token {
            case .bold:
                state.isBold = true
            case .italic:
                state.isItalic = true
            case .boldItalic:
                state.isBold = true
                state.isItalic = true
            case .strikethrough:
                state.isStrikethrough = true
            case .inlineCode:
                state.isInlineCode = true
            case let .highlight(_, _, _, _, color):
                state.isHighlight = true
                state.highlightColor = color
            default:
                break
            }
        }
        return state
    }

    // MARK: - Range Helpers

    private struct LineSlice {
        let fullRange: NSRange
        let contentRange: NSRange
        let content: String
        let lineEnding: String
    }

    private static func lineContentAndEnding(in ns: NSString, fullLineRange: NSRange) -> (content: String, ending: String) {
        let contentRange = strippingLineEnding(ns, fullLineRange: fullLineRange)
        let content = ns.substring(with: contentRange)
        let endingLoc = NSMaxRange(contentRange)
        let endingLen = max(0, NSMaxRange(fullLineRange) - endingLoc)
        let ending = endingLen > 0 ? ns.substring(with: NSRange(location: endingLoc, length: endingLen)) : ""
        return (content, ending)
    }

    private static func collectLineSlices(in ns: NSString, within span: NSRange) -> [LineSlice] {
        guard span.length > 0 else {
            return [LineSlice(fullRange: span, contentRange: span, content: "", lineEnding: "")]
        }
        var slices: [LineSlice] = []
        var cursor = span.location
        let limit = NSMaxRange(span)
        while cursor < limit {
            let lineFull = ns.lineRange(for: NSRange(location: cursor, length: 0))
            let clampedEnd = min(NSMaxRange(lineFull), limit)
            let clampedFull = NSRange(location: lineFull.location, length: clampedEnd - lineFull.location)
            let contentRange = strippingLineEnding(ns, fullLineRange: clampedFull)
            let content = ns.substring(with: contentRange)
            let endingLoc = NSMaxRange(contentRange)
            let endingLen = max(0, clampedEnd - endingLoc)
            let ending = endingLen > 0 ? ns.substring(with: NSRange(location: endingLoc, length: endingLen)) : ""
            slices.append(LineSlice(
                fullRange: clampedFull,
                contentRange: contentRange,
                content: content,
                lineEnding: ending
            ))
            if clampedEnd <= cursor { break }
            cursor = clampedEnd
        }
        return slices
    }

    private static func preferredLineEnding(in ns: NSString, near location: Int) -> String {
        guard ns.length > 0 else { return "\n" }
        let safeLoc = max(0, min(location, ns.length))
        let lineFull = ns.lineRange(for: NSRange(location: safeLoc, length: 0))
        let parts = lineContentAndEnding(in: ns, fullLineRange: lineFull)
        if !parts.ending.isEmpty {
            return parts.ending
        }
        var idx = 0
        while idx < ns.length {
            let c = ns.character(at: idx)
            if c == 0x0D {
                if idx + 1 < ns.length && ns.character(at: idx + 1) == 0x0A {
                    return "\r\n"
                }
                return "\r"
            }
            if c == 0x0A {
                return "\n"
            }
            idx += 1
        }
        return "\n"
    }

    private static func strippingLineEnding(_ ns: NSString, fullLineRange: NSRange) -> NSRange {
        var contentLen = fullLineRange.length
        while contentLen > 0 {
            let c = ns.character(at: fullLineRange.location + contentLen - 1)
            if c == 0x0A || c == 0x0D { contentLen -= 1 } else { break }
        }
        return NSRange(location: fullLineRange.location, length: contentLen)
    }

    private static func lineSpanRange(in ns: NSString, for selectedRange: NSRange) -> NSRange {
        guard ns.length > 0 else { return NSRange(location: 0, length: 0) }
        let start = max(0, min(selectedRange.location, ns.length))
        let end = max(start, min(NSMaxRange(selectedRange), ns.length))

        let firstLine = ns.lineRange(for: NSRange(location: start, length: 0))
        if end == start {
            return firstLine
        }
        let endProbe: Int
        if end > start {
            let lastChar = ns.character(at: end - 1)
            endProbe = (lastChar == 0x0A || lastChar == 0x0D) ? end - 1 : end
        } else {
            endProbe = end
        }
        let lastLine = ns.lineRange(for: NSRange(location: endProbe, length: 0))
        return NSRange(location: firstLine.location, length: NSMaxRange(lastLine) - firstLine.location)
    }

    private static func splitLineRanges(in ns: NSString, within span: NSRange) -> [NSRange] {
        var ranges: [NSRange] = []
        var cursor = span.location
        let limit = NSMaxRange(span)
        if span.length == 0 {
            return [span]
        }
        while cursor < limit {
            let lineFull = ns.lineRange(for: NSRange(location: cursor, length: 0))
            ranges.append(strippingLineEnding(ns, fullLineRange: lineFull))
            let next = NSMaxRange(lineFull)
            if next <= cursor { break }
            cursor = next
        }
        return ranges
    }
}
