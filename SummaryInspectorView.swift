import AppKit
import Foundation

private final class OverlayAwareSummaryTextView: NSTextView {
    private func isCoveredByOverlay(atWindowPoint windowPoint: NSPoint) -> Bool {
        guard let contentView = window?.contentView else { return false }
        let hit = contentView.hitTest(contentView.convert(windowPoint, from: nil))
        guard let hit else { return false }
        return hit !== self && !hit.isDescendant(of: self)
    }

    override func cursorUpdate(with event: NSEvent) {
        if isCoveredByOverlay(atWindowPoint: event.locationInWindow) {
            NSCursor.arrow.set()
            return
        }
        super.cursorUpdate(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        if isCoveredByOverlay(atWindowPoint: event.locationInWindow) {
            NSCursor.arrow.set()
            return
        }
        super.mouseMoved(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        if let window, isCoveredByOverlay(atWindowPoint: window.mouseLocationOutsideOfEventStream) {
            NSCursor.arrow.set()
            return
        }
        super.flagsChanged(with: event)
    }
}

private final class SummaryChipButton: NSButton {
    override var isEnabled: Bool {
        didSet { needsDisplay = true }
    }

    override var title: String {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        bezelStyle = .inline
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var intrinsicContentSize: NSSize {
        let textWidth = (title as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
        ]).width
        return NSSize(width: ceil(textWidth) + 14, height: 22)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        MainWindowTheme.bgCanvas.setFill()
        path.fill()
        MainWindowTheme.borderSubtle.setStroke()
        path.lineWidth = 0.5
        path.stroke()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()

        let color = isEnabled ? NSColor.labelColor : NSColor.secondaryLabelColor
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
        let maxTextRect = bounds.insetBy(dx: 6, dy: 0)
        let size = (title as NSString).size(withAttributes: attrs)
        let textRect = NSRect(
            x: maxTextRect.minX,
            y: (bounds.height - size.height) / 2,
            width: max(0, maxTextRect.width),
            height: size.height
        )
        (title as NSString).draw(in: textRect, withAttributes: attrs)

        NSGraphicsContext.restoreGraphicsState()
    }
}

final class SummaryInspectorView: NSView {
    static let preferredWidth: CGFloat = MainWindowLayout.defaultSummaryWidth
    static let minWidth: CGFloat = MainWindowLayout.minSummaryWidth
    static let maxWidth: CGFloat = MainWindowLayout.maxSummaryWidth

    var onClose: (() -> Void)?
    var onCopyMarkdown: (() -> Void)?
    var onOpenNote: (() -> Void)?
    var onExportPDF: (() -> Void)?
    var onExportWord: (() -> Void)?
    var onOpenObsidian: (() -> Void)?
    var onRevealFinder: (() -> Void)?

    let summaryTextView: NSTextView
    let emptyLabel: NSTextField
    let closeButton: NSButton
    let copyMarkdownButton: NSButton
    let openNoteButton: NSButton
    let exportPDFButton: NSButton
    let exportWordButton: NSButton
    let openObsidianButton: NSButton
    let revealFinderButton: NSButton

    var headerTitle: String { titleLabel.stringValue }
    var closeButtonTitle: String { closeButton.title }
    var hasLeadingSeparator: Bool { leftBorderView.superview === self && !leftBorderView.isHidden }
    var leadingSeparatorWidth: CGFloat {
        leftBorderView.bounds.width > 0 ? leftBorderView.bounds.width : leftBorderView.frame.width
    }
    var actionTitles: [String] {
        [
            copyMarkdownButton.title,
            openNoteButton.title,
            exportPDFButton.title,
            exportWordButton.title,
            revealFinderButton.title,
            openObsidianButton.title,
        ]
    }

    private let titleLabel = NSTextField(labelWithString: L10n.tr("summary.title"))
    private let leftBorderView = NSView()
    private let scrollView = NSScrollView()
    private let savedPathLabel = NSTextField(labelWithString: "")
    private let actionsRow = NSStackView()
    private let secondaryActionsRow = NSStackView()
    private var isCompactActionLayout: Bool?
    private var isObsidianInstalled: Bool = false
    private var currentSavedPath: String?
    private var isShowingCopiedFeedback: Bool = false
    private var languageChangeObserver: NSObjectProtocol?

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.preferredWidth, height: NSView.noIntrinsicMetric)
    }

    override init(frame frameRect: NSRect) {
        summaryTextView = OverlayAwareSummaryTextView()
        emptyLabel = NSTextField(wrappingLabelWithString: L10n.tr("summary.empty"))
        closeButton = NSButton(title: L10n.tr("common.close"), target: nil, action: nil)
        copyMarkdownButton = SummaryChipButton(title: L10n.tr("summary.copy_md"), target: nil, action: nil)
        openNoteButton = SummaryChipButton(title: L10n.tr("summary.open_note"), target: nil, action: nil)
        exportPDFButton = SummaryChipButton(title: L10n.tr("export.format.pdf"), target: nil, action: nil)
        exportWordButton = SummaryChipButton(title: L10n.tr("export.format.word"), target: nil, action: nil)
        openObsidianButton = SummaryChipButton(title: "Obsidian", target: nil, action: nil)
        revealFinderButton = SummaryChipButton(title: L10n.tr("common.finder"), target: nil, action: nil)
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        summaryTextView = OverlayAwareSummaryTextView()
        emptyLabel = NSTextField(wrappingLabelWithString: L10n.tr("summary.empty"))
        closeButton = NSButton(title: L10n.tr("common.close"), target: nil, action: nil)
        copyMarkdownButton = SummaryChipButton(title: L10n.tr("summary.copy_md"), target: nil, action: nil)
        openNoteButton = SummaryChipButton(title: L10n.tr("summary.open_note"), target: nil, action: nil)
        exportPDFButton = SummaryChipButton(title: L10n.tr("export.format.pdf"), target: nil, action: nil)
        exportWordButton = SummaryChipButton(title: L10n.tr("export.format.word"), target: nil, action: nil)
        openObsidianButton = SummaryChipButton(title: "Obsidian", target: nil, action: nil)
        revealFinderButton = SummaryChipButton(title: L10n.tr("common.finder"), target: nil, action: nil)
        super.init(coder: coder)
        setup()
    }

    deinit {
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func setSummaryMarkdownEmpty(_ isEmpty: Bool) {
        emptyLabel.isHidden = !isEmpty
    }

    func setSavedPath(_ path: String?) {
        currentSavedPath = path
        if let path, !path.isEmpty {
            savedPathLabel.stringValue = L10n.tr("summary.saved_to", path)
            savedPathLabel.isHidden = false
        } else {
            savedPathLabel.stringValue = ""
            savedPathLabel.isHidden = true
        }
    }

    func setNoteActionsEnabled(_ enabled: Bool, obsidianInstalled: Bool) {
        isObsidianInstalled = obsidianInstalled
        openNoteButton.isEnabled = enabled
        exportPDFButton.isEnabled = enabled
        exportWordButton.isEnabled = enabled
        revealFinderButton.isEnabled = enabled
        openObsidianButton.isHidden = !obsidianInstalled
        openObsidianButton.isEnabled = enabled && obsidianInstalled
        updateActionRowLayout(force: true)
        refreshActionChips()
    }

    func setCopyMarkdownEnabled(_ enabled: Bool) {
        copyMarkdownButton.isEnabled = enabled
        refreshChipAppearance(copyMarkdownButton)
    }

    func setCopyMarkdownTitle(_ title: String) {
        isShowingCopiedFeedback = (title != L10n.tr("summary.copy_md"))
        copyMarkdownButton.title = title
        refreshChipAppearance(copyMarkdownButton)
    }

    func refreshLocalization() {
        titleLabel.stringValue = L10n.tr("summary.title")
        emptyLabel.stringValue = L10n.tr("summary.empty")
        closeButton.title = L10n.tr("common.close")
        closeButton.setAccessibilityLabel(L10n.tr("summary.close_accessibility"))
        closeButton.toolTip = L10n.tr("common.close")
        if !isShowingCopiedFeedback {
            copyMarkdownButton.title = L10n.tr("summary.copy_md")
        }
        copyMarkdownButton.toolTip = L10n.tr("common.copy")
        openNoteButton.title = L10n.tr("summary.open_note")
        openNoteButton.toolTip = L10n.tr("summary.open_note")
        exportPDFButton.title = L10n.tr("export.format.pdf")
        exportPDFButton.toolTip = L10n.tr("export.format.pdf")
        exportWordButton.title = L10n.tr("export.format.word")
        exportWordButton.toolTip = L10n.tr("export.format.word")
        openObsidianButton.toolTip = "Obsidian"
        revealFinderButton.title = L10n.tr("common.finder")
        revealFinderButton.toolTip = L10n.tr("common.finder")
        setSavedPath(currentSavedPath)
        refreshActionChips()
        updateActionRowLayout(force: true)
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        leftBorderView.wantsLayer = true
        leftBorderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(leftBorderView)
        updateBackgroundColor()

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        configureTextButton(closeButton, title: L10n.tr("common.close"), color: .secondaryLabelColor)
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        closeButton.setAccessibilityLabel(L10n.tr("summary.close_accessibility"))
        addSubview(closeButton)

        configureChip(copyMarkdownButton, action: #selector(handleCopyMarkdown))
        configureChip(openNoteButton, action: #selector(handleOpenNote))
        configureChip(exportPDFButton, action: #selector(handleExportPDF))
        configureChip(exportWordButton, action: #selector(handleExportWord))
        configureChip(revealFinderButton, action: #selector(handleRevealFinder))
        configureChip(openObsidianButton, action: #selector(handleOpenObsidian))

        actionsRow.orientation = .horizontal
        actionsRow.alignment = .centerY
        actionsRow.spacing = 6
        actionsRow.translatesAutoresizingMaskIntoConstraints = false
        [copyMarkdownButton, openNoteButton, exportPDFButton, exportWordButton, revealFinderButton].forEach {
            actionsRow.addArrangedSubview($0)
        }
        addSubview(actionsRow)

        secondaryActionsRow.orientation = .horizontal
        secondaryActionsRow.alignment = .centerY
        secondaryActionsRow.spacing = 6
        secondaryActionsRow.translatesAutoresizingMaskIntoConstraints = false
        secondaryActionsRow.addArrangedSubview(openObsidianButton)
        addSubview(secondaryActionsRow)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        summaryTextView.isEditable = false
        summaryTextView.isSelectable = true
        summaryTextView.drawsBackground = false
        summaryTextView.textContainerInset = NSSize(width: 0, height: 8)
        summaryTextView.textContainer?.lineFragmentPadding = 0
        summaryTextView.textContainer?.widthTracksTextView = true
        summaryTextView.isVerticallyResizable = true
        summaryTextView.isHorizontallyResizable = false
        summaryTextView.autoresizingMask = [.width]
        scrollView.documentView = summaryTextView
        addSubview(scrollView)

        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.isSelectable = false
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyLabel)

        savedPathLabel.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        savedPathLabel.textColor = .tertiaryLabelColor
        savedPathLabel.lineBreakMode = .byWordWrapping
        savedPathLabel.maximumNumberOfLines = 2
        savedPathLabel.translatesAutoresizingMaskIntoConstraints = false
        savedPathLabel.isHidden = true
        addSubview(savedPathLabel)

        setNoteActionsEnabled(false, obsidianInstalled: false)
        setCopyMarkdownEnabled(false)
        setSummaryMarkdownEmpty(true)

        NSLayoutConstraint.activate([
            leftBorderView.leadingAnchor.constraint(equalTo: leadingAnchor),
            leftBorderView.topAnchor.constraint(equalTo: topAnchor),
            leftBorderView.bottomAnchor.constraint(equalTo: bottomAnchor),
            leftBorderView.widthAnchor.constraint(equalToConstant: 1),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 16),

            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            actionsRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            actionsRow.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            actionsRow.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),

            secondaryActionsRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            secondaryActionsRow.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            secondaryActionsRow.topAnchor.constraint(equalTo: actionsRow.bottomAnchor, constant: 6),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            scrollView.topAnchor.constraint(equalTo: secondaryActionsRow.bottomAnchor, constant: 16),
            scrollView.bottomAnchor.constraint(equalTo: savedPathLabel.topAnchor, constant: -8),

            emptyLabel.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            emptyLabel.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            emptyLabel.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 8),

            savedPathLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            savedPathLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            savedPathLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])

        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
    }

    override func layout() {
        super.layout()
        updateActionRowLayout(force: false)
    }

    private func updateActionRowLayout(force: Bool) {
        let width = bounds.width > 0 ? bounds.width : Self.preferredWidth
        let fivePrimary: [NSButton] = [
            copyMarkdownButton,
            openNoteButton,
            exportPDFButton,
            exportWordButton,
            revealFinderButton,
        ]
        let requiredPrimaryWidth = fivePrimary.reduce(CGFloat(0)) { $0 + ceil($1.intrinsicContentSize.width) }
            + actionsRow.spacing * CGFloat(max(0, fivePrimary.count - 1))
        let availableWidth = max(0, width - 32)
        let compact = width < 320 || requiredPrimaryWidth > availableWidth
        guard force || isCompactActionLayout != compact else { return }
        isCompactActionLayout = compact

        let primaryButtons: [NSView]
        let secondaryButtons: [NSView]
        if compact {
            primaryButtons = [copyMarkdownButton, openNoteButton, exportPDFButton]
            secondaryButtons = isObsidianInstalled
                ? [exportWordButton, revealFinderButton, openObsidianButton]
                : [exportWordButton, revealFinderButton]
        } else {
            primaryButtons = fivePrimary
            secondaryButtons = isObsidianInstalled ? [openObsidianButton] : []
        }

        replaceArrangedSubviews(in: actionsRow, with: primaryButtons)
        replaceArrangedSubviews(in: secondaryActionsRow, with: secondaryButtons)
        secondaryActionsRow.isHidden = secondaryButtons.isEmpty
    }

    private func replaceArrangedSubviews(in stack: NSStackView, with views: [NSView]) {
        if stack.arrangedSubviews.elementsEqual(views, by: { $0 === $1 }) {
            return
        }
        for existing in stack.arrangedSubviews {
            stack.removeArrangedSubview(existing)
            existing.removeFromSuperview()
        }
        for view in views {
            stack.addArrangedSubview(view)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackgroundColor()
    }

    private func updateBackgroundColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = MainWindowTheme.bgDrawer.cgColor
            leftBorderView.layer?.backgroundColor = MainWindowTheme.borderSubtle.cgColor
        }
        refreshActionChips()
    }

    private func refreshActionChips() {
        [
            copyMarkdownButton,
            openNoteButton,
            exportPDFButton,
            exportWordButton,
            revealFinderButton,
            openObsidianButton,
        ].forEach(refreshChipAppearance)
    }

    private func configureTextButton(_ button: NSButton, title: String, color: NSColor) {
        button.title = title
        button.isBordered = false
        button.bezelStyle = .inline
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.contentTintColor = color
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setButtonType(.momentaryChange)
    }

    private func configureChip(_ button: NSButton, action: Selector) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.target = self
        button.action = action
        button.heightAnchor.constraint(equalToConstant: 22).isActive = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        refreshChipAppearance(button)
    }

    private func refreshChipAppearance(_ button: NSButton) {
        button.needsDisplay = true
        button.invalidateIntrinsicContentSize()
    }

    @objc private func handleClose() { onClose?() }
    @objc private func handleCopyMarkdown() { onCopyMarkdown?() }
    @objc private func handleOpenNote() { onOpenNote?() }
    @objc private func handleExportPDF() { onExportPDF?() }
    @objc private func handleExportWord() { onExportWord?() }
    @objc private func handleOpenObsidian() { onOpenObsidian?() }
    @objc private func handleRevealFinder() { onRevealFinder?() }
}
