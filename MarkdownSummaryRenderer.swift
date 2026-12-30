import AppKit

/// Renders structured Markdown summaries into dynamic Light/Dark-aware `NSAttributedString`s.
enum MarkdownSummaryRenderer {
    static let timestampSeekScheme = "lecturenotes-seek"

    struct ExtractedSummary: Equatable {
        let vaultPath: String?
        let markdown: String
    }

    private enum BlockStyle {
        case heading1
        case heading2
        case heading3
        case heading4
        case heading5
        case heading6
        case bullet(level: Int)
        case codeLine
        case paragraph
    }

    private static let badgeBackgroundColor = NSColor(
        name: NSColor.Name("MarkdownSummaryBadgeBackground")
    ) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            // #2F3136
            return NSColor(srgbRed: 0x2F / 255.0, green: 0x31 / 255.0, blue: 0x36 / 255.0, alpha: 1.0)
        } else {
            // #F0F2F5
            return NSColor(srgbRed: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF5 / 255.0, alpha: 1.0)
        }
    }

    private static let timestampBackgroundColor = NSColor(
        name: NSColor.Name("MarkdownSummaryTimestampBackground")
    ) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            // #1D3557
            return NSColor(srgbRed: 0x1D / 255.0, green: 0x35 / 255.0, blue: 0x57 / 255.0, alpha: 1.0)
        } else {
            // #EBF3FF
            return NSColor(srgbRed: 0xEB / 255.0, green: 0xF3 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
        }
    }

    private static let timestampForegroundColor = NSColor(
        name: NSColor.Name("MarkdownSummaryTimestampForeground")
    ) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            // #64B5F6
            return NSColor(srgbRed: 0x64 / 255.0, green: 0xB5 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0)
        } else {
            // #0066CC
            return NSColor(srgbRed: 0x00 / 255.0, green: 0x66 / 255.0, blue: 0xCC / 255.0, alpha: 1.0)
        }
    }

    private static let heading1Font = NSFont.systemFont(ofSize: 18, weight: .bold)
    private static let heading2Font = NSFont.systemFont(ofSize: 15.5, weight: .semibold)
    private static let heading3Font = NSFont.systemFont(ofSize: 14, weight: .semibold)
    private static let heading4Font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
    private static let heading5Font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let heading6Font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    private static let bodyFont = NSFont.systemFont(ofSize: 13.5, weight: .regular)
    private static let inlineCodeFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    private static let timestampFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium)
    private static let footerFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)

    /// Link attributes for `NSTextView.linkTextAttributes` so timestamp links render without underlines.
    static let timestampLinkAttributes: [NSAttributedString.Key: Any] = [
        .font: timestampFont,
        .foregroundColor: timestampForegroundColor,
        .backgroundColor: timestampBackgroundColor,
        .underlineStyle: 0,
        .cursor: NSCursor.pointingHand
    ]

    /// Parses a `[MM:SS]` or `[H:MM:SS]` token into total seconds, validating ranges.
    static func parseTimestampSeconds(_ token: String) -> TimeInterval? {
        guard matchTimestamp(in: token, from: token.startIndex) == token.endIndex else {
            return nil
        }
        let innerStart = token.index(after: token.startIndex)
        let innerEnd = token.index(before: token.endIndex)
        let parts = token[innerStart..<innerEnd].split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3 else { return nil }

        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }

        if numbers.count == 2 {
            let minutes = numbers[0]
            let seconds = numbers[1]
            guard seconds >= 0, seconds <= 59, minutes >= 0 else { return nil }
            return TimeInterval(minutes * 60 + seconds)
        } else {
            let hours = numbers[0]
            let minutes = numbers[1]
            let seconds = numbers[2]
            guard hours >= 0, minutes >= 0, minutes <= 59, seconds >= 0, seconds <= 59 else {
                return nil
            }
            return TimeInterval(hours * 3600 + minutes * 60 + seconds)
        }
    }

    /// Builds a `lecturenotes-seek://<seconds>` URL clamped to `>= 0`.
    static func timestampSeekURL(for seconds: TimeInterval) -> URL? {
        guard !seconds.isNaN else { return nil }
        let clamped: Int
        if seconds <= 0 {
            clamped = 0
        } else if seconds >= TimeInterval(Int.max) {
            clamped = Int.max
        } else {
            clamped = Int(seconds.rounded(.towardZero))
        }
        return URL(string: "\(timestampSeekScheme)://\(clamped)")
    }

    /// Extracts seek seconds from a `lecturenotes-seek://` URL, checking both `host` and `path`.
    static func seconds(fromSeekURL url: URL) -> TimeInterval? {
        guard url.scheme?.lowercased() == timestampSeekScheme else { return nil }
        let rawComponent: String
        if let host = url.host, !host.isEmpty {
            rawComponent = host
        } else {
            rawComponent = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        guard !rawComponent.isEmpty,
              rawComponent.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }),
              let value = Int(rawComponent),
              value >= 0 else {
            return nil
        }
        return TimeInterval(value)
    }

    /// Finds a valid `[MM:SS]` or `[H:MM:SS]` token enclosing a UTF-16 `characterIndex` in `text`.
    static func timestampToken(at characterIndex: Int, in text: String) -> TimeInterval? {
        let utf16 = text.utf16
        guard characterIndex >= 0, characterIndex < utf16.count else { return nil }

        let targetIdx = utf16.index(utf16.startIndex, offsetBy: characterIndex)
        let maxLookback = 10 // Longest token is [HH:MM:SS] (10 UTF-16 code units).
        var cursor = targetIdx
        var steps = 0

        while steps < maxLookback {
            let unit = utf16[cursor]
            if unit == 0x5B { // '['
                guard let openIndex = cursor.samePosition(in: text),
                      let endIndex = matchTimestamp(in: text, from: openIndex) else {
                    return nil
                }
                let endOffset = endIndex.utf16Offset(in: text)
                guard endOffset > characterIndex else { return nil }
                return parseTimestampSeconds(String(text[openIndex..<endIndex]))
            }
            if cursor < targetIdx && (unit == 0x5D || unit == 0x0A) { // ']' or '\n'
                return nil
            }
            if cursor == utf16.startIndex { break }
            cursor = utf16.index(before: cursor)
            steps += 1
        }
        return nil
    }

    /// Extracts a leading absolute `.md` vault path followed by `\n\n`, if present.
    static func extractSummary(from detailText: String) -> ExtractedSummary {
        guard detailText.hasPrefix("/") else {
            return ExtractedSummary(vaultPath: nil, markdown: detailText)
        }
        let separatorRange: Range<String.Index>?
        if let lf = detailText.range(of: "\n\n"), let crlf = detailText.range(of: "\r\n\r\n") {
            separatorRange = lf.lowerBound < crlf.lowerBound ? lf : crlf
        } else {
            separatorRange = detailText.range(of: "\n\n") ?? detailText.range(of: "\r\n\r\n")
        }
        guard let separatorRange else {
            return ExtractedSummary(vaultPath: nil, markdown: detailText)
        }

        let firstLine = String(detailText[..<separatorRange.lowerBound])
        let trimmedPath = firstLine.trimmingCharacters(in: .whitespaces)
        guard !trimmedPath.contains("\n"),
              !trimmedPath.contains("\r"),
              trimmedPath.hasPrefix("/"),
              trimmedPath.lowercased().hasSuffix(".md") else {
            return ExtractedSummary(vaultPath: nil, markdown: detailText)
        }

        let remainder = String(detailText[separatorRange.upperBound...])
        return ExtractedSummary(vaultPath: trimmedPath, markdown: remainder)
    }

    /// Renders Markdown prose and an optional vault file path footer into an `NSAttributedString`.
    static func render(markdown: String, vaultPath: String? = nil) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false)

        var lastNewlineAttributes: [NSAttributedString.Key: Any]?
        var inCodeBlock = false
        for rawLine in lines {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                inCodeBlock.toggle()
                continue
            }

            if inCodeBlock {
                if let prevAttrs = lastNewlineAttributes {
                    output.append(NSAttributedString(string: "\n", attributes: prevAttrs))
                }
                let paragraphStyle = makeParagraphStyle(for: .codeLine)
                let codeLineAttributes: [NSAttributedString.Key: Any] = [
                    .font: inlineCodeFont,
                    .foregroundColor: NSColor.labelColor,
                    .backgroundColor: badgeBackgroundColor,
                    .paragraphStyle: paragraphStyle
                ]
                output.append(NSAttributedString(string: line, attributes: codeLineAttributes))
                lastNewlineAttributes = defaultNewlineAttributes(for: .codeLine)
                continue
            }

            // Skip blank lines so consecutive empties collapse into existing block spacing.
            guard !trimmed.isEmpty else { continue }

            let (style, content) = parseBlockLine(line)
            if let prevAttrs = lastNewlineAttributes {
                output.append(NSAttributedString(string: "\n", attributes: prevAttrs))
            }

            let paragraphStyle = makeParagraphStyle(for: style)
            let baseFont = font(for: style)

            if case .bullet = style {
                let bulletAttributes: [NSAttributedString.Key: Any] = [
                    .font: baseFont,
                    .foregroundColor: NSColor.tertiaryLabelColor,
                    .paragraphStyle: paragraphStyle
                ]
                output.append(NSAttributedString(string: "• ", attributes: bulletAttributes))
            }

            appendInlineMarkdown(content, baseFont: baseFont, paragraphStyle: paragraphStyle, into: output)
            lastNewlineAttributes = defaultNewlineAttributes(for: style)
        }

        let hasEmittedBlock = lastNewlineAttributes != nil
        if let trimmedVaultPath = vaultPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmedVaultPath.isEmpty {
            let footerStyle = NSMutableParagraphStyle()
            footerStyle.paragraphSpacingBefore = hasEmittedBlock ? 14 : 0
            footerStyle.paragraphSpacing = 0
            footerStyle.lineHeightMultiple = 1.35

            let footerAttributes: [NSAttributedString.Key: Any] = [
                .font: footerFont,
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: footerStyle
            ]

            if let prevAttrs = lastNewlineAttributes {
                output.append(NSAttributedString(string: "\n", attributes: prevAttrs))
            }
            output.append(NSAttributedString(string: "Saved to \(trimmedVaultPath)", attributes: footerAttributes))
        }

        return output
    }

    private static func parseBlockLine(_ line: String) -> (BlockStyle, String) {
        let indentWidth = leadingIndentWidth(in: line)
        let stripped = line.drop(while: { $0 == " " || $0 == "\t" })
        let content = String(stripped)

        if content.hasPrefix("###### ") {
            return (.heading6, String(content.dropFirst(7)))
        }
        if content.hasPrefix("##### ") {
            return (.heading5, String(content.dropFirst(6)))
        }
        if content.hasPrefix("#### ") {
            return (.heading4, String(content.dropFirst(5)))
        }
        if content.hasPrefix("### ") {
            return (.heading3, String(content.dropFirst(4)))
        }
        if content.hasPrefix("## ") {
            return (.heading2, String(content.dropFirst(3)))
        }
        if content.hasPrefix("# ") {
            return (.heading1, String(content.dropFirst(2)))
        }
        if content.hasPrefix("- ") || content.hasPrefix("* ") {
            return (.bullet(level: indentWidth / 2), String(content.dropFirst(2)))
        }
        return (.paragraph, content)
    }

    private static func leadingIndentWidth(in line: String) -> Int {
        var width = 0
        for ch in line {
            if ch == " " {
                width += 1
            } else if ch == "\t" {
                width += 2
            } else {
                break
            }
        }
        return width
    }

    private static func font(for style: BlockStyle) -> NSFont {
        switch style {
        case .heading1: return heading1Font
        case .heading2: return heading2Font
        case .heading3: return heading3Font
        case .heading4: return heading4Font
        case .heading5: return heading5Font
        case .heading6: return heading6Font
        case .codeLine: return inlineCodeFont
        case .bullet, .paragraph: return bodyFont
        }
    }

    private static func makeParagraphStyle(for style: BlockStyle) -> NSParagraphStyle {
        let paragraphStyle = NSMutableParagraphStyle()
        switch style {
        case .heading1:
            paragraphStyle.paragraphSpacingBefore = 14
            paragraphStyle.paragraphSpacing = 6
            paragraphStyle.lineHeightMultiple = 1.25
        case .heading2:
            paragraphStyle.paragraphSpacingBefore = 14
            paragraphStyle.paragraphSpacing = 5
            paragraphStyle.lineHeightMultiple = 1.28
        case .heading3:
            paragraphStyle.paragraphSpacingBefore = 10
            paragraphStyle.paragraphSpacing = 4
            paragraphStyle.lineHeightMultiple = 1.3
        case .heading4:
            paragraphStyle.paragraphSpacingBefore = 8
            paragraphStyle.paragraphSpacing = 3
            paragraphStyle.lineHeightMultiple = 1.32
        case .heading5, .heading6:
            paragraphStyle.paragraphSpacingBefore = 6
            paragraphStyle.paragraphSpacing = 2
            paragraphStyle.lineHeightMultiple = 1.35
        case .codeLine:
            paragraphStyle.firstLineHeadIndent = 10
            paragraphStyle.headIndent = 10
            paragraphStyle.lineHeightMultiple = 1.32
            paragraphStyle.paragraphSpacing = 2
        case .bullet(let level):
            let extraIndent = CGFloat(level) * 16
            paragraphStyle.firstLineHeadIndent = extraIndent
            paragraphStyle.headIndent = extraIndent + 14
            paragraphStyle.lineHeightMultiple = 1.46
            paragraphStyle.paragraphSpacing = 5
        case .paragraph:
            paragraphStyle.lineHeightMultiple = 1.48
            paragraphStyle.paragraphSpacing = 8
        }
        return paragraphStyle
    }

    private static func defaultNewlineAttributes(for style: BlockStyle) -> [NSAttributedString.Key: Any] {
        [
            .font: font(for: style),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: makeParagraphStyle(for: style)
        ]
    }

    private static func appendInlineMarkdown(
        _ text: String,
        baseFont: NSFont,
        paragraphStyle: NSParagraphStyle,
        into output: NSMutableAttributedString
    ) {
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle
        ]
        var plainBuffer = ""
        plainBuffer.reserveCapacity(text.count)

        func flushPlain() {
            guard !plainBuffer.isEmpty else { return }
            output.append(NSAttributedString(string: plainBuffer, attributes: baseAttributes))
            plainBuffer.removeAll(keepingCapacity: true)
        }

        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]

            // Backslash escape: \*, \_, \`, \[, \\
            if ch == "\\" {
                let next = text.index(after: index)
                if next < text.endIndex {
                    let escaped = text[next]
                    if escaped == "*" || escaped == "_" || escaped == "`" || escaped == "[" || escaped == "\\" {
                        plainBuffer.append(escaped)
                        index = text.index(after: next)
                        continue
                    }
                }
                plainBuffer.append(ch)
                index = next
                continue
            }

            // Inline code: `code`
            if ch == "`" {
                let contentStart = text.index(after: index)
                if contentStart < text.endIndex,
                   let closeIndex = text[contentStart...].firstIndex(of: "`"),
                   closeIndex > contentStart {
                    flushPlain()
                    let codeText = String(text[contentStart..<closeIndex])
                    let codeAttributes: [NSAttributedString.Key: Any] = [
                        .font: inlineCodeFont,
                        .foregroundColor: NSColor.labelColor,
                        .backgroundColor: badgeBackgroundColor,
                        .paragraphStyle: paragraphStyle
                    ]
                    output.append(NSAttributedString(string: codeText, attributes: codeAttributes))
                    index = text.index(after: closeIndex)
                    continue
                }
                plainBuffer.append(ch)
                index = contentStart
                continue
            }

            // Wikilink: [[target]] or Timestamp: [MM:SS] / [H:MM:SS]
            if ch == "[" {
                if text[index...].hasPrefix("[["),
                   let contentStart = text.index(index, offsetBy: 2, limitedBy: text.endIndex),
                   contentStart < text.endIndex,
                   let closeRange = text[contentStart...].range(of: "]]"),
                   closeRange.lowerBound > contentStart,
                   !text[contentStart..<closeRange.lowerBound].contains("[") {
                    flushPlain()
                    let linkText = String(text[index..<closeRange.upperBound])
                    let linkAttributes: [NSAttributedString.Key: Any] = [
                        .font: baseFont,
                        .foregroundColor: NSColor.controlAccentColor,
                        .paragraphStyle: paragraphStyle
                    ]
                    output.append(NSAttributedString(string: linkText, attributes: linkAttributes))
                    index = closeRange.upperBound
                    continue
                }

                if let timestampEnd = matchTimestamp(in: text, from: index) {
                    let stampText = String(text[index..<timestampEnd])
                    if let seconds = parseTimestampSeconds(stampText),
                       let seekURL = timestampSeekURL(for: seconds) {
                        flushPlain()
                        let stampAttributes: [NSAttributedString.Key: Any] = [
                            .font: timestampFont,
                            .foregroundColor: timestampForegroundColor,
                            .backgroundColor: timestampBackgroundColor,
                            .underlineStyle: 0,
                            .link: seekURL,
                            .paragraphStyle: paragraphStyle
                        ]
                        output.append(NSAttributedString(string: stampText, attributes: stampAttributes))
                        index = timestampEnd
                        continue
                    }
                }

                plainBuffer.append(ch)
                index = text.index(after: index)
                continue
            }

            // Bold: **text** (must be checked before single *, falls through to single * if unpaired)
            if ch == "*", text[index...].hasPrefix("**") {
                if let contentStart = text.index(index, offsetBy: 2, limitedBy: text.endIndex),
                   contentStart < text.endIndex,
                   let closeRange = findClosingDoubleAsterisk(in: text, from: contentStart),
                   closeRange.lowerBound > contentStart {
                    flushPlain()
                    let inner = String(text[contentStart..<closeRange.lowerBound])
                    appendInlineMarkdown(
                        inner,
                        baseFont: boldFont(from: baseFont),
                        paragraphStyle: paragraphStyle,
                        into: output
                    )
                    index = closeRange.upperBound
                    continue
                }
            }

            // Italic: *text*
            if ch == "*" {
                let contentStart = text.index(after: index)
                if contentStart < text.endIndex,
                   !text[contentStart].isWhitespace,
                   let closeIndex = findClosingSingleAsterisk(in: text, from: contentStart),
                   closeIndex > contentStart {
                    flushPlain()
                    let inner = String(text[contentStart..<closeIndex])
                    appendInlineMarkdown(
                        inner,
                        baseFont: italicFont(from: baseFont),
                        paragraphStyle: paragraphStyle,
                        into: output
                    )
                    index = text.index(after: closeIndex)
                    continue
                }
                plainBuffer.append(ch)
                index = contentStart
                continue
            }

            plainBuffer.append(ch)
            index = text.index(after: index)
        }

        flushPlain()
    }

    private static func skipInlineCode(in text: String, from start: String.Index) -> String.Index? {
        guard start < text.endIndex, text[start] == "`" else { return nil }
        let contentStart = text.index(after: start)
        guard contentStart < text.endIndex,
              let closeIndex = text[contentStart...].firstIndex(of: "`"),
              closeIndex > contentStart else {
            return nil
        }
        return text.index(after: closeIndex)
    }

    private static func findClosingDoubleAsterisk(in text: String, from start: String.Index) -> Range<String.Index>? {
        var cursor = start
        var openBold = 0
        var openItalic = 0
        var openItalicFromTripleStart = false
        while cursor < text.endIndex {
            let ch = text[cursor]
            if ch == "\\" {
                let next = text.index(after: cursor)
                cursor = next < text.endIndex ? text.index(after: next) : text.endIndex
                continue
            }
            if ch == "`", let afterCode = skipInlineCode(in: text, from: cursor) {
                cursor = afterCode
                continue
            }
            if ch == "*" {
                var runEnd = text.index(after: cursor)
                while runEnd < text.endIndex, text[runEnd] == "*" {
                    runEnd = text.index(after: runEnd)
                }
                let runLen = text.distance(from: cursor, to: runEnd)
                let isAtStart = (cursor == start)
                let prevIsWhitespace = !isAtStart && text[text.index(before: cursor)].isWhitespace
                let nextIsWhitespace = (runEnd == text.endIndex) || text[runEnd].isWhitespace

                if runLen == 1 {
                    if isAtStart {
                        if !nextIsWhitespace {
                            openItalic += 1
                            openItalicFromTripleStart = true
                        }
                    } else if !prevIsWhitespace && openItalic > 0 {
                        openItalic -= 1
                        if openItalic == 0 {
                            openItalicFromTripleStart = false
                        }
                    } else if prevIsWhitespace && !nextIsWhitespace {
                        openItalic += 1
                    }
                    cursor = runEnd
                    continue
                }

                if runLen == 2 {
                    if !isAtStart && !prevIsWhitespace {
                        if openBold > 0 {
                            openBold -= 1
                            cursor = runEnd
                            continue
                        }
                        if !openItalicFromTripleStart {
                            return cursor..<runEnd
                        }
                    }
                    if !nextIsWhitespace {
                        openBold += 1
                    }
                    cursor = runEnd
                    continue
                }

                // runLen >= 3: balance nested spans before closing outer '**'.
                if isAtStart {
                    if !nextIsWhitespace {
                        openBold += 1
                        openItalic += 1
                    }
                    cursor = runEnd
                    continue
                }

                var remaining = runLen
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
                        let closeStart = text.index(runEnd, offsetBy: -2)
                        return closeStart..<runEnd
                    }
                }
                if !nextIsWhitespace {
                    if remaining >= 3 {
                        openBold += 1
                        openItalic += 1
                    } else if remaining == 2 {
                        openBold += 1
                    } else if remaining == 1 {
                        openItalic += 1
                    }
                }
                cursor = runEnd
                continue
            }
            cursor = text.index(after: cursor)
        }
        return nil
    }

    private static func findClosingSingleAsterisk(in text: String, from start: String.Index) -> String.Index? {
        var cursor = start
        var scanned = 0
        let maxScan = 512
        var openBold = 0
        var openItalic = 0
        while cursor < text.endIndex && scanned < maxScan {
            scanned += 1
            let ch = text[cursor]
            if ch == "\\" {
                let next = text.index(after: cursor)
                cursor = next < text.endIndex ? text.index(after: next) : text.endIndex
                continue
            }
            if ch == "`", let afterCode = skipInlineCode(in: text, from: cursor) {
                cursor = afterCode
                continue
            }
            if ch == "*" {
                var runEnd = text.index(after: cursor)
                while runEnd < text.endIndex, text[runEnd] == "*" {
                    runEnd = text.index(after: runEnd)
                }
                let runLen = text.distance(from: cursor, to: runEnd)
                let prevIsWhitespace = text[text.index(before: cursor)].isWhitespace
                let nextIsWhitespace = (runEnd == text.endIndex) || text[runEnd].isWhitespace

                if runLen == 1 {
                    if !prevIsWhitespace {
                        if openItalic > 0 {
                            openItalic -= 1
                        } else {
                            return cursor
                        }
                    } else if !nextIsWhitespace {
                        openItalic += 1
                    }
                    cursor = runEnd
                    continue
                }

                if runLen == 2 {
                    if !prevIsWhitespace && openBold > 0 {
                        openBold -= 1
                    } else if !nextIsWhitespace {
                        openBold += 1
                    }
                    cursor = runEnd
                    continue
                }

                // Consume matching nested closers inside ***+ runs before testing outer single '*'.
                var remaining = runLen
                var pos = cursor
                if !prevIsWhitespace {
                    if openBold > 0 && remaining >= 2 {
                        openBold -= 1
                        remaining -= 2
                        pos = text.index(pos, offsetBy: 2)
                    }
                    if openItalic > 0 && remaining >= 1 {
                        openItalic -= 1
                        remaining -= 1
                        pos = text.index(pos, offsetBy: 1)
                    }
                    if remaining >= 1 && openItalic == 0 {
                        return pos
                    }
                }
                if !nextIsWhitespace {
                    if remaining >= 3 {
                        openBold += 1
                        openItalic += 1
                    } else if remaining == 2 {
                        openBold += 1
                    } else if remaining == 1 {
                        openItalic += 1
                    }
                }
                cursor = runEnd
                continue
            }
            cursor = text.index(after: cursor)
        }
        return nil
    }

    /// Matches `\[\d{1,2}:\d{2}(?::\d{2})?\]` anchored at `start`.
    private static func matchTimestamp(in text: String, from start: String.Index) -> String.Index? {
        guard start < text.endIndex, text[start] == "[" else { return nil }
        var cursor = text.index(after: start)

        let firstDigits = consumeASCIIDigits(in: text, from: cursor, minCount: 1, maxCount: 2)
        guard let afterFirst = firstDigits else { return nil }
        cursor = afterFirst

        guard cursor < text.endIndex, text[cursor] == ":" else { return nil }
        cursor = text.index(after: cursor)

        guard let afterSecond = consumeASCIIDigits(in: text, from: cursor, minCount: 2, maxCount: 2) else {
            return nil
        }
        cursor = afterSecond

        if cursor < text.endIndex, text[cursor] == ":" {
            cursor = text.index(after: cursor)
            guard let afterThird = consumeASCIIDigits(in: text, from: cursor, minCount: 2, maxCount: 2) else {
                return nil
            }
            cursor = afterThird
        }

        guard cursor < text.endIndex, text[cursor] == "]" else { return nil }
        return text.index(after: cursor)
    }

    private static func consumeASCIIDigits(
        in text: String,
        from start: String.Index,
        minCount: Int,
        maxCount: Int
    ) -> String.Index? {
        var cursor = start
        var count = 0
        while cursor < text.endIndex, count < maxCount, isASCIIDigit(text[cursor]) {
            cursor = text.index(after: cursor)
            count += 1
        }
        return count >= minCount ? cursor : nil
    }

    private static func isASCIIDigit(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        return scalar.value >= 0x30 && scalar.value <= 0x39
    }

    private static func boldFont(from baseFont: NSFont) -> NSFont {
        let fm = NSFontManager.shared
        let traits = fm.traits(of: baseFont)
        if traits.contains(.boldFontMask) {
            return baseFont
        }
        let semibold = NSFont.systemFont(ofSize: baseFont.pointSize, weight: .semibold)
        if traits.contains(.italicFontMask) {
            return fm.convert(semibold, toHaveTrait: .italicFontMask)
        }
        return semibold
    }

    private static func italicFont(from baseFont: NSFont) -> NSFont {
        NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
    }
}
