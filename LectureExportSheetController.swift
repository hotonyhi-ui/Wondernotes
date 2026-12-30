import AppKit
import Foundation

// MARK: - Local Themed Helpers

private func exportSheetResolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
    var resolved = color.cgColor
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.cgColor
    }
    return resolved
}

private final class ExportSheetSurfaceView: NSView {
    private let fillColor: NSColor
    private let borderColor: NSColor?
    private let cornerRadiusValue: CGFloat

    init(fillColor: NSColor, borderColor: NSColor? = nil, cornerRadius: CGFloat = 0) {
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.cornerRadiusValue = cornerRadius
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        if borderColor != nil {
            layer?.borderWidth = 1
        }
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColors() {
        layer?.backgroundColor = exportSheetResolvedCGColor(fillColor, for: self)
        if let borderColor {
            layer?.borderColor = exportSheetResolvedCGColor(borderColor, for: self)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

private final class ExportBadgePillView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var bgColor: NSColor = MainWindowTheme.bgCanvas
    private var fgColor: NSColor = .secondaryLabelColor

    init(truncatesMiddle: Bool = false) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        if truncatesMiddle {
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2.5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.5),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(truncatesMiddle ? .defaultLow : .required, for: .horizontal)
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(text: String, background: NSColor, foreground: NSColor) {
        label.stringValue = text
        bgColor = background
        fgColor = foreground
        updateColors()
    }

    private func updateColors() {
        layer?.backgroundColor = exportSheetResolvedCGColor(bgColor, for: self)
        label.textColor = fgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

private final class WhitePaperPreviewView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let metaLabel = NSTextField(labelWithString: "")
    private let sectionsStack = NSStackView()
    private let footerLeft = NSTextField(labelWithString: "Wondernotes")
    private let footerRight = NSTextField(labelWithString: "Page 1 of 1")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(srgbRed: 0.85, green: 0.87, blue: 0.90, alpha: 1.0).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.08
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -2)

        titleLabel.font = .systemFont(ofSize: 11, weight: .bold)
        titleLabel.textColor = LectureDocumentExporter.PrintPalette.inkPrimary
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        metaLabel.font = .systemFont(ofSize: 8.5, weight: .regular)
        metaLabel.textColor = LectureDocumentExporter.PrintPalette.inkMuted
        metaLabel.lineBreakMode = .byTruncatingTail
        metaLabel.translatesAutoresizingMaskIntoConstraints = false

        let rule = NSView()
        rule.translatesAutoresizingMaskIntoConstraints = false
        rule.wantsLayer = true
        rule.layer?.backgroundColor = NSColor(srgbRed: 0.90, green: 0.91, blue: 0.93, alpha: 1.0).cgColor

        sectionsStack.orientation = .vertical
        sectionsStack.alignment = .leading
        sectionsStack.spacing = 8
        sectionsStack.translatesAutoresizingMaskIntoConstraints = false

        footerLeft.font = .systemFont(ofSize: 7.5, weight: .regular)
        footerLeft.textColor = LectureDocumentExporter.PrintPalette.inkMuted
        footerLeft.translatesAutoresizingMaskIntoConstraints = false

        footerRight.font = .systemFont(ofSize: 7.5, weight: .medium)
        footerRight.textColor = LectureDocumentExporter.PrintPalette.inkMuted
        footerRight.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel)
        addSubview(metaLabel)
        addSubview(rule)
        addSubview(sectionsStack)
        addSubview(footerLeft)
        addSubview(footerRight)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),

            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),

            rule.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            rule.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            rule.topAnchor.constraint(equalTo: metaLabel.bottomAnchor, constant: 7),
            rule.heightAnchor.constraint(equalToConstant: 1),

            sectionsStack.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            sectionsStack.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            sectionsStack.topAnchor.constraint(equalTo: rule.bottomAnchor, constant: 9),
            sectionsStack.bottomAnchor.constraint(lessThanOrEqualTo: footerLeft.topAnchor, constant: -8),

            footerLeft.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            footerLeft.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),

            footerRight.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            footerRight.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(payload: LectureExportPayload, options: LectureExportOptions) {
        let selected = options.selectedAvailableSections(for: payload)

        titleLabel.isHidden = !options.includeHeaderMetadata
        metaLabel.isHidden = !options.includeHeaderMetadata
        titleLabel.stringValue = payload.displayTitle

        var metaParts: [String] = []
        if let space = payload.spaceName?.trimmingCharacters(in: .whitespacesAndNewlines), !space.isEmpty {
            metaParts.append(space)
        }
        let df = DateFormatter()
        df.dateStyle = .medium
        metaParts.append(df.string(from: payload.date))
        metaLabel.stringValue = metaParts.joined(separator: "  ·  ")

        for view in sectionsStack.arrangedSubviews {
            sectionsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        if selected.isEmpty {
            let emptyLabel = NSTextField(wrappingLabelWithString: L10n.tr("export.preview.select_section"))
            emptyLabel.font = .systemFont(ofSize: 9.5, weight: .regular)
            emptyLabel.textColor = LectureDocumentExporter.PrintPalette.inkMuted
            sectionsStack.addArrangedSubview(emptyLabel)
            footerRight.stringValue = L10n.tr("export.preview.zero_pages")
            return
        }

        for (idx, section) in selected.enumerated() {
            let localizedSectionTitle = exportLocalizedSectionTitle(section)
            let heading = NSTextField(labelWithString: selected.count > 1 ? "\(idx + 1). \(localizedSectionTitle)" : localizedSectionTitle)
            heading.font = .systemFont(ofSize: 9, weight: .bold)
            heading.textColor = LectureDocumentExporter.PrintPalette.accentBlue

            let snippetText = previewSnippet(for: section, payload: payload, includeTimestamps: options.includeTimestamps)
            let snippet = NSTextField(wrappingLabelWithString: snippetText)
            snippet.font = .systemFont(ofSize: 8, weight: .regular)
            snippet.textColor = LectureDocumentExporter.PrintPalette.inkSecondary
            snippet.maximumNumberOfLines = 2
            snippet.lineBreakMode = .byTruncatingTail

            let block = NSStackView(views: [heading, snippet])
            block.orientation = .vertical
            block.alignment = .leading
            block.spacing = 2
            block.translatesAutoresizingMaskIntoConstraints = false
            sectionsStack.addArrangedSubview(block)
            block.widthAnchor.constraint(equalTo: sectionsStack.widthAnchor).isActive = true
        }

        if !options.combineIntoSingleDocument && selected.count > 1 {
            footerRight.stringValue = L10n.tr("export.preview.separate_files", selected.count)
        } else {
            let doc = LectureDocumentExporter.buildAttributedDocument(payload: payload, sections: selected, options: options)
            let pages = LectureDocumentExporter.estimatedPageCount(for: doc)
            footerRight.stringValue = pages == 1
                ? L10n.tr("export.preview.page_1_of_1")
                : L10n.tr("export.preview.page_1_of_n", pages)
        }
    }

    private func previewSnippet(
        for section: LectureExportSection,
        payload: LectureExportPayload,
        includeTimestamps: Bool
    ) -> String {
        let raw: String
        switch section {
        case .notes:
            raw = payload.notesMarkdown
        case .summary:
            raw = payload.cleanedSummaryMarkdown
        case .transcript:
            if includeTimestamps,
               let first = payload.timedTranscriptSegments?.first(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                let body = payload.cleanedTranscriptText
                if body.isEmpty {
                    return "[\(LectureDocumentExporter.formatDuration(first.start))] \(first.text)"
                }
                let joined = payload.timedTranscriptSegments?.map(\.text).joined(separator: " ") ?? ""
                let normalizedBody = body.lowercased().replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                let normalizedJoined = joined.lowercased().replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                if normalizedJoined.contains(normalizedBody) || normalizedBody.contains(normalizedJoined) {
                    return "[\(LectureDocumentExporter.formatDuration(first.start))] \(first.text)"
                }
                raw = body
            } else if !payload.cleanedTranscriptText.isEmpty {
                raw = payload.cleanedTranscriptText
            } else {
                raw = payload.timedTranscriptSegments?.map(\.text).joined(separator: " ") ?? ""
            }
        }
        let cleaned = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.count > 110 ? String(cleaned.prefix(110)) + "…" : cleaned
    }
}

private func exportLocalizedSectionTitle(_ section: LectureExportSection) -> String {
    switch section {
    case .notes: return L10n.tr("export.section.notes")
    case .summary: return L10n.tr("export.section.summary")
    case .transcript: return L10n.tr("export.section.transcript")
    }
}

private func exportLocalizedFormatTitle(_ format: LectureExportFormat) -> String {
    switch format {
    case .pdf: return L10n.tr("export.format.pdf")
    case .docx: return L10n.tr("export.format.word_docx")
    }
}

private func exportLocalizedButtonTitle(_ format: LectureExportFormat) -> String {
    switch format {
    case .pdf: return L10n.tr("export.button.pdf")
    case .docx: return L10n.tr("export.button.word")
    }
}

// MARK: - Unified Export Sheet Controller (Option A)

final class LectureExportSheetController: NSWindowController {
    private static let sheetSize = NSSize(width: 580, height: 452)

    private let payload: LectureExportPayload
    private(set) var currentOptions: LectureExportOptions
    private let onConfirmExport: (LectureExportOptions) -> Void

    private var headerTitleLabel: NSTextField?
    private var formatCaptionLabel: NSTextField?
    private var sectionsCaptionLabel: NSTextField?
    private var optionsCaptionLabel: NSTextField?
    private var previewCaptionLabel: NSTextField?
    private var shortcutTextLabel: NSTextField?
    private var cancelButton: NSButton?
    private var formatSegmented: NSSegmentedControl!
    private var sectionCheckboxes: [LectureExportSection: NSButton] = [:]
    private var sectionBadges: [LectureExportSection: ExportBadgePillView] = [:]
    private var combineCheckbox: NSButton!
    private var headerMetadataCheckbox: NSButton!
    private var timestampsCheckbox: NSButton!
    private var previewCard: WhitePaperPreviewView!
    private var filenamePill: ExportBadgePillView!
    private var exportButton: NSButton!
    private var languageChangeObserver: NSObjectProtocol?

    init(
        payload: LectureExportPayload,
        initialOptions: LectureExportOptions? = nil,
        onConfirmExport: @escaping (LectureExportOptions) -> Void
    ) {
        self.payload = payload
        self.currentOptions = initialOptions ?? LectureExportOptions.defaultOptions(for: payload)
        self.onConfirmExport = onConfirmExport
        super.init(window: nil)
        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
    }

    deinit {
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadWindow() {
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.sheetSize),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.tr("export.title")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false
        win.backgroundColor = MainWindowTheme.bgCanvas

        let root = buildContentView()
        win.contentView = root
        self.window = win
        syncControlsFromState()
    }

    func refreshLocalization() {
        guard isWindowLoaded else { return }
        window?.title = L10n.tr("export.title")
        headerTitleLabel?.stringValue = L10n.tr("export.title")
        formatCaptionLabel?.stringValue = L10n.tr("export.caption.format")
        sectionsCaptionLabel?.stringValue = L10n.tr("export.caption.sections")
        optionsCaptionLabel?.stringValue = L10n.tr("export.caption.options")
        previewCaptionLabel?.stringValue = L10n.tr("export.caption.preview")
        shortcutTextLabel?.stringValue = L10n.tr("export.quick_export")
        cancelButton?.title = L10n.tr("common.cancel")
        for (idx, format) in LectureExportFormat.allCases.enumerated() {
            formatSegmented.setLabel(exportLocalizedFormatTitle(format), forSegment: idx)
        }
        for section in LectureExportSection.allCases {
            sectionCheckboxes[section]?.title = exportLocalizedSectionTitle(section)
        }
        combineCheckbox.title = L10n.tr("export.option.combine")
        headerMetadataCheckbox.title = L10n.tr("export.option.header_date")
        timestampsCheckbox.title = L10n.tr("export.option.timestamps")
        syncControlsFromState()
    }

    func ensureWindowLoaded() -> NSWindow {
        if !isWindowLoaded || window == nil {
            loadWindow()
        }
        return window!
    }

    func buildSheetWindowForTesting() -> NSWindow {
        ensureWindowLoaded()
    }

    private func buildContentView() -> NSView {
        let root = ExportSheetSurfaceView(fillColor: MainWindowTheme.bgCanvas)
        root.translatesAutoresizingMaskIntoConstraints = true
        root.frame = NSRect(origin: .zero, size: Self.sheetSize)

        // Header
        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        let titleLabel = NSTextField(labelWithString: L10n.tr("export.title"))
        titleLabel.font = .systemFont(ofSize: 15, weight: .bold)
        titleLabel.textColor = .labelColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerTitleLabel = titleLabel

        let subtitleLabel = NSTextField(labelWithString: payload.displayTitle)
        subtitleLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        header.addSubview(titleLabel)
        header.addSubview(subtitleLabel)
        root.addSubview(header)

        let headerDivider = ExportSheetSurfaceView(fillColor: MainWindowTheme.borderSubtle)
        root.addSubview(headerDivider)

        // Left Column (Controls)
        let leftColumn = NSStackView()
        leftColumn.orientation = .vertical
        leftColumn.alignment = .leading
        leftColumn.spacing = 14
        leftColumn.translatesAutoresizingMaskIntoConstraints = false

        // FORMAT
        let formatCaption = makeCaption(L10n.tr("export.caption.format"))
        formatCaptionLabel = formatCaption
        formatSegmented = NSSegmentedControl(
            labels: LectureExportFormat.allCases.map(exportLocalizedFormatTitle),
            trackingMode: .selectOne,
            target: self,
            action: #selector(handleFormatChanged(_:))
        )
        formatSegmented.controlSize = .regular
        formatSegmented.translatesAutoresizingMaskIntoConstraints = false
        formatSegmented.segmentDistribution = .fillEqually
        let formatGroup = makeVerticalGroup([formatCaption, formatSegmented], spacing: 6)
        leftColumn.addArrangedSubview(formatGroup)
        formatGroup.widthAnchor.constraint(equalTo: leftColumn.widthAnchor).isActive = true
        formatSegmented.widthAnchor.constraint(equalTo: formatGroup.widthAnchor).isActive = true

        // INCLUDE SECTIONS
        let sectionsCaption = makeCaption(L10n.tr("export.caption.sections"))
        sectionsCaptionLabel = sectionsCaption
        let sectionsCard = ExportSheetSurfaceView(
            fillColor: MainWindowTheme.bgDrawer,
            borderColor: MainWindowTheme.borderSubtle,
            cornerRadius: 8
        )
        let sectionsList = NSStackView()
        sectionsList.orientation = .vertical
        sectionsList.alignment = .leading
        sectionsList.spacing = 8
        sectionsList.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        sectionsList.translatesAutoresizingMaskIntoConstraints = false
        sectionsCard.addSubview(sectionsList)
        NSLayoutConstraint.activate([
            sectionsList.leadingAnchor.constraint(equalTo: sectionsCard.leadingAnchor),
            sectionsList.trailingAnchor.constraint(equalTo: sectionsCard.trailingAnchor),
            sectionsList.topAnchor.constraint(equalTo: sectionsCard.topAnchor),
            sectionsList.bottomAnchor.constraint(equalTo: sectionsCard.bottomAnchor),
        ])

        for (idx, section) in LectureExportSection.allCases.enumerated() {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false

            let checkbox = NSButton(checkboxWithTitle: exportLocalizedSectionTitle(section), target: self, action: #selector(handleSectionToggle(_:)))
            checkbox.tag = idx
            checkbox.font = .systemFont(ofSize: 12, weight: .medium)
            checkbox.setContentHuggingPriority(.defaultLow, for: .horizontal)
            sectionCheckboxes[section] = checkbox

            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)

            let badge = ExportBadgePillView()
            let available = payload.hasContent(for: section)
            if available && section == .summary {
                badge.configure(
                    text: payload.badgeText(for: section),
                    background: NSColor.systemGreen.withAlphaComponent(0.14),
                    foreground: NSColor.systemGreen
                )
            } else {
                badge.configure(
                    text: payload.badgeText(for: section),
                    background: MainWindowTheme.bgCanvas,
                    foreground: available ? .secondaryLabelColor : .tertiaryLabelColor
                )
            }
            sectionBadges[section] = badge

            row.addArrangedSubview(checkbox)
            row.addArrangedSubview(spacer)
            row.addArrangedSubview(badge)
            sectionsList.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: sectionsList.widthAnchor, constant: -20).isActive = true
        }

        let sectionsGroup = makeVerticalGroup([sectionsCaption, sectionsCard], spacing: 6)
        leftColumn.addArrangedSubview(sectionsGroup)
        sectionsGroup.widthAnchor.constraint(equalTo: leftColumn.widthAnchor).isActive = true
        sectionsCard.widthAnchor.constraint(equalTo: sectionsGroup.widthAnchor).isActive = true

        // DOCUMENT OPTIONS
        let optionsCaption = makeCaption(L10n.tr("export.caption.options"))
        optionsCaptionLabel = optionsCaption
        combineCheckbox = makeOptionCheckbox(L10n.tr("export.option.combine"), action: #selector(handleOptionToggle(_:)))
        headerMetadataCheckbox = makeOptionCheckbox(L10n.tr("export.option.header_date"), action: #selector(handleOptionToggle(_:)))
        timestampsCheckbox = makeOptionCheckbox(L10n.tr("export.option.timestamps"), action: #selector(handleOptionToggle(_:)))
        let optionsGroup = makeVerticalGroup([optionsCaption, combineCheckbox, headerMetadataCheckbox, timestampsCheckbox], spacing: 6)
        leftColumn.addArrangedSubview(optionsGroup)
        optionsGroup.widthAnchor.constraint(equalTo: leftColumn.widthAnchor).isActive = true

        root.addSubview(leftColumn)

        // Right Column (Live Preview)
        let rightColumn = NSStackView()
        rightColumn.orientation = .vertical
        rightColumn.alignment = .leading
        rightColumn.spacing = 8
        rightColumn.translatesAutoresizingMaskIntoConstraints = false

        let previewCaption = makeCaption(L10n.tr("export.caption.preview"))
        previewCaptionLabel = previewCaption
        previewCard = WhitePaperPreviewView()
        filenamePill = ExportBadgePillView(truncatesMiddle: true)

        rightColumn.addArrangedSubview(previewCaption)
        rightColumn.addArrangedSubview(previewCard)
        rightColumn.addArrangedSubview(filenamePill)
        root.addSubview(rightColumn)

        // Footer
        let footerDivider = ExportSheetSurfaceView(fillColor: MainWindowTheme.borderSubtle)
        let footer = ExportSheetSurfaceView(fillColor: MainWindowTheme.bgDrawer)
        root.addSubview(footerDivider)
        root.addSubview(footer)

        let shortcutPill = ExportBadgePillView()
        shortcutPill.configure(text: "⇧⌘E", background: MainWindowTheme.bgCanvas, foreground: .secondaryLabelColor)

        let shortcutText = NSTextField(labelWithString: L10n.tr("export.quick_export"))
        shortcutText.font = .systemFont(ofSize: 11, weight: .regular)
        shortcutText.textColor = .secondaryLabelColor
        shortcutText.translatesAutoresizingMaskIntoConstraints = false
        shortcutTextLabel = shortcutText

        let cancelButton = NSButton(title: L10n.tr("common.cancel"), target: self, action: #selector(handleCancel))
        cancelButton.bezelStyle = .rounded
        cancelButton.keyEquivalent = "\u{1b}"
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        self.cancelButton = cancelButton

        exportButton = NSButton(title: exportLocalizedButtonTitle(currentOptions.format), target: self, action: #selector(handleExport))
        exportButton.bezelStyle = .rounded
        exportButton.keyEquivalent = "\r"
        exportButton.hasDestructiveAction = false
        exportButton.translatesAutoresizingMaskIntoConstraints = false

        footer.addSubview(shortcutPill)
        footer.addSubview(shortcutText)
        footer.addSubview(cancelButton)
        footer.addSubview(exportButton)

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            header.topAnchor.constraint(equalTo: root.topAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 22),
            titleLabel.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -22),
            titleLabel.topAnchor.constraint(equalTo: header.topAnchor, constant: 18),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -14),

            headerDivider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            headerDivider.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            headerDivider.topAnchor.constraint(equalTo: header.bottomAnchor),
            headerDivider.heightAnchor.constraint(equalToConstant: 1),

            leftColumn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            leftColumn.topAnchor.constraint(equalTo: headerDivider.bottomAnchor, constant: 18),
            leftColumn.widthAnchor.constraint(equalToConstant: 292),

            rightColumn.leadingAnchor.constraint(equalTo: leftColumn.trailingAnchor, constant: 22),
            rightColumn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -22),
            rightColumn.topAnchor.constraint(equalTo: leftColumn.topAnchor),

            previewCard.widthAnchor.constraint(equalTo: rightColumn.widthAnchor),
            previewCard.heightAnchor.constraint(equalToConstant: 266),
            filenamePill.widthAnchor.constraint(lessThanOrEqualTo: rightColumn.widthAnchor),

            footerDivider.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            footerDivider.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            footerDivider.bottomAnchor.constraint(equalTo: footer.topAnchor),
            footerDivider.heightAnchor.constraint(equalToConstant: 1),

            footer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            shortcutPill.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 22),
            shortcutPill.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            shortcutText.leadingAnchor.constraint(equalTo: shortcutPill.trailingAnchor, constant: 6),
            shortcutText.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            exportButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -22),
            exportButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),

            cancelButton.trailingAnchor.constraint(equalTo: exportButton.leadingAnchor, constant: -8),
            cancelButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
        ])

        return root
    }

    private func makeCaption(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 10, weight: .bold)
        label.textColor = .tertiaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func makeOptionCheckbox(_ title: String, action: Selector) -> NSButton {
        let btn = NSButton(checkboxWithTitle: title, target: self, action: action)
        btn.font = .systemFont(ofSize: 11.5, weight: .regular)
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }

    private func makeVerticalGroup(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    // MARK: - State Sync & Actions

    private func syncControlsFromState() {
        formatSegmented.selectedSegment = LectureExportFormat.allCases.firstIndex(of: currentOptions.format) ?? 0

        for section in LectureExportSection.allCases {
            let available = payload.hasContent(for: section)
            guard let checkbox = sectionCheckboxes[section] else { continue }
            checkbox.isEnabled = available
            checkbox.state = (available && currentOptions.isIncluded(section)) ? .on : .off
        }

        let selected = currentOptions.selectedAvailableSections(for: payload)
        combineCheckbox.isEnabled = selected.count >= 2
        combineCheckbox.state = currentOptions.combineIntoSingleDocument ? .on : .off
        headerMetadataCheckbox.state = currentOptions.includeHeaderMetadata ? .on : .off
        timestampsCheckbox.state = currentOptions.includeTimestamps ? .on : .off

        exportButton.title = exportLocalizedButtonTitle(currentOptions.format)
        exportButton.isEnabled = !selected.isEmpty

        previewCard.update(payload: payload, options: currentOptions)

        let pillText: String
        if selected.isEmpty {
            pillText = L10n.tr("export.no_sections_selected")
        } else if !currentOptions.combineIntoSingleDocument && selected.count > 1 {
            pillText = L10n.tr("export.separate_files_pill", selected.count, currentOptions.format.fileExtension)
        } else {
            pillText = LectureDocumentExporter.suggestedFileName(
                payload: payload,
                options: currentOptions,
                singleSection: selected.count == 1 ? selected[0] : nil
            )
        }
        filenamePill.configure(text: pillText, background: MainWindowTheme.bgChip, foreground: .secondaryLabelColor)
    }

    @objc private func handleFormatChanged(_ sender: NSSegmentedControl) {
        let all = LectureExportFormat.allCases
        let idx = sender.selectedSegment
        guard idx >= 0, idx < all.count else { return }
        currentOptions.format = all[idx]
        syncControlsFromState()
    }

    @objc private func handleSectionToggle(_ sender: NSButton) {
        let all = LectureExportSection.allCases
        guard sender.tag >= 0, sender.tag < all.count else { return }
        currentOptions.setIncluded(sender.state == .on, for: all[sender.tag])
        syncControlsFromState()
    }

    @objc private func handleOptionToggle(_ sender: NSButton) {
        currentOptions.combineIntoSingleDocument = (combineCheckbox.state == .on)
        currentOptions.includeHeaderMetadata = (headerMetadataCheckbox.state == .on)
        currentOptions.includeTimestamps = (timestampsCheckbox.state == .on)
        syncControlsFromState()
    }

    @objc private func handleCancel() {
        dismissSheet()
    }

    @objc private func handleExport() {
        let selected = currentOptions.selectedAvailableSections(for: payload)
        guard !selected.isEmpty else { return }
        let chosen = currentOptions
        let confirm = onConfirmExport
        dismissSheet()
        confirm(chosen)
    }

    private func dismissSheet() {
        guard let sheet = window else { return }
        if let parent = sheet.sheetParent {
            parent.endSheet(sheet)
        } else {
            sheet.orderOut(nil)
        }
    }
}
