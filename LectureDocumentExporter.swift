import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers

// MARK: - Public Types

enum LectureExportFormat: String, CaseIterable {
    case pdf = "pdf"
    case docx = "docx"

    var displayTitle: String {
        switch self {
        case .pdf: return "PDF (.pdf)"
        case .docx: return "Word (.docx)"
        }
    }

    var fileExtension: String { rawValue }

    var buttonTitle: String {
        switch self {
        case .pdf: return "Export PDF…"
        case .docx: return "Export Word…"
        }
    }

    var utType: UTType {
        switch self {
        case .pdf: return .pdf
        case .docx: return UTType(filenameExtension: "docx") ?? .data
        }
    }
}

enum LectureExportSection: String, CaseIterable {
    case notes
    case summary
    case transcript

    var title: String {
        switch self {
        case .notes: return "My Notes"
        case .summary: return "AI Summary"
        case .transcript: return "Transcript"
        }
    }

    var fileSuffix: String {
        switch self {
        case .notes: return "Notes"
        case .summary: return "Summary"
        case .transcript: return "Transcript"
        }
    }
}

struct LectureExportPayload {
    var title: String
    var spaceName: String?
    var date: Date
    var durationSeconds: Double?
    var notesMarkdown: String
    var summaryMarkdown: String
    var transcriptText: String
    var timedTranscriptSegments: [TranscriptTimedSegment]?

    private static let placeholderTranscripts: Set<String> = [
        "Start a recording while the lecture plays.",
        "Recording in progress. Click the Recording Now banner in the sidebar to return.",
    ]

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled lecture" : trimmed
    }

    var cleanedSummaryMarkdown: String {
        let extracted = MarkdownSummaryRenderer.extractSummary(from: summaryMarkdown)
        return extracted.markdown.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var cleanedTranscriptText: String {
        let trimmed = transcriptText.trimmingCharacters(in: .whitespacesAndNewlines)
        if Self.placeholderTranscripts.contains(trimmed) {
            return ""
        }
        return trimmed
    }

    func hasContent(for section: LectureExportSection) -> Bool {
        switch section {
        case .notes:
            return !notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .summary:
            return !cleanedSummaryMarkdown.isEmpty
        case .transcript:
            if let segs = timedTranscriptSegments,
               segs.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                return true
            }
            return !cleanedTranscriptText.isEmpty
        }
    }

    func badgeText(for section: LectureExportSection) -> String {
        guard hasContent(for: section) else { return "Empty" }
        switch section {
        case .notes:
            let count = LectureDocumentExporter.wordCount(in: notesMarkdown)
            return count == 1 ? "1 word" : "\(count) words"
        case .summary:
            return "Ready"
        case .transcript:
            if let dur = durationSeconds, dur.isFinite, dur > 0 {
                return LectureDocumentExporter.formatDuration(dur)
            }
            let count = LectureDocumentExporter.wordCount(in: cleanedTranscriptText)
            return count == 1 ? "1 word" : "\(count) words"
        }
    }
}

struct LectureExportOptions: Equatable {
    var format: LectureExportFormat = .pdf
    var includeNotes: Bool = true
    var includeSummary: Bool = true
    var includeTranscript: Bool = true
    var combineIntoSingleDocument: Bool = true
    var includeHeaderMetadata: Bool = true
    var includeTimestamps: Bool = true

    func isIncluded(_ section: LectureExportSection) -> Bool {
        switch section {
        case .notes: return includeNotes
        case .summary: return includeSummary
        case .transcript: return includeTranscript
        }
    }

    mutating func setIncluded(_ included: Bool, for section: LectureExportSection) {
        switch section {
        case .notes: includeNotes = included
        case .summary: includeSummary = included
        case .transcript: includeTranscript = included
        }
    }

    func selectedAvailableSections(for payload: LectureExportPayload) -> [LectureExportSection] {
        LectureExportSection.allCases.filter { isIncluded($0) && payload.hasContent(for: $0) }
    }

    static func defaultOptions(for payload: LectureExportPayload) -> LectureExportOptions {
        LectureExportOptions(
            format: .pdf,
            includeNotes: payload.hasContent(for: .notes),
            includeSummary: payload.hasContent(for: .summary),
            includeTranscript: payload.hasContent(for: .transcript),
            combineIntoSingleDocument: true,
            includeHeaderMetadata: true,
            includeTimestamps: true
        )
    }
}

struct ExportedDocumentArtifact {
    let suggestedFileName: String
    let section: LectureExportSection?
    let data: Data
}

enum LectureExportError: LocalizedError {
    case noSectionsSelected
    case pdfGenerationFailed
    case docxGenerationFailed

    var errorDescription: String? {
        switch self {
        case .noSectionsSelected:
            return "Select at least one non-empty section to export."
        case .pdfGenerationFailed:
            return "Could not generate the PDF document."
        case .docxGenerationFailed:
            return "Could not generate the Word (.docx) document."
        }
    }
}

// MARK: - Exporter Engine (Native AppKit / PDFKit / CoreGraphics, Zero External Deps)

enum LectureDocumentExporter {
    static let pageSize = NSSize(width: 612, height: 792) // US Letter
    static let pageMargin: CGFloat = 54
    private static let footerReserve: CGFloat = 28

    static var printableSize: NSSize {
        NSSize(
            width: pageSize.width - pageMargin * 2,
            height: pageSize.height - pageMargin * 2 - footerReserve
        )
    }

    // Explicit print-safe light sRGB colors so exports stay crisp on white paper even in Dark Mode.
    enum PrintPalette {
        static let inkPrimary = NSColor(srgbRed: 0x11 / 255.0, green: 0x18 / 255.0, blue: 0x27 / 255.0, alpha: 1.0)
        static let inkSecondary = NSColor(srgbRed: 0x4B / 255.0, green: 0x55 / 255.0, blue: 0x63 / 255.0, alpha: 1.0)
        static let inkMuted = NSColor(srgbRed: 0x6B / 255.0, green: 0x72 / 255.0, blue: 0x80 / 255.0, alpha: 1.0)
        static let borderRule = NSColor(srgbRed: 0xD1 / 255.0, green: 0xD5 / 255.0, blue: 0xDB / 255.0, alpha: 1.0)
        static let accentBlue = NSColor(srgbRed: 0x00 / 255.0, green: 0x7A / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
        static let codeBg = NSColor(srgbRed: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0)
        static let calloutBg = NSColor(srgbRed: 0xEF / 255.0, green: 0xF6 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
        static let calloutInk = NSColor(srgbRed: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0, alpha: 1.0)
        static let timestampBg = NSColor(srgbRed: 0xEB / 255.0, green: 0xF3 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
        static let timestampFg = NSColor(srgbRed: 0x00 / 255.0, green: 0x66 / 255.0, blue: 0xCC / 255.0, alpha: 1.0)

        static func highlightBackground(for color: ObsidianMarkdownEngine.HighlightColor) -> NSColor {
            switch color {
            case .defaultYellow, .yellow:
                return NSColor(srgbRed: 0xFF / 255.0, green: 0xF3 / 255.0, blue: 0xA3 / 255.0, alpha: 1.0)
            case .red:
                return NSColor(srgbRed: 0xFF / 255.0, green: 0xD6 / 255.0, blue: 0xD6 / 255.0, alpha: 1.0)
            case .orange:
                return NSColor(srgbRed: 0xFF / 255.0, green: 0xE4 / 255.0, blue: 0xC4 / 255.0, alpha: 1.0)
            case .green:
                return NSColor(srgbRed: 0xD4 / 255.0, green: 0xF5 / 255.0, blue: 0xDC / 255.0, alpha: 1.0)
            case .blue:
                return NSColor(srgbRed: 0xD6 / 255.0, green: 0xEA / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
            case .purple:
                return NSColor(srgbRed: 0xEA / 255.0, green: 0xD8 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
            }
        }
    }

    private static let bodyFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
    private static let bodyBoldFont = NSFont.systemFont(ofSize: 10.5, weight: .bold)
    private static let bodyItalicFont: NSFont = {
        let converted = NSFontManager.shared.convert(bodyFont, toHaveTrait: .italicFontMask)
        return converted
    }()
    private static let bodyBoldItalicFont: NSFont = {
        let converted = NSFontManager.shared.convert(bodyBoldFont, toHaveTrait: .italicFontMask)
        return converted
    }()
    private static let monoFont = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .regular)
    private static let timestampFont = NSFont.monospacedSystemFont(ofSize: 9.0, weight: .medium)

    private static let headingFonts: [Int: NSFont] = [
        1: .systemFont(ofSize: 15.5, weight: .bold),
        2: .systemFont(ofSize: 13.5, weight: .bold),
        3: .systemFont(ofSize: 12.0, weight: .semibold),
        4: .systemFont(ofSize: 11.0, weight: .semibold),
        5: .systemFont(ofSize: 10.5, weight: .semibold),
        6: .systemFont(ofSize: 10.0, weight: .semibold),
    ]

    private static let inlineTimestampRegex = try? NSRegularExpression(
        pattern: #"[ \t]*+\[\d{1,2}:\d{2}(?::\d{2})?\][ \t]*"#,
        options: []
    )

    private static let highlightEmojiPrefixes = ["🔴", "🟠", "🟡", "🟢", "🔵", "🟣"]

    // MARK: - Formatting Helpers

    static func wordCount(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    static func formatDuration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let rounded = seconds.rounded()
        let maxSafe = Double(Int.max).nextDown
        let total = Int(min(rounded, maxSafe))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func sanitizeFileName(_ raw: String, fallback: String = "Lecture") -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
            .union(.controlCharacters)
            .union(CharacterSet(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}\u{2066}\u{2067}\u{2068}\u{2069}"))
        let cleaned = raw
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        if cleaned.isEmpty { return fallback }
        return cleaned.count > 120 ? String(cleaned.prefix(120)).trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
    }

    static func suggestedFileName(
        payload: LectureExportPayload,
        options: LectureExportOptions,
        singleSection: LectureExportSection? = nil
    ) -> String {
        let base = sanitizeFileName(payload.displayTitle)
        if let section = singleSection {
            return "\(base) - \(section.fileSuffix).\(options.format.fileExtension)"
        }
        let selected = options.selectedAvailableSections(for: payload)
        if selected.count == 1 {
            return "\(base) - \(selected[0].fileSuffix).\(options.format.fileExtension)"
        }
        return "\(base).\(options.format.fileExtension)"
    }

    // MARK: - Export Orchestration

    static func exportDocuments(
        payload: LectureExportPayload,
        options: LectureExportOptions
    ) throws -> [ExportedDocumentArtifact] {
        let selected = options.selectedAvailableSections(for: payload)
        guard !selected.isEmpty else {
            throw LectureExportError.noSectionsSelected
        }

        if options.combineIntoSingleDocument || selected.count == 1 {
            let doc = buildAttributedDocument(payload: payload, sections: selected, options: options)
            let data = try serialize(attributedString: doc, format: options.format, title: payload.displayTitle)
            let fileName = suggestedFileName(payload: payload, options: options, singleSection: selected.count == 1 ? selected[0] : nil)
            return [ExportedDocumentArtifact(suggestedFileName: fileName, section: selected.count == 1 ? selected[0] : nil, data: data)]
        }

        var artifacts: [ExportedDocumentArtifact] = []
        for section in selected {
            let doc = buildAttributedDocument(payload: payload, sections: [section], options: options)
            let title = "\(payload.displayTitle) — \(section.title)"
            let data = try serialize(attributedString: doc, format: options.format, title: title)
            let fileName = suggestedFileName(payload: payload, options: options, singleSection: section)
            artifacts.append(ExportedDocumentArtifact(suggestedFileName: fileName, section: section, data: data))
        }
        return artifacts
    }

    static func write(artifacts: [ExportedDocumentArtifact], to destinationURL: URL) throws -> [URL] {
        guard !artifacts.isEmpty else { return [] }
        if artifacts.count == 1 && !isDirectoryURL(destinationURL) {
            try artifacts[0].data.write(to: destinationURL, options: .atomic)
            return [destinationURL]
        }

        let fm = FileManager.default
        if !fm.fileExists(atPath: destinationURL.path) {
            try fm.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        }
        let destStandardized = destinationURL.standardizedFileURL
        let destResolved = destStandardized.resolvingSymlinksInPath().standardizedFileURL
        let existingEntries = (try? fm.contentsOfDirectory(atPath: destStandardized.path)) ?? []
        var usedNames = Set(existingEntries)
        var written: [URL] = []
        for artifact in artifacts {
            let ext = (artifact.suggestedFileName as NSString).pathExtension
            let stem = (artifact.suggestedFileName as NSString).deletingPathExtension
            let sanitizedStem = sanitizeFileName(stem, fallback: "Lecture")
            let sanitizedExt = sanitizeFileName(ext, fallback: "")
            let cleanDesired = sanitizedExt.isEmpty ? sanitizedStem : "\(sanitizedStem).\(sanitizedExt)"
            let safeName = NotesDestination.conflictSafeFileName(
                desired: cleanDesired,
                existingNames: usedNames
            )
            usedNames.insert(safeName)
            let fileURL = destStandardized.appendingPathComponent(safeName).standardizedFileURL
            let fileResolved = fileURL.resolvingSymlinksInPath().standardizedFileURL
            guard fileURL.deletingLastPathComponent().path == destStandardized.path,
                  fileResolved.deletingLastPathComponent().path == destResolved.path else {
                throw NSError(
                    domain: "LectureDocumentExporter",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Refusing to write export outside destination folder."]
                )
            }
            try artifact.data.write(to: fileURL, options: .atomic)
            written.append(fileURL)
        }
        return written
    }

    private static func isDirectoryURL(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            return isDir.boolValue
        }
        return url.hasDirectoryPath
    }

    private static func serialize(
        attributedString: NSAttributedString,
        format: LectureExportFormat,
        title: String
    ) throws -> Data {
        switch format {
        case .pdf:
            return try generatePDF(from: attributedString)
        case .docx:
            return try generateDOCX(from: attributedString, documentTitle: title)
        }
    }

    // MARK: - Attributed Document Builder

    static func buildAttributedDocument(
        payload: LectureExportPayload,
        sections: [LectureExportSection],
        options: LectureExportOptions
    ) -> NSAttributedString {
        let output = NSMutableAttributedString()

        if options.includeHeaderMetadata {
            let titlePara = NSMutableParagraphStyle()
            titlePara.paragraphSpacing = 3
            titlePara.lineHeightMultiple = 1.15
            output.append(NSAttributedString(string: "\(payload.displayTitle)\n", attributes: [
                .font: NSFont.systemFont(ofSize: 20, weight: .bold),
                .foregroundColor: PrintPalette.inkPrimary,
                .paragraphStyle: titlePara,
            ]))

            var metaParts: [String] = []
            if let space = payload.spaceName?.trimmingCharacters(in: .whitespacesAndNewlines), !space.isEmpty {
                metaParts.append(space)
            }
            let df = DateFormatter()
            df.dateStyle = .medium
            df.timeStyle = .none
            metaParts.append(df.string(from: payload.date))
            if let dur = payload.durationSeconds, dur.isFinite, dur > 0 {
                metaParts.append("Duration \(formatDuration(dur))")
            }

            let metaPara = NSMutableParagraphStyle()
            metaPara.paragraphSpacing = 10
            output.append(NSAttributedString(string: "\(metaParts.joined(separator: "  ·  "))\n", attributes: [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .regular),
                .foregroundColor: PrintPalette.inkMuted,
                .paragraphStyle: metaPara,
            ]))

            let rulePara = NSMutableParagraphStyle()
            rulePara.paragraphSpacing = 12
            output.append(NSAttributedString(string: "────────────────────────────────────────────────────────────\n", attributes: [
                .font: NSFont.systemFont(ofSize: 8.5, weight: .regular),
                .foregroundColor: PrintPalette.borderRule,
                .paragraphStyle: rulePara,
            ]))
        }

        for (idx, section) in sections.enumerated() {
            if idx > 0 {
                let spacerPara = NSMutableParagraphStyle()
                spacerPara.paragraphSpacing = 6
                output.append(NSAttributedString(string: "\n", attributes: [
                    .font: NSFont.systemFont(ofSize: 6),
                    .paragraphStyle: spacerPara,
                ]))
            }

            let headingTitle = sections.count > 1 ? "\(idx + 1). \(section.title)" : section.title
            let secPara = NSMutableParagraphStyle()
            secPara.paragraphSpacingBefore = idx > 0 ? 10 : 2
            secPara.paragraphSpacing = 6
            output.append(NSAttributedString(string: "\(headingTitle)\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: PrintPalette.accentBlue,
                .paragraphStyle: secPara,
            ]))

            switch section {
            case .notes:
                output.append(renderObsidianMarkdown(payload.notesMarkdown, includeTimestamps: options.includeTimestamps))
            case .summary:
                output.append(renderObsidianMarkdown(payload.cleanedSummaryMarkdown, includeTimestamps: options.includeTimestamps))
            case .transcript:
                output.append(renderTranscript(payload: payload, includeTimestamps: options.includeTimestamps))
            }
        }

        return output
    }

    // MARK: - Obsidian Markdown → Print-Safe NSAttributedString

    private static func renderObsidianMarkdown(_ markdown: String, includeTimestamps: Bool) -> NSAttributedString {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return NSAttributedString()
        }

        let ns = normalized as NSString
        let doc = ObsidianMarkdownEngine.parse(text: normalized)

        // Group inline tokens by line start using a single two-pointer pass (O(lines + tokens)).
        var tokensByLine: [Int: [ObsidianMarkdownEngine.InlineToken]] = [:]
        let sortedTokens = doc.inlineTokens.sorted {
            if $0.fullRange.location != $1.fullRange.location {
                return $0.fullRange.location < $1.fullRange.location
            }
            return $0.fullRange.length > $1.fullRange.length
        }
        var lineCursor = 0
        for token in sortedTokens {
            let loc = token.fullRange.location
            while lineCursor < doc.lines.count && NSMaxRange(doc.lines[lineCursor].lineRange) < loc {
                lineCursor += 1
            }
            if lineCursor < doc.lines.count {
                let line = doc.lines[lineCursor]
                if loc >= line.lineRange.location && loc <= NSMaxRange(line.lineRange) {
                    tokensByLine[line.lineRange.location, default: []].append(token)
                }
            }
        }

        let out = NSMutableAttributedString()

        for line in doc.lines {
            let lineTokens = (tokensByLine[line.lineRange.location] ?? []).sorted { $0.fullRange.location < $1.fullRange.location }
            let kind = line.blockKind

            switch kind {
            case .frontmatterFence, .frontmatterBody, .commentBlockFence, .commentBlockBody:
                continue

            case let .heading(level, _, contentRange):
                let clamped = max(1, min(level, 6))
                let font = headingFonts[clamped] ?? bodyBoldFont
                let para = NSMutableParagraphStyle()
                para.paragraphSpacingBefore = clamped <= 2 ? 9 : 6
                para.paragraphSpacing = 3
                para.lineHeightMultiple = 1.2
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: font,
                    baseColor: PrintPalette.inkPrimary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para, font: font))

            case let .calloutHeader(type, _, _, _, _, titleRange, depth):
                let style = ObsidianCalloutStyle.style(for: type)
                let indent = CGFloat(max(0, depth)) * 12
                let para = NSMutableParagraphStyle()
                para.headIndent = indent + 10
                para.firstLineHeadIndent = indent + 10
                para.paragraphSpacingBefore = 5
                para.paragraphSpacing = 2
                let headerAttrs: [NSAttributedString.Key: Any] = [
                    .font: bodyBoldFont,
                    .foregroundColor: PrintPalette.calloutInk,
                    .backgroundColor: PrintPalette.calloutBg,
                    .paragraphStyle: para,
                ]
                let trimmedTitleRange = trimmedNSRange(titleRange, in: ns)
                if trimmedTitleRange.length == 0 {
                    out.append(NSAttributedString(string: style.defaultTitle, attributes: headerAttrs))
                } else {
                    out.append(NSAttributedString(string: "\(style.defaultTitle) — ", attributes: headerAttrs))
                    out.append(renderInlineSlice(
                        ns: ns,
                        range: trimmedTitleRange,
                        tokens: lineTokens,
                        baseFont: bodyBoldFont,
                        baseColor: PrintPalette.calloutInk,
                        baseBackground: PrintPalette.calloutBg,
                        paragraphStyle: para,
                        includeTimestamps: includeTimestamps
                    ))
                }
                out.append(newline(para: para, font: bodyBoldFont, bg: PrintPalette.calloutBg))

            case let .calloutBody(_, _, contentRange, depth):
                let indent = CGFloat(max(0, depth)) * 12
                let para = NSMutableParagraphStyle()
                para.headIndent = indent + 10
                para.firstLineHeadIndent = indent + 10
                para.paragraphSpacing = 3
                para.lineHeightMultiple = 1.3
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: bodyFont,
                    baseColor: PrintPalette.inkPrimary,
                    baseBackground: PrintPalette.calloutBg,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para, bg: PrintPalette.calloutBg))

            case .codeFence, .mathFence:
                continue

            case .codeBlockBody, .mathBlockBody:
                let para = NSMutableParagraphStyle()
                para.headIndent = 10
                para.firstLineHeadIndent = 10
                para.paragraphSpacing = 1.5
                para.lineHeightMultiple = 1.2
                let rawLine = ns.substring(with: line.lineRange)
                out.append(NSAttributedString(string: "\(rawLine)\n", attributes: [
                    .font: monoFont,
                    .foregroundColor: PrintPalette.inkPrimary,
                    .backgroundColor: PrintPalette.codeBg,
                    .paragraphStyle: para,
                ]))

            case let .tableHeader(cellRanges):
                let para = makeTableParagraphStyle(columnCount: max(1, cellRanges.count))
                let cellFont = NSFont.systemFont(ofSize: 9.8, weight: .bold)
                for (idx, cellRange) in cellRanges.enumerated() {
                    if idx > 0 {
                        out.append(NSAttributedString(string: "\t", attributes: [
                            .font: cellFont,
                            .foregroundColor: PrintPalette.inkPrimary,
                            .backgroundColor: PrintPalette.codeBg,
                            .paragraphStyle: para,
                        ]))
                    }
                    out.append(renderInlineSlice(
                        ns: ns,
                        range: trimmedNSRange(cellRange, in: ns),
                        tokens: lineTokens,
                        baseFont: cellFont,
                        baseColor: PrintPalette.inkPrimary,
                        baseBackground: PrintPalette.codeBg,
                        paragraphStyle: para,
                        includeTimestamps: includeTimestamps
                    ))
                }
                out.append(newline(para: para, font: cellFont, bg: PrintPalette.codeBg))

            case .tableSeparator:
                continue

            case let .tableRow(cellRanges, _):
                let para = makeTableParagraphStyle(columnCount: max(1, cellRanges.count))
                let cellFont = NSFont.systemFont(ofSize: 9.8, weight: .regular)
                for (idx, cellRange) in cellRanges.enumerated() {
                    if idx > 0 {
                        out.append(NSAttributedString(string: "\t", attributes: [
                            .font: cellFont,
                            .foregroundColor: PrintPalette.inkPrimary,
                            .paragraphStyle: para,
                        ]))
                    }
                    out.append(renderInlineSlice(
                        ns: ns,
                        range: trimmedNSRange(cellRange, in: ns),
                        tokens: lineTokens,
                        baseFont: cellFont,
                        baseColor: PrintPalette.inkPrimary,
                        paragraphStyle: para,
                        includeTimestamps: includeTimestamps
                    ))
                }
                out.append(newline(para: para, font: cellFont))

            case let .blockquote(_, contentRange, depth):
                let indent = CGFloat(max(1, depth)) * 14
                let para = NSMutableParagraphStyle()
                para.headIndent = indent
                para.firstLineHeadIndent = indent
                para.paragraphSpacing = 4
                para.lineHeightMultiple = 1.32
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: bodyItalicFont,
                    baseColor: PrintPalette.inkSecondary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(NSAttributedString(string: "│ ", attributes: [
                    .font: bodyFont,
                    .foregroundColor: PrintPalette.borderRule,
                    .paragraphStyle: para,
                ]))
                out.append(content)
                out.append(newline(para: para))

            case let .checklist(indentWidth, _, _, statusChar, isChecked, contentRange):
                let indent = CGFloat(indentWidth) * 8 + 4
                let para = NSMutableParagraphStyle()
                para.firstLineHeadIndent = indent
                para.headIndent = indent + 14
                para.paragraphSpacing = 3
                para.lineHeightMultiple = 1.3
                let symbol: String
                let shouldStrike: Bool
                switch statusChar {
                case "x", "X": symbol = "☑ "; shouldStrike = true
                case "-": symbol = "☒ "; shouldStrike = true
                case "?": symbol = "❓ "; shouldStrike = false
                case ">": symbol = "➤ "; shouldStrike = false
                case "!": symbol = "⚠ "; shouldStrike = false
                default: symbol = isChecked ? "☑ " : "☐ "; shouldStrike = isChecked
                }
                let textColor = shouldStrike ? PrintPalette.inkMuted : PrintPalette.inkPrimary
                out.append(NSAttributedString(string: symbol, attributes: [
                    .font: bodyFont,
                    .foregroundColor: shouldStrike ? PrintPalette.accentBlue : PrintPalette.inkSecondary,
                    .paragraphStyle: para,
                ]))
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: bodyFont,
                    baseColor: textColor,
                    strikethrough: shouldStrike,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para))

            case let .unorderedList(indentWidth, _, contentRange):
                let indent = CGFloat(indentWidth) * 8 + 4
                let para = NSMutableParagraphStyle()
                para.firstLineHeadIndent = indent
                para.headIndent = indent + 12
                para.paragraphSpacing = 3
                para.lineHeightMultiple = 1.3
                out.append(NSAttributedString(string: "•  ", attributes: [
                    .font: bodyBoldFont,
                    .foregroundColor: PrintPalette.inkSecondary,
                    .paragraphStyle: para,
                ]))
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: bodyFont,
                    baseColor: PrintPalette.inkPrimary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para))

            case let .orderedList(indentWidth, number, delimiter, _, contentRange):
                let indent = CGFloat(indentWidth) * 8 + 4
                let para = NSMutableParagraphStyle()
                para.firstLineHeadIndent = indent
                para.headIndent = indent + 16
                para.paragraphSpacing = 3
                para.lineHeightMultiple = 1.3
                out.append(NSAttributedString(string: "\(number)\(delimiter) ", attributes: [
                    .font: bodyFont,
                    .foregroundColor: PrintPalette.inkSecondary,
                    .paragraphStyle: para,
                ]))
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: bodyFont,
                    baseColor: PrintPalette.inkPrimary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para))

            case let .footnoteDefinition(labelRange, contentRange):
                let para = NSMutableParagraphStyle()
                para.paragraphSpacing = 2.5
                let label = ns.substring(with: labelRange)
                let labelPrefix = label.hasSuffix(":") ? "\(label) " : "\(label): "
                out.append(NSAttributedString(string: labelPrefix, attributes: [
                    .font: NSFont.systemFont(ofSize: 9.0, weight: .semibold),
                    .foregroundColor: PrintPalette.inkMuted,
                    .paragraphStyle: para,
                ]))
                let content = renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: lineTokens,
                    baseFont: NSFont.systemFont(ofSize: 9.0, weight: .regular),
                    baseColor: PrintPalette.inkSecondary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para))

            case .horizontalRule:
                let para = NSMutableParagraphStyle()
                para.paragraphSpacingBefore = 5
                para.paragraphSpacing = 5
                out.append(NSAttributedString(string: "────────────────────────────────────────────────────────────\n", attributes: [
                    .font: NSFont.systemFont(ofSize: 8),
                    .foregroundColor: PrintPalette.borderRule,
                    .paragraphStyle: para,
                ]))

            case .paragraph:
                let rawLine = ns.substring(with: line.lineRange)
                if rawLine.trimmingCharacters(in: .whitespaces).isEmpty {
                    let para = NSMutableParagraphStyle()
                    para.paragraphSpacing = 3
                    out.append(NSAttributedString(string: "\n", attributes: [
                        .font: NSFont.systemFont(ofSize: 6),
                        .paragraphStyle: para,
                    ]))
                    continue
                }
                let para = NSMutableParagraphStyle()
                para.paragraphSpacing = 4.5
                para.lineHeightMultiple = 1.35
                let content = renderInlineSlice(
                    ns: ns,
                    range: line.lineRange,
                    tokens: lineTokens,
                    baseFont: bodyFont,
                    baseColor: PrintPalette.inkPrimary,
                    paragraphStyle: para,
                    includeTimestamps: includeTimestamps
                )
                out.append(content)
                out.append(newline(para: para))
            }
        }

        return out
    }

    private static func renderInlineSlice(
        ns: NSString,
        range: NSRange,
        tokens: [ObsidianMarkdownEngine.InlineToken],
        baseFont: NSFont,
        baseColor: NSColor,
        baseBackground: NSColor? = nil,
        strikethrough: Bool = false,
        paragraphStyle: NSParagraphStyle,
        includeTimestamps: Bool
    ) -> NSAttributedString {
        guard range.location >= 0, NSMaxRange(range) <= ns.length, range.length > 0 else {
            return NSAttributedString()
        }

        let result = NSMutableAttributedString()
        var baseAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: baseColor,
            .paragraphStyle: paragraphStyle,
        ]
        if let baseBackground {
            baseAttrs[.backgroundColor] = baseBackground
        }
        if strikethrough {
            baseAttrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }

        let relevant = tokens
            .filter { $0.fullRange.location >= range.location && NSMaxRange($0.fullRange) <= NSMaxRange(range) }
            .sorted {
                if $0.fullRange.location != $1.fullRange.location {
                    return $0.fullRange.location < $1.fullRange.location
                }
                return $0.fullRange.length > $1.fullRange.length
            }

        var cursor = range.location
        for token in relevant {
            let full = token.fullRange
            if full.location < cursor { continue }
            if full.location > cursor {
                let plainRange = NSRange(location: cursor, length: full.location - cursor)
                result.append(NSAttributedString(string: ns.substring(with: plainRange), attributes: baseAttrs))
            }

            switch token {
            case let .escapedChar(_, _, charRange):
                result.append(NSAttributedString(string: ns.substring(with: charRange), attributes: baseAttrs))

            case let .inlineCode(_, _, contentRange, _):
                var attrs = baseAttrs
                attrs[.font] = monoFont
                attrs[.backgroundColor] = PrintPalette.codeBg
                result.append(NSAttributedString(string: ns.substring(with: contentRange), attributes: attrs))

            case let .inlineMath(_, _, contentRange, _):
                var attrs = baseAttrs
                attrs[.font] = bodyItalicFont
                attrs[.backgroundColor] = PrintPalette.codeBg
                result.append(NSAttributedString(string: ns.substring(with: contentRange), attributes: attrs))

            case .inlineComment:
                break // Hide Obsidian comments in exports

            case let .highlight(_, _, contentRange, _, color):
                var attrs = baseAttrs
                attrs[.backgroundColor] = PrintPalette.highlightBackground(for: color)
                attrs[.foregroundColor] = PrintPalette.inkPrimary
                var text = ns.substring(with: contentRange)
                for emoji in highlightEmojiPrefixes where text.hasPrefix(emoji) {
                    text = String(text.dropFirst(emoji.count))
                    break
                }
                result.append(NSAttributedString(string: text, attributes: attrs))

            case let .wikilink(_, _, displayRange, _, target, isEmbed):
                var attrs = baseAttrs
                attrs[.foregroundColor] = PrintPalette.accentBlue
                let display = ns.substring(with: displayRange).trimmingCharacters(in: .whitespacesAndNewlines)
                let label = display.isEmpty ? target : display
                result.append(NSAttributedString(string: isEmbed ? "[\(label)]" : label, attributes: attrs))

            case let .link(_, _, labelRange, _, urlString):
                var attrs = baseAttrs
                attrs[.foregroundColor] = PrintPalette.accentBlue
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                let encoded = urlString.replacingOccurrences(of: " ", with: "%20")
                if let url = URL(string: encoded) ?? URL(string: urlString),
                   let scheme = url.scheme?.lowercased() {
                    if scheme == "mailto" {
                        let recipient = url.absoluteString.dropFirst("mailto:".count).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !recipient.isEmpty {
                            attrs[.link] = url
                        }
                    } else if (scheme == "http" || scheme == "https"),
                              let host = url.host,
                              !host.isEmpty {
                        attrs[.link] = url
                    }
                }
                result.append(NSAttributedString(string: ns.substring(with: labelRange), attributes: attrs))

            case let .footnoteRef(_, _, labelRange, _):
                var attrs = baseAttrs
                attrs[.font] = NSFont.systemFont(ofSize: 8.5, weight: .medium)
                attrs[.foregroundColor] = PrintPalette.inkMuted
                attrs[.baselineOffset] = 3
                result.append(NSAttributedString(string: "[\(ns.substring(with: labelRange))]", attributes: attrs))

            case let .timestamp(fullRange, _):
                if includeTimestamps {
                    var attrs = baseAttrs
                    attrs[.font] = timestampFont
                    attrs[.foregroundColor] = PrintPalette.timestampFg
                    attrs[.backgroundColor] = PrintPalette.timestampBg
                    result.append(NSAttributedString(string: ns.substring(with: fullRange), attributes: attrs))
                }

            case let .tag(fullRange, _):
                var attrs = baseAttrs
                attrs[.foregroundColor] = PrintPalette.accentBlue
                result.append(NSAttributedString(string: ns.substring(with: fullRange), attributes: attrs))

            case let .boldItalic(_, _, contentRange, _):
                result.append(renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: relevant,
                    baseFont: deriveFont(from: baseFont, bold: true, italic: true),
                    baseColor: baseColor,
                    baseBackground: baseBackground,
                    strikethrough: strikethrough,
                    paragraphStyle: paragraphStyle,
                    includeTimestamps: includeTimestamps
                ))

            case let .bold(_, _, contentRange, _):
                result.append(renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: relevant,
                    baseFont: deriveFont(from: baseFont, bold: true, italic: false),
                    baseColor: baseColor,
                    baseBackground: baseBackground,
                    strikethrough: strikethrough,
                    paragraphStyle: paragraphStyle,
                    includeTimestamps: includeTimestamps
                ))

            case let .italic(_, _, contentRange, _):
                result.append(renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: relevant,
                    baseFont: deriveFont(from: baseFont, bold: false, italic: true),
                    baseColor: baseColor,
                    baseBackground: baseBackground,
                    strikethrough: strikethrough,
                    paragraphStyle: paragraphStyle,
                    includeTimestamps: includeTimestamps
                ))

            case let .strikethrough(_, _, contentRange, _):
                result.append(renderInlineSlice(
                    ns: ns,
                    range: contentRange,
                    tokens: relevant,
                    baseFont: baseFont,
                    baseColor: PrintPalette.inkMuted,
                    baseBackground: baseBackground,
                    strikethrough: true,
                    paragraphStyle: paragraphStyle,
                    includeTimestamps: includeTimestamps
                ))
            }

            cursor = NSMaxRange(full)
        }

        if cursor < NSMaxRange(range) {
            let tailRange = NSRange(location: cursor, length: NSMaxRange(range) - cursor)
            result.append(NSAttributedString(string: ns.substring(with: tailRange), attributes: baseAttrs))
        }

        return result
    }

    private static func deriveFont(from base: NSFont, bold: Bool, italic: Bool) -> NSFont {
        let existingTraits = NSFontManager.shared.traits(of: base)
        let wantBold = bold || existingTraits.contains(.boldFontMask)
        let wantItalic = italic || existingTraits.contains(.italicFontMask)
        if base.pointSize == bodyFont.pointSize {
            if wantBold && wantItalic { return bodyBoldItalicFont }
            if wantBold { return bodyBoldFont }
            if wantItalic { return bodyItalicFont }
            return base
        }
        var font = base
        if bold {
            font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        }
        if italic {
            font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        }
        return font
    }

    private static func makeTableParagraphStyle(columnCount: Int) -> NSMutableParagraphStyle {
        let para = NSMutableParagraphStyle()
        let colWidth = max(60, printableSize.width / CGFloat(max(1, columnCount)))
        para.tabStops = (1..<columnCount).map {
            NSTextTab(textAlignment: .left, location: CGFloat($0) * colWidth, options: [:])
        }
        para.paragraphSpacing = 3
        para.lineHeightMultiple = 1.2
        return para
    }

    private static func trimmedNSRange(_ range: NSRange, in ns: NSString) -> NSRange {
        guard range.location >= 0, NSMaxRange(range) <= ns.length, range.length > 0 else {
            return NSRange(location: range.location, length: 0)
        }
        var start = range.location
        var end = NSMaxRange(range)
        let ws = CharacterSet.whitespacesAndNewlines
        while start < end, let scalar = Unicode.Scalar(ns.character(at: start)), ws.contains(scalar) {
            start += 1
        }
        while end > start, let scalar = Unicode.Scalar(ns.character(at: end - 1)), ws.contains(scalar) {
            end -= 1
        }
        return NSRange(location: start, length: end - start)
    }

    private static func newline(para: NSParagraphStyle, font: NSFont = bodyFont, bg: NSColor? = nil) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: para,
        ]
        if let bg { attrs[.backgroundColor] = bg }
        return NSAttributedString(string: "\n", attributes: attrs)
    }

    // MARK: - Transcript Rendering

    private static func renderTranscript(payload: LectureExportPayload, includeTimestamps: Bool) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let para = NSMutableParagraphStyle()
        para.paragraphSpacing = 5.5
        para.lineHeightMultiple = 1.38

        if includeTimestamps, let segments = payload.timedTranscriptSegments, !segments.isEmpty {
            for seg in segments {
                let text = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                let stamp = "[\(formatDuration(seg.start))]"
                out.append(NSAttributedString(string: stamp, attributes: [
                    .font: timestampFont,
                    .foregroundColor: PrintPalette.timestampFg,
                    .backgroundColor: PrintPalette.timestampBg,
                    .paragraphStyle: para,
                ]))
                out.append(NSAttributedString(string: "  \(text)\n", attributes: [
                    .font: bodyFont,
                    .foregroundColor: PrintPalette.inkPrimary,
                    .paragraphStyle: para,
                ]))
            }
            let body = payload.cleanedTranscriptText
            if !body.isEmpty && !segmentsCoverTranscript(segments, transcript: body) {
                out.append(NSAttributedString(string: "\n", attributes: [
                    .font: bodyFont,
                    .foregroundColor: PrintPalette.inkPrimary,
                    .paragraphStyle: para,
                ]))
                appendTranscriptParagraphs(body, to: out, paragraphStyle: para)
            }
            return out
        }

        var text = payload.cleanedTranscriptText
        if !includeTimestamps {
            if text.isEmpty, let segments = payload.timedTranscriptSegments, !segments.isEmpty {
                text = segments
                    .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
            }
            if let regex = inlineTimestampRegex {
                let fullRange = NSRange(location: 0, length: (text as NSString).length)
                text = regex.stringByReplacingMatches(in: text, options: [], range: fullRange, withTemplate: " ")
            }
        }
        appendTranscriptParagraphs(text, to: out, paragraphStyle: para)
        return out
    }

    private static func appendTranscriptParagraphs(
        _ text: String,
        to out: NSMutableAttributedString,
        paragraphStyle: NSMutableParagraphStyle
    ) {
        let paragraphs = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        for line in paragraphs {
            out.append(NSAttributedString(string: "\(line)\n", attributes: [
                .font: bodyFont,
                .foregroundColor: PrintPalette.inkPrimary,
                .paragraphStyle: paragraphStyle,
            ]))
        }
    }

    private static func segmentsCoverTranscript(
        _ segments: [TranscriptTimedSegment],
        transcript: String
    ) -> Bool {
        let body = normalizedTranscriptKey(transcript)
        guard !body.isEmpty else { return true }
        let joined = normalizedTranscriptKey(segments.map(\.text).joined(separator: " "))
        return joined == body || joined.contains(body) || body.contains(joined)
    }

    private static func normalizedTranscriptKey(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Pagination & Native PDF / DOCX Serialization

    private static func paginate(
        attributedString: NSAttributedString
    ) -> (storage: NSTextStorage, layoutManager: NSLayoutManager, containers: [NSTextContainer]) {
        let storage = NSTextStorage(attributedString: attributedString)
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)

        var containers: [NSTextContainer] = []
        var glyphIndex = 0
        let totalGlyphs = layoutManager.numberOfGlyphs

        repeat {
            let tc = NSTextContainer(size: printableSize)
            tc.lineFragmentPadding = 0
            layoutManager.addTextContainer(tc)

            let range = layoutManager.glyphRange(for: tc)
            if range.length == 0 {
                if containers.isEmpty {
                    containers.append(tc)
                } else {
                    layoutManager.removeTextContainer(at: layoutManager.textContainers.count - 1)
                }
                break
            }
            containers.append(tc)
            glyphIndex = NSMaxRange(range)
        } while glyphIndex < totalGlyphs

        return (storage: storage, layoutManager: layoutManager, containers: containers)
    }

    static func estimatedPageCount(for attributedString: NSAttributedString) -> Int {
        let (storage, _, containers) = paginate(attributedString: attributedString)
        _ = storage
        return max(1, containers.count)
    }

    static func generatePDF(
        from attributedString: NSAttributedString,
        footerLeft: String = "Generated by Wondernotes"
    ) throws -> Data {
        let (storage, layoutManager, containers) = paginate(attributedString: attributedString)
        let totalPages = max(1, containers.count)

        let pdfData = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw LectureExportError.pdfGenerationFailed
        }

        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8.5, weight: .regular),
            .foregroundColor: PrintPalette.inkMuted,
        ]

        for (index, container) in containers.enumerated() {
            ctx.beginPDFPage(nil)
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx

            ctx.translateBy(x: 0, y: pageSize.height)
            ctx.scaleBy(x: 1, y: -1)

            // Explicit white page background for PDF viewers
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: pageSize))

            let glyphRange = layoutManager.glyphRange(for: container)
            let origin = NSPoint(x: pageMargin, y: pageMargin)
            if glyphRange.length > 0 {
                layoutManager.drawBackground(forGlyphRange: glyphRange, at: origin)
                layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: origin)
            }

            // Hairline rule + footer
            let ruleY = pageSize.height - pageMargin - 16
            ctx.setStrokeColor(PrintPalette.borderRule.cgColor)
            ctx.setLineWidth(0.5)
            ctx.move(to: CGPoint(x: pageMargin, y: ruleY))
            ctx.addLine(to: CGPoint(x: pageSize.width - pageMargin, y: ruleY))
            ctx.strokePath()

            let leftStr = NSAttributedString(string: footerLeft, attributes: footerAttrs)
            leftStr.draw(at: NSPoint(x: pageMargin, y: ruleY + 5))

            let rightStr = NSAttributedString(string: "Page \(index + 1) of \(totalPages)", attributes: footerAttrs)
            rightStr.draw(at: NSPoint(x: pageSize.width - pageMargin - rightStr.size().width, y: ruleY + 5))

            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }

        ctx.closePDF()
        _ = storage
        guard pdfData.length > 0 else {
            throw LectureExportError.pdfGenerationFailed
        }
        return pdfData as Data
    }

    static func generateDOCX(from attributedString: NSAttributedString, documentTitle: String) throws -> Data {
        let range = NSRange(location: 0, length: attributedString.length)
        do {
            let data = try attributedString.data(
                from: range,
                documentAttributes: [
                    .documentType: NSAttributedString.DocumentType.officeOpenXML,
                    .title: documentTitle,
                ]
            )
            guard data.count > 2 else {
                throw LectureExportError.docxGenerationFailed
            }
            return data
        } catch {
            throw LectureExportError.docxGenerationFailed
        }
    }
}
