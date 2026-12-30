import AppKit
import Foundation

// MARK: - Obsidian Flavored Markdown Live Preview & Source AppKit Editor View

final class ObsidianMarkdownNotesTextView: TimestampAwareNotesTextView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    enum EditingMode: String {
        case livePreview
        case source
    }

    // MARK: - Public API

    var editingMode: EditingMode = .livePreview {
        didSet {
            guard oldValue != editingMode else { return }
            dismissPopovers()
            restyleMarkdown(force: true)
            onEditingModeChanged?(editingMode)
        }
    }

    var currentEditingMode: EditingMode { editingMode }

    var onEditingModeChanged: ((EditingMode) -> Void)?
    var onSelectionFormatStateChanged: ((ObsidianMarkdownEngine.ActiveFormatState, Bool, Bool) -> Void)?
    var onToolbarModeChangeRequested: ((EditingToolbarMode) -> Void)?
    var wikilinkSuggestionsProvider: (() -> [String])?
    var onInsertTimestampRequested: (() -> Void)?
    var onOpenWikilink: ((String) -> Void)?
    var onSearchTag: ((String) -> Void)?
    var onCopyNotesMarkdown: (() -> Void)?

    var floatingSelectionToolbarEnabled: Bool = false {
        didSet {
            if !floatingSelectionToolbarEnabled {
                floatingToolbar?.dismiss()
            } else {
                updateFloatingSelectionToolbar()
            }
        }
    }

    var defaultHighlightColor: ObsidianMarkdownEngine.HighlightColor = .defaultYellow {
        didSet {
            floatingToolbar?.defaultHighlightColor = defaultHighlightColor
        }
    }

    var isSlashPopoverVisible: Bool { slashPopover.isVisible }
    var isWikilinkPopoverVisible: Bool { wikilinkPopover.isVisible }
    var isFloatingToolbarVisible: Bool { floatingToolbar?.isVisible ?? false }

    func toggleEditingMode() {
        editingMode = (editingMode == .livePreview) ? .source : .livePreview
    }

    func currentActiveFormatState() -> ObsidianMarkdownEngine.ActiveFormatState {
        if parsedDocumentTextSnapshot == string {
            return ObsidianMarkdownEngine.activeFormatState(in: string, selectedRange: selectedRange(), document: parsedDocument)
        }
        return ObsidianMarkdownEngine.activeFormatState(in: string, selectedRange: selectedRange())
    }

    // MARK: - Toolbar Action API

    private func focusEditorIfNeeded() {
        guard isEditable, let window, window.firstResponder !== self else { return }
        window.makeFirstResponder(self)
    }

    func undoEdit() { focusEditorIfNeeded(); undoManager?.undo(); notifyFormatStateChanged() }
    func redoEdit() { focusEditorIfNeeded(); undoManager?.redo(); notifyFormatStateChanged() }
    func setHeadingLevel(_ level: Int) { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.setHeadingLevel(level, in: string, selectedRange: selectedRange())) }
    func toggleBold() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "**", close: "**")) }
    func toggleItalic() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "*", close: "*")) }
    func toggleStrikethrough() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "~~", close: "~~")) }
    func toggleInlineCode() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "`", close: "`")) }
    func applyHighlight(_ color: ObsidianMarkdownEngine.HighlightColor) { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.applyHighlightColor(color, in: string, selectedRange: selectedRange())) }
    func toggleBulletList() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleBlockPrefix(.bullet, in: string, selectedRange: selectedRange())) }
    func toggleOrderedList() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleBlockPrefix(.ordered, in: string, selectedRange: selectedRange())) }
    func toggleChecklist() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleCheckboxLines(in: string, selectedRange: selectedRange())) }
    func indentSelection() {
        focusEditorIfNeeded()
        if let edit = ObsidianMarkdownEngine.handleTab(in: string, selectedRange: selectedRange(), isShift: false) {
            applyEdit(edit)
        }
    }
    func outdentSelection() {
        focusEditorIfNeeded()
        if let edit = ObsidianMarkdownEngine.handleTab(in: string, selectedRange: selectedRange(), isShift: true) {
            applyEdit(edit)
        }
    }
    func toggleBlockquote() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.toggleBlockPrefix(.blockquote, in: string, selectedRange: selectedRange())) }
    func insertCallout(type: String) { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.insertCallout(type: type, in: string, selectedRange: selectedRange())) }
    func insertLinkAction() { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.insertLink(in: string, selectedRange: selectedRange())) }
    func insertBlockSnippetAction(_ snippet: ObsidianMarkdownEngine.BlockSnippet) { focusEditorIfNeeded(); applyEdit(ObsidianMarkdownEngine.insertBlockSnippet(in: string, selectedRange: selectedRange(), snippet: snippet)) }
    func insertWikilinkTrigger() {
        focusEditorIfNeeded()
        let sel = selectedRange()
        applyEdit(ObsidianMarkdownEngine.EditResult(
            replaceRange: sel,
            replacement: "[[",
            newSelection: NSRange(location: sel.location + 2, length: 0)
        ))
        updatePopovers()
    }

    // MARK: - Typography & Theme Palette

    private static let bodyFont = NSFont.systemFont(ofSize: 14, weight: .regular)
    private static let codeFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    private static let codeBoldFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .semibold)
    private static let frontmatterFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    private static let mathBlockFont = makeItalicMonospacedFont(size: 13)
    private static let mathInlineFont = makeItalicMonospacedFont(size: 12.5)
    private static let collapsedPreviewFont = NSFontManager.shared.convert(.systemFont(ofSize: 11.5, weight: .regular), toHaveTrait: .italicFontMask)
    private static let timestampFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium)
    private static let footnoteRefFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    private static let badgeLabelFont = NSFont.monospacedSystemFont(ofSize: 10, weight: .medium)
    private static let hiddenMarkerFont = NSFont.systemFont(ofSize: 0.1, weight: .regular)

    private static let headingFonts: [Int: NSFont] = [
        1: .systemFont(ofSize: 22, weight: .bold),
        2: .systemFont(ofSize: 18, weight: .bold),
        3: .systemFont(ofSize: 15.5, weight: .semibold),
        4: .systemFont(ofSize: 14.5, weight: .semibold),
        5: .systemFont(ofSize: 14, weight: .semibold),
        6: .systemFont(ofSize: 13.5, weight: .semibold),
    ]

    private static let timestampTintBackground = NSColor(name: NSColor.Name("MarkdownNoteTimestampBg")) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x1D / 255.0, green: 0x35 / 255.0, blue: 0x57 / 255.0, alpha: 0.9)
            : NSColor(srgbRed: 0xEB / 255.0, green: 0xF3 / 255.0, blue: 0xFF / 255.0, alpha: 1.0)
    }

    private static let timestampTintForeground = NSColor(name: NSColor.Name("MarkdownNoteTimestampFg")) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x64 / 255.0, green: 0xB5 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0)
            : NSColor(srgbRed: 0x00 / 255.0, green: 0x66 / 255.0, blue: 0xCC / 255.0, alpha: 1.0)
    }

    private static let mathCardBackground = MainWindowTheme.color(0x6366F1, 0x818CF8, lightAlpha: 0.06, darkAlpha: 0.12, name: "MarkdownNote.mathCardBg")
    private static let mathCardBorder = MainWindowTheme.color(0x6366F1, 0x818CF8, lightAlpha: 0.18, darkAlpha: 0.25, name: "MarkdownNote.mathCardBorder")
    private static let mathInlineBackground = MainWindowTheme.color(0x6366F1, 0x818CF8, lightAlpha: 0.09, darkAlpha: 0.18, name: "MarkdownNote.mathInlineBg")
    private static let tableHeaderBackground = MainWindowTheme.color(0x000000, 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.07, name: "MarkdownNote.tableHeaderBg")
    private static let tableAltRowBackground = MainWindowTheme.color(0x000000, 0xFFFFFF, lightAlpha: 0.022, darkAlpha: 0.035, name: "MarkdownNote.tableAltRowBg")
    private static let tagPillBackground = MainWindowTheme.color(0x007AFF, 0x0A84FF, lightAlpha: 0.11, darkAlpha: 0.22, name: "MarkdownNote.tagBg")
    private static let tagPillForeground = MainWindowTheme.color(0x005EC4, 0x6CB4FF, name: "MarkdownNote.tagFg")
    private static let embedPillBackground = MainWindowTheme.color(0x0066CC, 0x64B5F6, lightAlpha: 0.09, darkAlpha: 0.18, name: "MarkdownNote.embedBg")
    private static let footnoteRefBackground = MainWindowTheme.color(0x6B7280, 0x9CA3AF, lightAlpha: 0.14, darkAlpha: 0.22, name: "MarkdownNote.footnoteBg")

    private static let highlightColors: [ObsidianMarkdownEngine.HighlightColor: NSColor] = [
        .defaultYellow: MainWindowTheme.color(0xFFF3A3, 0x665500, lightAlpha: 0.92, darkAlpha: 0.55, name: "MarkdownNote.hlDefault"),
        .red:           MainWindowTheme.color(0xFFD6D6, 0x7A2326, lightAlpha: 0.90, darkAlpha: 0.55, name: "MarkdownNote.hlRed"),
        .orange:        MainWindowTheme.color(0xFFE4C4, 0x7A4212, lightAlpha: 0.90, darkAlpha: 0.55, name: "MarkdownNote.hlOrange"),
        .yellow:        MainWindowTheme.color(0xFFF3A3, 0x665500, lightAlpha: 0.92, darkAlpha: 0.55, name: "MarkdownNote.hlYellow"),
        .green:         MainWindowTheme.color(0xD4F5DC, 0x1F5E34, lightAlpha: 0.90, darkAlpha: 0.55, name: "MarkdownNote.hlGreen"),
        .blue:          MainWindowTheme.color(0xD6EAFF, 0x1C4978, lightAlpha: 0.90, darkAlpha: 0.55, name: "MarkdownNote.hlBlue"),
        .purple:        MainWindowTheme.color(0xEAD8FF, 0x4E2A78, lightAlpha: 0.90, darkAlpha: 0.55, name: "MarkdownNote.hlPurple"),
    ]

    private static let taskCancelColor = MainWindowTheme.color(0x6B7280, 0x9CA3AF, name: "MarkdownNote.taskCancel")
    private static let taskQuestionColor = MainWindowTheme.color(0xD97706, 0xFBBF24, name: "MarkdownNote.taskQuestion")
    private static let taskForwardColor = MainWindowTheme.color(0x007AFF, 0x5AC8FA, name: "MarkdownNote.taskForward")
    private static let taskImportantColor = MainWindowTheme.color(0xDC2626, 0xF87171, name: "MarkdownNote.taskImportant")

    private static func makeItalicMonospacedFont(size: CGFloat) -> NSFont {
        let base = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        let converted = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        if NSFontManager.shared.traits(of: converted).contains(.italicFontMask) {
            return converted
        }
        let oblique = AffineTransform(m11: 1, m12: 0, m21: 0.2, m22: 1, tX: 0, tY: 0)
        let desc = base.fontDescriptor.withMatrix(oblique)
        return NSFont(descriptor: desc, size: size) ?? base
    }

    // MARK: - Internal State

    private struct CheckboxHitTarget {
        let checkboxRange: NSRange
        let visualRect: NSRect
        let hitRect: NSRect
        let statusChar: Character
    }

    private struct CalloutFoldHitTarget {
        let headerLineRange: NSRange
        let hitRects: [NSRect]
    }

    private struct StyleCacheKey: Equatable {
        let length: Int
        let textHash: Int
        let editingMode: EditingMode
        let activeLines: [NSRange]
        let activeTokens: [NSRange]
        let appearance: String
    }

    private var parsedDocument = ObsidianMarkdownEngine.ParsedDocument(
        lines: [],
        frontmatterBlock: nil,
        fencedCodeBlocks: [],
        calloutBlocks: [],
        tableBlocks: [],
        mathBlocks: [],
        commentBlocks: [],
        inlineTokens: []
    )
    private var parsedDocumentTextSnapshot: String?
    private var activeLineRanges: [NSRange] = []
    private var activeTokenRanges: [NSRange] = []
    private var collapsedCalloutBodyLines: Set<NSRange> = []
    private var lastStyleKey: StyleCacheKey?
    private var isApplyingMarkdownStyle = false
    private var isApplyingBulkEdit = false
    private var isCurrentlyDraggingSelection = false

    private let editorUndoManager = UndoManager()
    override var undoManager: UndoManager? { editorUndoManager }

    private let slashPopover = MarkdownSlashCommandPopover()
    private let wikilinkPopover = MarkdownWikilinkPopover()
    private var floatingToolbar: MarkdownFloatingSelectionToolbar?
    private var windowObservers: [NSObjectProtocol] = []
    private var undoObservers: [NSObjectProtocol] = []
    private weak var observedClipView: NSClipView?
    private var scrollObserver: NSObjectProtocol?
    private var activeSlashTrigger: ObsidianMarkdownEngine.TriggerQuery?
    private var activeWikilinkTrigger: ObsidianMarkdownEngine.TriggerQuery?
    private var contextMenuTargetCalloutHeaderRange: NSRange?

    override var string: String {
        get { super.string }
        set {
            super.string = newValue
            editorUndoManager.removeAllActions()
            restyleMarkdown(force: true)
            dismissPopovers()
            notifyFormatStateChanged()
        }
    }

    // MARK: - Initializers

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureEditorDefaults()
    }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureEditorDefaults()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureEditorDefaults()
    }

    private func configureEditorDefaults() {
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isRichText = false
        allowsUndo = true

        let nc = NotificationCenter.default
        undoObservers = [
            nc.addObserver(forName: .NSUndoManagerDidUndoChange, object: editorUndoManager, queue: .main) { [weak self] _ in
                self?.notifyFormatStateChanged()
            },
            nc.addObserver(forName: .NSUndoManagerDidRedoChange, object: editorUndoManager, queue: .main) { [weak self] _ in
                self?.notifyFormatStateChanged()
            },
        ]
    }

    // MARK: - Lifecycle & Focus

    deinit {
        removeWindowObservers()
        removeUndoObservers()
        removeScrollObserver()
    }

    private func removeWindowObservers() {
        let nc = NotificationCenter.default
        for token in windowObservers {
            nc.removeObserver(token)
        }
        windowObservers.removeAll()
    }

    private func removeUndoObservers() {
        let nc = NotificationCenter.default
        for token in undoObservers {
            nc.removeObserver(token)
        }
        undoObservers.removeAll()
    }

    private func removeScrollObserver() {
        if let token = scrollObserver {
            NotificationCenter.default.removeObserver(token)
            scrollObserver = nil
        }
        observedClipView = nil
    }

    private func updateScrollObserver() {
        let clipView = enclosingScrollView?.contentView
        guard clipView !== observedClipView else { return }
        removeScrollObserver()
        guard let clipView else { return }
        clipView.postsBoundsChangedNotifications = true
        observedClipView = clipView
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: .main
        ) { [weak self] _ in
            self?.handleScrollBoundsChanged()
        }
    }

    private func handleScrollBoundsChanged() {
        guard slashPopover.isVisible || wikilinkPopover.isVisible || isFloatingToolbarVisible else { return }
        let rect = caretScreenRect()
        if rect == .zero {
            dismissPopovers()
            return
        }
        if slashPopover.isVisible || wikilinkPopover.isVisible {
            updatePopovers()
        }
        if isFloatingToolbarVisible {
            updateFloatingSelectionToolbar()
        }
    }

    override func resignFirstResponder() -> Bool {
        dismissPopovers()
        return super.resignFirstResponder()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window {
            removeWindowObservers()
            removeScrollObserver()
            dismissPopovers()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeWindowObservers()
        updateScrollObserver()
        guard let win = window else { return }
        let nc = NotificationCenter.default
        windowObservers = [
            nc.addObserver(forName: NSWindow.didResignKeyNotification, object: win, queue: .main) { [weak self] _ in
                self?.dismissPopovers()
            },
            nc.addObserver(forName: NSWindow.willCloseNotification, object: win, queue: .main) { [weak self] _ in
                self?.dismissPopovers()
            },
            nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: win, queue: .main) { [weak self] _ in
                guard let self, self.window?.firstResponder === self else { return }
                self.updateFloatingSelectionToolbar()
            },
        ]
    }

    // MARK: - Live Preview Synchronization

    override func didChangeText() {
        super.didChangeText()
        restyleMarkdown(force: false)
        updatePopovers()
        updateFloatingSelectionToolbar()
        notifyFormatStateChanged()
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        isCurrentlyDraggingSelection = stillSelectingFlag
        guard !isApplyingBulkEdit else { return }
        if !stillSelectingFlag {
            restyleMarkdown(force: false)
            updatePopovers()
            updateFloatingSelectionToolbar()
            notifyFormatStateChanged()
        } else {
            floatingToolbar?.dismiss()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        restyleMarkdown(force: true)
        needsDisplay = true
    }

    func restyleMarkdown(force: Bool = false) {
        guard !isApplyingMarkdownStyle, !hasMarkedText(), let storage = textStorage else { return }

        let currentText = storage.string
        let ns = currentText as NSString
        let totalLen = ns.length

        let selectionRanges = selectedRanges.map { $0.rangeValue }.filter {
            $0.location >= 0 && NSMaxRange($0) <= totalLen
        }
        let doc = ObsidianMarkdownEngine.parse(text: currentText)

        // Determine active line ranges (union of lines intersecting any selection range)
        var newActiveLines: [NSRange] = []
        for sel in selectionRanges {
            for line in doc.lines {
                let intersects: Bool
                if sel.length == 0 {
                    if line.fullLineRange.length == 0 {
                        intersects = sel.location == line.lineRange.location
                    } else if sel.location == totalLen && NSMaxRange(line.lineRange) == totalLen {
                        intersects = true
                    } else {
                        intersects = sel.location >= line.lineRange.location && sel.location < NSMaxRange(line.fullLineRange)
                    }
                } else {
                    intersects = NSIntersectionRange(sel, line.fullLineRange).length > 0
                }
                if intersects && !newActiveLines.contains(line.lineRange) {
                    newActiveLines.append(line.lineRange)
                }
            }
        }

        // Determine active inline tokens (edges inclusive so placing caret against a token reveals syntax)
        var newActiveTokens: [NSRange] = []
        for token in doc.inlineTokens {
            let full = token.fullRange
            let isActive = selectionRanges.contains { sel in
                if sel.length == 0 {
                    return sel.location >= full.location && sel.location <= NSMaxRange(full)
                }
                return NSIntersectionRange(sel, full).length > 0
            }
            if isActive {
                newActiveTokens.append(full)
            }
        }

        let appearanceName = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])?.rawValue ?? "aqua"
        let cacheKey = StyleCacheKey(
            length: totalLen,
            textHash: currentText.hashValue,
            editingMode: editingMode,
            activeLines: newActiveLines,
            activeTokens: newActiveTokens,
            appearance: appearanceName
        )

        if !force && cacheKey == lastStyleKey {
            return
        }

        // Compute callout body lines belonging to any collapsed callout block (lossless visual dimming only)
        var collapsedBodyLines: Set<NSRange> = []
        for block in doc.calloutBlocks where block.foldState == .collapsed {
            for line in doc.lines {
                if line.lineRange == block.headerLineRange { continue }
                if line.lineRange.location >= block.blockRange.location &&
                   NSMaxRange(line.lineRange) <= NSMaxRange(block.blockRange) {
                    collapsedBodyLines.insert(line.lineRange)
                }
            }
        }

        parsedDocument = doc
        parsedDocumentTextSnapshot = currentText
        activeLineRanges = newActiveLines
        activeTokenRanges = newActiveTokens
        collapsedCalloutBodyLines = collapsedBodyLines
        lastStyleKey = cacheKey

        let activeLineSet = Set(newActiveLines)
        let activeTokenSet = Set(newActiveTokens)
        let isLive = (editingMode == .livePreview)

        let bodyParagraph = Self.makeParagraphStyle(lineHeightMultiple: 1.45, spacingBefore: 0, spacingAfter: 0, firstIndent: 0, headIndent: 0)
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.bodyFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: bodyParagraph,
        ]
        let hiddenMarkerAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.hiddenMarkerFont,
            .foregroundColor: NSColor.clear,
        ]
        let revealedMarkerAttrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]

        isApplyingMarkdownStyle = true
        // IMPORTANT: Only mutate storage attributes inside beginEditing/endEditing.
        // Never query layoutManager/glyphs here to avoid NSInternalInconsistencyException.
        storage.beginEditing()
        if totalLen > 0 {
            storage.setAttributes(baseAttrs, range: NSRange(location: 0, length: totalLen))

            for line in doc.lines {
                let isMultilineBlockBody: Bool
                switch line.blockKind {
                case .frontmatterBody, .codeBlockBody, .mathBlockBody, .commentBlockBody:
                    isMultilineBlockBody = true
                default:
                    isMultilineBlockBody = false
                }
                if isMultilineBlockBody {
                    guard line.fullLineRange.length > 0 else { continue }
                } else {
                    guard line.lineRange.length > 0 else { continue }
                }
                let isActiveLine = activeLineSet.contains(line.lineRange)
                let hideMarkers = isLive && !isActiveLine

                switch line.blockKind {
                case let .frontmatterFence(markerRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.3, spacingBefore: 2, spacingAfter: 2, firstIndent: 12, headIndent: 12)
                    if hideMarkers {
                        storage.addAttributes([
                            .font: Self.hiddenMarkerFont,
                            .foregroundColor: NSColor.clear,
                            .paragraphStyle: para,
                        ], range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.frontmatterFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                            .paragraphStyle: para,
                        ], range: markerRange)
                    }

                case .frontmatterBody:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
                    storage.addAttributes([
                        .font: Self.frontmatterFont,
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .paragraphStyle: para,
                    ], range: line.fullLineRange)

                case let .heading(level, markerRange, _):
                    let font = Self.headingFonts[level] ?? Self.bodyFont
                    let color: NSColor = level >= 5 ? .secondaryLabelColor : .labelColor
                    let spacingBefore: CGFloat = level == 1 ? 10 : (level == 2 ? 8 : 5)
                    let spacingAfter: CGFloat = level <= 2 ? 4 : 2
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.25, spacingBefore: spacingBefore, spacingAfter: spacingAfter, firstIndent: 0, headIndent: 0)

                    storage.addAttributes([
                        .font: font,
                        .foregroundColor: color,
                        .paragraphStyle: para,
                    ], range: line.lineRange)

                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: font,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case let .calloutHeader(type, _, markerRange, badgeRange, _, titleRange, depth):
                    let style = ObsidianCalloutStyle.style(for: type)
                    let baseIndent = CGFloat(max(0, depth - 1)) * 16
                    let indent = hideMarkers ? baseIndent + 32 : baseIndent + 12
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.4, spacingBefore: 6, spacingAfter: 2, firstIndent: indent, headIndent: indent)
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)

                    let headerTitleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
                    if titleRange.length > 0 {
                        storage.addAttributes([
                            .font: headerTitleFont,
                            .foregroundColor: style.accentColor,
                        ], range: titleRange)
                    }

                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                        storage.addAttributes(hiddenMarkerAttrs, range: badgeRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                        storage.addAttributes([
                            .font: Self.codeBoldFont,
                            .foregroundColor: style.accentColor.withAlphaComponent(0.75),
                        ], range: badgeRange)
                    }

                case let .calloutBody(_, markerRange, contentRange, depth):
                    let isCollapsedBody = isLive && collapsedBodyLines.contains(line.lineRange) && !isActiveLine
                    let indent = CGFloat(max(0, depth - 1)) * 16 + 14
                    let para = Self.makeParagraphStyle(
                        lineHeightMultiple: isCollapsedBody ? 1.15 : 1.45,
                        spacingBefore: isCollapsedBody ? 0 : 1,
                        spacingAfter: isCollapsedBody ? 0 : 2,
                        firstIndent: indent,
                        headIndent: indent
                    )
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    if contentRange.length > 0 {
                        if isCollapsedBody {
                            storage.addAttributes([
                                .font: Self.collapsedPreviewFont,
                                .foregroundColor: NSColor.tertiaryLabelColor.withAlphaComponent(0.45),
                            ], range: contentRange)
                        } else {
                            storage.addAttributes([
                                .foregroundColor: NSColor.labelColor,
                            ], range: contentRange)
                        }
                    }
                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case let .codeFence(markerRange, languageRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 2, spacingAfter: 2, firstIndent: 12, headIndent: 12)
                    if hideMarkers {
                        storage.addAttributes([
                            .font: Self.hiddenMarkerFont,
                            .foregroundColor: NSColor.clear,
                            .paragraphStyle: para,
                        ], range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                            .paragraphStyle: para,
                        ], range: markerRange)
                        if let langRange = languageRange, langRange.length > 0 {
                            storage.addAttributes([
                                .font: Self.codeBoldFont,
                                .foregroundColor: NSColor.secondaryLabelColor,
                            ], range: langRange)
                        }
                    }

                case .codeBlockBody:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
                    storage.addAttributes([
                        .font: Self.codeFont,
                        .foregroundColor: NSColor.labelColor,
                        .paragraphStyle: para,
                    ], range: line.fullLineRange)

                case let .mathFence(markerRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 3, spacingAfter: 3, firstIndent: 12, headIndent: 12)
                    storage.addAttributes([
                        .font: Self.mathBlockFont,
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .paragraphStyle: para,
                    ], range: line.lineRange)
                    if hideMarkers {
                        // Single-line `$$expr$$` only hides the opening/closing `$$` when inactive
                        let lineStr = ns.substring(with: markerRange)
                        let trimmed = lineStr.trimmingCharacters(in: .whitespaces)
                        if trimmed == "$$" {
                            storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                        } else {
                            let openRange = (lineStr as NSString).range(of: "$$")
                            if openRange.location != NSNotFound {
                                storage.addAttributes(hiddenMarkerAttrs, range: NSRange(location: markerRange.location + openRange.location, length: 2))
                            }
                            let closeRange = (lineStr as NSString).range(of: "$$", options: .backwards)
                            if closeRange.location != NSNotFound && closeRange.location > openRange.location {
                                storage.addAttributes(hiddenMarkerAttrs, range: NSRange(location: markerRange.location + closeRange.location, length: 2))
                            }
                        }
                    } else {
                        storage.addAttributes([
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case .mathBlockBody:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.4, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
                    storage.addAttributes([
                        .font: Self.mathBlockFont,
                        .foregroundColor: NSColor.labelColor,
                        .paragraphStyle: para,
                    ], range: line.fullLineRange)

                case let .commentBlockFence(markerRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 1, spacingAfter: 1, firstIndent: 4, headIndent: 4)
                    if hideMarkers {
                        storage.addAttributes([
                            .font: Self.hiddenMarkerFont,
                            .foregroundColor: NSColor.clear,
                            .paragraphStyle: para,
                        ], range: markerRange)
                    } else {
                        let italicCode = Self.mathInlineFont
                        storage.addAttributes([
                            .font: italicCode,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                            .paragraphStyle: para,
                        ], range: markerRange)
                    }

                case .commentBlockBody:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 4, headIndent: 4)
                    let italicBody = NSFontManager.shared.convert(Self.bodyFont, toHaveTrait: .italicFontMask)
                    storage.addAttributes([
                        .font: italicBody,
                        .foregroundColor: NSColor.tertiaryLabelColor,
                        .paragraphStyle: para,
                    ], range: line.fullLineRange)

                case .tableHeader:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 3, spacingAfter: 2, firstIndent: 8, headIndent: 8)
                    storage.addAttributes([
                        .font: Self.codeBoldFont,
                        .foregroundColor: NSColor.labelColor,
                        .paragraphStyle: para,
                    ], range: line.lineRange)
                    tintPipeCharacters(in: line.lineRange, ns: ns, storage: storage, color: .tertiaryLabelColor)

                case .tableSeparator:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.15, spacingBefore: 0, spacingAfter: 1, firstIndent: 8, headIndent: 8)
                    storage.addAttributes([
                        .font: Self.codeFont,
                        .foregroundColor: NSColor.tertiaryLabelColor,
                        .paragraphStyle: para,
                    ], range: line.lineRange)

                case .tableRow:
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 1, spacingAfter: 1, firstIndent: 8, headIndent: 8)
                    storage.addAttributes([
                        .font: Self.codeFont,
                        .foregroundColor: NSColor.labelColor,
                        .paragraphStyle: para,
                    ], range: line.lineRange)
                    tintPipeCharacters(in: line.lineRange, ns: ns, storage: storage, color: .tertiaryLabelColor)

                case let .blockquote(markerRange, contentRange, depth):
                    let indent = CGFloat(depth) * 16
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.45, spacingBefore: 1, spacingAfter: 1, firstIndent: indent, headIndent: indent)
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    if contentRange.length > 0 {
                        let italicBody = NSFontManager.shared.convert(Self.bodyFont, toHaveTrait: .italicFontMask)
                        storage.addAttributes([
                            .font: italicBody,
                            .foregroundColor: NSColor.secondaryLabelColor,
                        ], range: contentRange)
                    }
                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case let .checklist(indentWidth, markerRange, _, _, isChecked, contentRange):
                    let baseIndent = CGFloat(indentWidth) * 10
                    let para = Self.makeParagraphStyle(
                        lineHeightMultiple: 1.45,
                        spacingBefore: 1,
                        spacingAfter: 1,
                        firstIndent: hideMarkers ? baseIndent + 22 : baseIndent,
                        headIndent: hideMarkers ? baseIndent + 22 : baseIndent + 12
                    )
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    if isChecked && contentRange.length > 0 {
                        storage.addAttributes([
                            .foregroundColor: NSColor.secondaryLabelColor,
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        ], range: contentRange)
                    }
                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case let .unorderedList(indentWidth, markerRange, _):
                    let baseIndent = CGFloat(indentWidth) * 10
                    let para = Self.makeParagraphStyle(
                        lineHeightMultiple: 1.45,
                        spacingBefore: 1,
                        spacingAfter: 1,
                        firstIndent: hideMarkers ? baseIndent + 18 : baseIndent,
                        headIndent: hideMarkers ? baseIndent + 18 : baseIndent + 12
                    )
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case let .orderedList(indentWidth, _, _, markerRange, _):
                    let baseIndent = CGFloat(indentWidth) * 10
                    let para = Self.makeParagraphStyle(
                        lineHeightMultiple: 1.45,
                        spacingBefore: 1,
                        spacingAfter: 1,
                        firstIndent: baseIndent,
                        headIndent: baseIndent + 20
                    )
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    storage.addAttributes([
                        .foregroundColor: NSColor.tertiaryLabelColor,
                    ], range: markerRange)

                case let .footnoteDefinition(labelRange, contentRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.4, spacingBefore: 2, spacingAfter: 1, firstIndent: 0, headIndent: 22)
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    storage.addAttributes([
                        .font: Self.codeFont,
                        .foregroundColor: NSColor.tertiaryLabelColor,
                    ], range: labelRange)
                    if contentRange.length > 0 {
                        storage.addAttributes([
                            .font: NSFont.systemFont(ofSize: 13, weight: .regular),
                            .foregroundColor: NSColor.secondaryLabelColor,
                        ], range: contentRange)
                    }

                case let .horizontalRule(markerRange):
                    let para = Self.makeParagraphStyle(lineHeightMultiple: 1.2, spacingBefore: 8, spacingAfter: 8, firstIndent: 0, headIndent: 0)
                    storage.addAttributes([.paragraphStyle: para], range: line.lineRange)
                    if hideMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: markerRange)
                    } else {
                        storage.addAttributes([
                            .font: Self.codeFont,
                            .foregroundColor: NSColor.tertiaryLabelColor,
                        ], range: markerRange)
                    }

                case .paragraph:
                    break
                }
            }

            // Apply inline token styles
            for token in doc.inlineTokens {
                let isActiveToken = activeTokenSet.contains(token.fullRange)
                let hideTokenMarkers = isLive && !isActiveToken

                switch token {
                case let .escapedChar(_, slashRange, _):
                    if hideTokenMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: slashRange)
                    } else {
                        storage.addAttributes(revealedMarkerAttrs, range: slashRange)
                    }

                case let .inlineCode(_, openMarker, contentRange, closeMarker):
                    storage.addAttributes([
                        .font: Self.codeFont,
                    ], range: contentRange)
                    if hideTokenMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: openMarker)
                        storage.addAttributes(hiddenMarkerAttrs, range: closeMarker)
                    } else {
                        var markerAttrs = revealedMarkerAttrs
                        markerAttrs[.font] = Self.codeFont
                        storage.addAttributes(markerAttrs, range: openMarker)
                        storage.addAttributes(markerAttrs, range: closeMarker)
                    }

                case let .inlineMath(_, openMarker, contentRange, closeMarker):
                    storage.addAttributes([
                        .font: Self.mathInlineFont,
                    ], range: contentRange)
                    if hideTokenMarkers {
                        storage.addAttributes(hiddenMarkerAttrs, range: openMarker)
                        storage.addAttributes(hiddenMarkerAttrs, range: closeMarker)
                    } else {
                        var markerAttrs = revealedMarkerAttrs
                        markerAttrs[.font] = Self.mathInlineFont
                        storage.addAttributes(markerAttrs, range: openMarker)
                        storage.addAttributes(markerAttrs, range: closeMarker)
                    }

                case let .inlineComment(_, openMarker, contentRange, closeMarker):
                    let italicBody = NSFontManager.shared.convert(Self.bodyFont, toHaveTrait: .italicFontMask)
                    storage.addAttributes([
                        .font: italicBody,
                        .foregroundColor: NSColor.tertiaryLabelColor,
                    ], range: contentRange)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .highlight(_, openMarker, contentRange, closeMarker, _):
                    _ = contentRange
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .wikilink(_, openMarker, displayRange, closeMarker, _, _):
                    storage.addAttributes([
                        .foregroundColor: MainWindowTheme.accentLinkText,
                        .underlineStyle: NSUnderlineStyle.single.rawValue,
                    ], range: displayRange)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .link(_, openMarker, labelRange, closeMarker, _):
                    storage.addAttributes([
                        .foregroundColor: MainWindowTheme.accentLinkText,
                        .underlineStyle: NSUnderlineStyle.single.rawValue,
                    ], range: labelRange)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .footnoteRef(_, openMarker, labelRange, closeMarker):
                    storage.addAttributes([
                        .font: Self.footnoteRefFont,
                        .foregroundColor: MainWindowTheme.accentLinkText,
                        .baselineOffset: 3.0,
                    ], range: labelRange)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .timestamp(fullRange, _):
                    storage.addAttributes([
                        .font: Self.timestampFont,
                        .foregroundColor: Self.timestampTintForeground,
                    ], range: fullRange)

                case let .tag(fullRange, _):
                    storage.addAttributes([
                        .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
                        .foregroundColor: Self.tagPillForeground,
                    ], range: fullRange)

                case let .boldItalic(_, openMarker, contentRange, closeMarker):
                    applyFontTrait([.boldFontMask, .italicFontMask], to: contentRange, in: storage)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .bold(_, openMarker, contentRange, closeMarker):
                    applyFontTrait(.boldFontMask, to: contentRange, in: storage)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .italic(_, openMarker, contentRange, closeMarker):
                    applyFontTrait(.italicFontMask, to: contentRange, in: storage)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)

                case let .strikethrough(_, openMarker, contentRange, closeMarker):
                    storage.addAttributes([
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .foregroundColor: NSColor.secondaryLabelColor,
                    ], range: contentRange)
                    applyInlineMarkerStyle(hideMarkers: hideTokenMarkers, open: openMarker, close: closeMarker, in: storage, hiddenAttrs: hiddenMarkerAttrs, revealedAttrs: revealedMarkerAttrs)
                }
            }
        }
        storage.endEditing()
        isApplyingMarkdownStyle = false

        let activeBlockKind = newActiveLines.first.flatMap { firstRange in
            doc.lines.first(where: { $0.lineRange == firstRange })?.blockKind
        }
        typingAttributes = typingAttributes(for: activeBlockKind, defaultParagraph: bodyParagraph)
        needsDisplay = true
    }

    private func typingAttributes(for blockKind: ObsidianMarkdownEngine.BlockKind?, defaultParagraph: NSParagraphStyle) -> [NSAttributedString.Key: Any] {
        guard let blockKind else {
            return [
                .font: Self.bodyFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: defaultParagraph,
            ]
        }
        switch blockKind {
        case let .heading(level, _, _):
            let font = Self.headingFonts[level] ?? Self.bodyFont
            let color: NSColor = level >= 5 ? .secondaryLabelColor : .labelColor
            let spacingBefore: CGFloat = level == 1 ? 10 : (level == 2 ? 8 : 5)
            let spacingAfter: CGFloat = level <= 2 ? 4 : 2
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.25, spacingBefore: spacingBefore, spacingAfter: spacingAfter, firstIndent: 0, headIndent: 0)
            return [.font: font, .foregroundColor: color, .paragraphStyle: para]
        case .frontmatterFence, .frontmatterBody:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
            return [.font: Self.frontmatterFont, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: para]
        case .codeFence, .codeBlockBody:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
            return [.font: Self.codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
        case .mathFence, .mathBlockBody:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.4, spacingBefore: 0, spacingAfter: 0, firstIndent: 12, headIndent: 12)
            return [.font: Self.mathBlockFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
        case .commentBlockFence, .commentBlockBody:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 0, spacingAfter: 0, firstIndent: 4, headIndent: 4)
            let italicBody = NSFontManager.shared.convert(Self.bodyFont, toHaveTrait: .italicFontMask)
            return [.font: italicBody, .foregroundColor: NSColor.tertiaryLabelColor, .paragraphStyle: para]
        case .tableHeader:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 3, spacingAfter: 2, firstIndent: 8, headIndent: 8)
            return [.font: Self.codeBoldFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
        case .tableSeparator, .tableRow:
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.35, spacingBefore: 1, spacingAfter: 1, firstIndent: 8, headIndent: 8)
            return [.font: Self.codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
        case let .calloutHeader(type, _, _, _, _, _, depth):
            let style = ObsidianCalloutStyle.style(for: type)
            let indent = CGFloat(max(0, depth - 1)) * 16 + 12
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.4, spacingBefore: 6, spacingAfter: 2, firstIndent: indent, headIndent: indent)
            return [.font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: style.accentColor, .paragraphStyle: para]
        case let .calloutBody(_, _, _, depth):
            let indent = CGFloat(max(0, depth - 1)) * 16 + 14
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.45, spacingBefore: 1, spacingAfter: 2, firstIndent: indent, headIndent: indent)
            return [.font: Self.bodyFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
        case let .blockquote(_, _, depth):
            let indent = CGFloat(depth) * 16
            let para = Self.makeParagraphStyle(lineHeightMultiple: 1.45, spacingBefore: 1, spacingAfter: 1, firstIndent: indent, headIndent: indent)
            let italicBody = NSFontManager.shared.convert(Self.bodyFont, toHaveTrait: .italicFontMask)
            return [.font: italicBody, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: para]
        default:
            return [
                .font: Self.bodyFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: defaultParagraph,
            ]
        }
    }

    private func tintPipeCharacters(in lineRange: NSRange, ns: NSString, storage: NSTextStorage, color: NSColor) {
        let end = NSMaxRange(lineRange)
        var i = lineRange.location
        while i < end {
            let c = ns.character(at: i)
            if c == 0x5C {
                i += 2
                continue
            }
            if c == 0x7C {
                storage.addAttribute(.foregroundColor, value: color, range: NSRange(location: i, length: 1))
            }
            i += 1
        }
    }

    private func applyFontTrait(_ trait: NSFontTraitMask, to range: NSRange, in storage: NSTextStorage) {
        guard range.length > 0 else { return }
        storage.enumerateAttribute(.font, in: range, options: []) { value, subRange, _ in
            let currentFont = (value as? NSFont) ?? Self.bodyFont
            let converted = NSFontManager.shared.convert(currentFont, toHaveTrait: trait)
            storage.addAttribute(.font, value: converted, range: subRange)
        }
    }

    private func applyInlineMarkerStyle(
        hideMarkers: Bool,
        open: NSRange,
        close: NSRange,
        in storage: NSTextStorage,
        hiddenAttrs: [NSAttributedString.Key: Any],
        revealedAttrs: [NSAttributedString.Key: Any]
    ) {
        if hideMarkers {
            storage.addAttributes(hiddenAttrs, range: open)
            storage.addAttributes(hiddenAttrs, range: close)
        } else {
            storage.addAttributes(revealedAttrs, range: open)
            storage.addAttributes(revealedAttrs, range: close)
        }
    }

    private static func makeParagraphStyle(
        lineHeightMultiple: CGFloat,
        spacingBefore: CGFloat,
        spacingAfter: CGFloat,
        firstIndent: CGFloat,
        headIndent: CGFloat
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = lineHeightMultiple
        style.paragraphSpacingBefore = spacingBefore
        style.paragraphSpacing = spacingAfter
        style.firstLineHeadIndent = firstIndent
        style.headIndent = headIndent
        return style
    }

    // MARK: - Background & Decoration Drawing

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)

        guard !isHidden,
              bounds.width > 1,
              let layoutManager = layoutManager,
              let textContainer = textContainer,
              let storage = textStorage,
              storage.length > 0,
              parsedDocumentTextSnapshot == storage.string else {
            return
        }

        let totalLen = storage.length
        let glyphCount = layoutManager.numberOfGlyphs
        guard glyphCount > 0 else { return }

        let origin = textContainerOrigin
        let activeLineSet = Set(activeLineRanges)
        let isLive = (editingMode == .livePreview)
        let ns = storage.string as NSString

        let chipBg = MainWindowTheme.bgChip
        let borderSubtle = MainWindowTheme.borderSubtle

        // 1. Frontmatter card
        if let fmRange = parsedDocument.frontmatterBlock,
           NSMaxRange(fmRange) <= totalLen,
           fmRange.length > 0 {
            drawBlockCard(
                for: fmRange,
                fill: chipBg,
                border: borderSubtle,
                cornerRadius: 8,
                insetX: 0,
                padY: 4,
                visibleRect: rect,
                layoutManager: layoutManager,
                textContainer: textContainer,
                origin: origin
            )
        }

        // 2. Callout cards (drawn in document order so nested callouts layer cleanly)
        for callout in parsedDocument.calloutBlocks {
            guard NSMaxRange(callout.blockRange) <= totalLen, callout.blockRange.length > 0 else { continue }
            let style = ObsidianCalloutStyle.style(for: callout.type)
            let leftOffset = CGFloat(max(0, callout.depth - 1)) * 16
            let glyphRange = layoutManager.glyphRange(forCharacterRange: callout.blockRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }
            var cardRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            cardRect.origin.x = origin.x + leftOffset
            cardRect.origin.y += origin.y - 4
            cardRect.size.width = max(40, textContainer.containerSize.width - leftOffset)
            cardRect.size.height += 8
            guard cardRect.intersects(rect) else { continue }

            let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 8, yRadius: 8)
            style.backgroundColor.setFill()
            cardPath.fill()

            let barRect = NSRect(x: cardRect.minX, y: cardRect.minY, width: 3, height: cardRect.height)
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.5, yRadius: 1.5)
            style.accentColor.setFill()
            barPath.fill()
        }

        // 3. Fenced code block cards + language pill on inactive opening fence line
        for block in parsedDocument.fencedCodeBlocks {
            guard NSMaxRange(block.lineRange) <= totalLen, block.lineRange.length > 0 else { continue }
            guard let cardRect = drawBlockCard(
                for: block.lineRange,
                fill: chipBg,
                border: borderSubtle,
                cornerRadius: 8,
                insetX: 0,
                padY: 4,
                visibleRect: rect,
                layoutManager: layoutManager,
                textContainer: textContainer,
                origin: origin
            ) else { continue }

            if isLive, let lang = block.language, !lang.isEmpty {
                let openingLine = parsedDocument.lines.first(where: { $0.lineRange.location == block.lineRange.location })
                let isOpeningActive = openingLine.map { activeLineSet.contains($0.lineRange) } ?? false
                if !isOpeningActive {
                    drawLanguagePill(lang, inCard: cardRect, background: MainWindowTheme.bgChipActive, foreground: .secondaryLabelColor)
                }
            }
        }

        // 4. Math block cards
        for block in parsedDocument.mathBlocks {
            guard NSMaxRange(block.lineRange) <= totalLen, block.lineRange.length > 0 else { continue }
            drawBlockCard(
                for: block.lineRange,
                fill: Self.mathCardBackground,
                border: Self.mathCardBorder,
                cornerRadius: 8,
                insetX: 0,
                padY: 4,
                visibleRect: rect,
                layoutManager: layoutManager,
                textContainer: textContainer,
                origin: origin
            )
        }

        // 5. Pipe table header tint, alternating row tint, hairline border grid
        for table in parsedDocument.tableBlocks {
            guard NSMaxRange(table.lineRange) <= totalLen, table.lineRange.length > 0 else { continue }
            drawTableDecorations(
                for: table,
                ns: ns,
                visibleRect: rect,
                layoutManager: layoutManager,
                textContainer: textContainer,
                origin: origin,
                totalLen: totalLen,
                borderColor: borderSubtle
            )
        }

        // 6. Inline pills (code, math, highlight, wikilink embed, footnote ref, timestamp, tag)
        for token in parsedDocument.inlineTokens {
            switch token {
            case let .inlineCode(_, _, contentRange, _):
                drawInlinePill(for: contentRange, fill: chipBg, cornerRadius: 4, padX: 3, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .inlineMath(_, _, contentRange, _):
                drawInlinePill(for: contentRange, fill: Self.mathInlineBackground, cornerRadius: 4, padX: 3, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .highlight(_, _, contentRange, _, color):
                let fill = Self.highlightColors[color] ?? Self.highlightColors[.defaultYellow]!
                drawInlinePill(for: contentRange, fill: fill, cornerRadius: 3.5, padX: 2, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .wikilink(_, _, displayRange, _, _, isEmbed) where isEmbed:
                drawInlinePill(for: displayRange, fill: Self.embedPillBackground, cornerRadius: 4, padX: 3, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .footnoteRef(_, _, labelRange, _):
                drawInlinePill(for: labelRange, fill: Self.footnoteRefBackground, cornerRadius: 3.5, padX: 2.5, padY: 0.5, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .timestamp(fullRange, _):
                drawInlinePill(for: fullRange, fill: Self.timestampTintBackground, cornerRadius: 4, padX: 2.5, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            case let .tag(fullRange, _):
                drawInlinePill(for: fullRange, fill: Self.tagPillBackground, cornerRadius: 4, padX: 3, padY: 1, visibleRect: rect, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen)
            default:
                break
            }
        }

        // 7. Per-line visual decorations (callout icons/chevrons, blockquotes, HR, bullets, checkboxes)
        for line in parsedDocument.lines {
            guard NSMaxRange(line.lineRange) <= totalLen else { continue }
            let isActiveLine = activeLineSet.contains(line.lineRange)
            let hideDecoratedMarker = isLive && !isActiveLine

            switch line.blockKind {
            case let .calloutHeader(type, foldState, _, _, _, titleRange, depth):
                guard hideDecoratedMarker,
                      let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen),
                      lineRect.intersects(rect) else { continue }
                let style = ObsidianCalloutStyle.style(for: type)
                let baseIndent = CGFloat(max(0, depth - 1)) * 16
                let iconRect = NSRect(x: origin.x + baseIndent + 10, y: lineRect.minY + (lineRect.height - 14) / 2, width: 14, height: 14)
                drawSFSymbol(style.sfSymbolName, in: iconRect, color: style.accentColor, pointSize: 12.5, weight: .semibold)

                if titleRange.length == 0 {
                    let defaultAttrs: [NSAttributedString.Key: Any] = [
                        .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                        .foregroundColor: style.accentColor,
                    ]
                    let titleNS = style.defaultTitle as NSString
                    let size = titleNS.size(withAttributes: defaultAttrs)
                    titleNS.draw(
                        in: NSRect(x: origin.x + baseIndent + 32, y: lineRect.minY + (lineRect.height - size.height) / 2, width: size.width, height: size.height),
                        withAttributes: defaultAttrs
                    )
                }

                if foldState != .none {
                    let chevronName = (foldState == .collapsed) ? "chevron.right" : "chevron.down"
                    let chevronRect = NSRect(x: origin.x + textContainer.containerSize.width - 24, y: lineRect.minY + (lineRect.height - 12) / 2, width: 12, height: 12)
                    drawSFSymbol(chevronName, in: chevronRect, color: style.accentColor.withAlphaComponent(0.85), pointSize: 10.5, weight: .semibold)
                }

            case let .blockquote(_, _, depth):
                guard let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen),
                      lineRect.intersects(rect) else { continue }
                borderSubtle.setFill()
                for level in 0..<depth {
                    let barRect = NSRect(x: origin.x + CGFloat(level) * 16 + 2, y: lineRect.minY + 2, width: 3, height: max(12, lineRect.height - 4))
                    NSBezierPath(roundedRect: barRect, xRadius: 1.5, yRadius: 1.5).fill()
                }

            case .horizontalRule:
                guard hideDecoratedMarker,
                      let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen),
                      lineRect.intersects(rect) else { continue }
                borderSubtle.setFill()
                NSRect(x: origin.x, y: lineRect.midY, width: textContainer.containerSize.width, height: 1).fill()

            case let .unorderedList(indentWidth, _, _):
                guard hideDecoratedMarker,
                      let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen),
                      lineRect.intersects(rect) else { continue }
                let baseIndent = CGFloat(indentWidth) * 10
                let dotSize: CGFloat = 5
                let dotRect = NSRect(
                    x: origin.x + baseIndent + 5,
                    y: lineRect.minY + (min(22, lineRect.height) - dotSize) / 2,
                    width: dotSize,
                    height: dotSize
                )
                let oval = NSBezierPath(ovalIn: dotRect)
                if indentWidth >= 2 {
                    NSColor.secondaryLabelColor.setStroke()
                    oval.lineWidth = 1.2
                    oval.stroke()
                } else {
                    NSColor.secondaryLabelColor.setFill()
                    oval.fill()
                }

            case let .checklist(indentWidth, _, _, statusChar, _, _):
                guard hideDecoratedMarker else { continue }
                guard let boxRect = checkboxVisualRect(for: line, indentWidth: indentWidth, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen),
                      boxRect.intersects(rect) else { continue }
                drawCheckbox(in: boxRect, status: statusChar)

            default:
                break
            }
        }
    }

    @discardableResult
    private func drawBlockCard(
        for charRange: NSRange,
        fill: NSColor,
        border: NSColor,
        cornerRadius: CGFloat,
        insetX: CGFloat,
        padY: CGFloat,
        visibleRect: NSRect,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer,
        origin: NSPoint
    ) -> NSRect? {
        let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }
        var cardRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        cardRect.origin.x = origin.x + insetX
        cardRect.origin.y += origin.y - padY
        cardRect.size.width = max(20, textContainer.containerSize.width - insetX * 2)
        cardRect.size.height += padY * 2
        guard cardRect.intersects(visibleRect) else { return nil }

        let path = NSBezierPath(roundedRect: cardRect, xRadius: cornerRadius, yRadius: cornerRadius)
        fill.setFill()
        path.fill()
        border.setStroke()
        path.lineWidth = 1
        path.stroke()
        return cardRect
    }

    private func drawLanguagePill(_ language: String, inCard cardRect: NSRect, background: NSColor, foreground: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Self.badgeLabelFont,
            .foregroundColor: foreground,
        ]
        let text = language.lowercased() as NSString
        let textSize = text.size(withAttributes: attrs)
        let pillWidth = textSize.width + 10
        let pillHeight = textSize.height + 3
        let pillRect = NSRect(
            x: cardRect.maxX - pillWidth - 8,
            y: cardRect.minY + 6,
            width: pillWidth,
            height: pillHeight
        )
        background.setFill()
        NSBezierPath(roundedRect: pillRect, xRadius: 4, yRadius: 4).fill()
        text.draw(in: NSRect(x: pillRect.minX + 5, y: pillRect.minY + 1.5, width: textSize.width, height: textSize.height), withAttributes: attrs)
    }

    private func drawTableDecorations(
        for table: ObsidianMarkdownEngine.TableBlock,
        ns: NSString,
        visibleRect: NSRect,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer,
        origin: NSPoint,
        totalLen: Int,
        borderColor: NSColor
    ) {
        let glyphRange = layoutManager.glyphRange(forCharacterRange: table.lineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return }
        var tableRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
        tableRect.origin.x = origin.x
        tableRect.origin.y += origin.y - 2
        tableRect.size.width = textContainer.containerSize.width
        tableRect.size.height += 4
        guard tableRect.intersects(visibleRect) else { return }

        let outerPath = NSBezierPath(roundedRect: tableRect, xRadius: 6, yRadius: 6)
        MainWindowTheme.bgCanvas.setFill()
        outerPath.fill()

        var dataRowCounter = 0
        var rowLineBottoms: [CGFloat] = []
        var columnPipeXs: [CGFloat] = []

        for rowRange in table.rowLineRanges {
            guard NSMaxRange(rowRange) <= totalLen,
                  let rowRect = safeLineFragmentRect(for: rowRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen) else {
                continue
            }
            let fullRowRect = NSRect(x: tableRect.minX, y: rowRect.minY, width: tableRect.width, height: rowRect.height)

            if rowRange == table.rowLineRanges.first {
                // Header row tint
                Self.tableHeaderBackground.setFill()
                NSBezierPath(roundedRect: fullRowRect, xRadius: 4, yRadius: 4).fill()

                // Collect inner unescaped pipe x positions for crisp vertical column dividers
                var i = rowRange.location
                let end = NSMaxRange(rowRange)
                while i < end {
                    let c = ns.character(at: i)
                    if c == 0x5C {
                        i += 2
                        continue
                    }
                    if c == 0x7C {
                        let glyphIdx = layoutManager.glyphIndexForCharacter(at: i)
                        if glyphIdx < layoutManager.numberOfGlyphs {
                            let gRect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIdx, length: 1), in: textContainer)
                            let xPos = origin.x + gRect.midX
                            if xPos > tableRect.minX + 12 && xPos < tableRect.maxX - 12 {
                                columnPipeXs.append(xPos)
                            }
                        }
                    }
                    i += 1
                }
            } else if table.rowLineRanges.count > 1 && rowRange == table.rowLineRanges[1] {
                // Separator row
            } else {
                if dataRowCounter % 2 == 1 {
                    Self.tableAltRowBackground.setFill()
                    fullRowRect.fill()
                }
                dataRowCounter += 1
            }
            rowLineBottoms.append(rowRect.maxY)
        }

        // Hairline grid dividers
        borderColor.setStroke()
        for bottomY in rowLineBottoms.dropLast() {
            let line = NSBezierPath()
            line.lineWidth = 0.75
            line.move(to: NSPoint(x: tableRect.minX, y: bottomY))
            line.line(to: NSPoint(x: tableRect.maxX, y: bottomY))
            line.stroke()
        }
        for colX in columnPipeXs {
            let vLine = NSBezierPath()
            vLine.lineWidth = 0.5
            vLine.move(to: NSPoint(x: colX, y: tableRect.minY))
            vLine.line(to: NSPoint(x: colX, y: tableRect.maxY))
            vLine.stroke()
        }

        borderColor.setStroke()
        outerPath.lineWidth = 1
        outerPath.stroke()
    }

    private func drawSFSymbol(_ name: String, in rect: NSRect, color: NSColor, pointSize: CGFloat, weight: NSFont.Weight) {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(.init(paletteColors: [color]))
        guard let configured = base.withSymbolConfiguration(config) else { return }
        let imgSize = configured.size
        let drawRect = NSRect(
            x: rect.midX - imgSize.width / 2,
            y: rect.midY - imgSize.height / 2,
            width: imgSize.width,
            height: imgSize.height
        )
        configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
    }

    private func drawInlinePill(
        for range: NSRange,
        fill: NSColor,
        cornerRadius: CGFloat,
        padX: CGFloat,
        padY: CGFloat,
        visibleRect: NSRect,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer,
        origin: NSPoint,
        totalLen: Int
    ) {
        guard range.length > 0, NSMaxRange(range) <= totalLen else { return }
        let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return }

        fill.setFill()
        layoutManager.enumerateEnclosingRects(forGlyphRange: glyphRange, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { rawRect, _ in
            guard rawRect.width > 0.5 && rawRect.height > 0.5 else { return }
            let pillRect = NSRect(
                x: rawRect.origin.x + origin.x - padX,
                y: rawRect.origin.y + origin.y - padY,
                width: rawRect.width + padX * 2,
                height: rawRect.height + padY * 2
            )
            if pillRect.intersects(visibleRect) {
                NSBezierPath(roundedRect: pillRect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            }
        }
    }

    private func safeLineFragmentRect(
        for charRange: NSRange,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer,
        origin: NSPoint,
        totalLen: Int
    ) -> NSRect? {
        guard charRange.location < totalLen else { return nil }
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: charRange.location)
        guard glyphIndex < layoutManager.numberOfGlyphs else { return nil }
        var rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        rect.origin.x += origin.x
        rect.origin.y += origin.y
        return rect
    }

    private func checkboxVisualRect(
        for line: ObsidianMarkdownEngine.ParsedLine,
        indentWidth: Int,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer,
        origin: NSPoint,
        totalLen: Int
    ) -> NSRect? {
        guard let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen) else {
            return nil
        }
        let size: CGFloat = 14
        let baseIndent = CGFloat(indentWidth) * 10
        return NSRect(
            x: origin.x + baseIndent + 1,
            y: lineRect.minY + (min(22, lineRect.height) - size) / 2,
            width: size,
            height: size
        )
    }

    private func drawCheckbox(in rect: NSRect, status: Character) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 3.5, yRadius: 3.5)
        switch status {
        case "x", "X":
            NSColor.controlAccentColor.setFill()
            path.fill()
            let check = NSBezierPath()
            check.move(to: NSPoint(x: rect.minX + 3.2, y: rect.midY + 0.3))
            check.line(to: NSPoint(x: rect.minX + 5.8, y: rect.minY + 10.2))
            check.line(to: NSPoint(x: rect.maxX - 3.0, y: rect.minY + 4.0))
            NSColor.white.setStroke()
            check.lineWidth = 1.7
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            check.stroke()

        case "-":
            Self.taskCancelColor.withAlphaComponent(0.18).setFill()
            path.fill()
            Self.taskCancelColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
            let dash = NSBezierPath()
            dash.move(to: NSPoint(x: rect.minX + 3.5, y: rect.midY))
            dash.line(to: NSPoint(x: rect.maxX - 3.5, y: rect.midY))
            dash.lineWidth = 1.6
            dash.lineCapStyle = .round
            dash.stroke()

        case "?":
            Self.taskQuestionColor.withAlphaComponent(0.16).setFill()
            path.fill()
            Self.taskQuestionColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
            drawCheckboxGlyph("?", in: rect, color: Self.taskQuestionColor)

        case ">":
            Self.taskForwardColor.withAlphaComponent(0.16).setFill()
            path.fill()
            Self.taskForwardColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
            drawCheckboxGlyph(">", in: rect, color: Self.taskForwardColor)

        case "!":
            Self.taskImportantColor.withAlphaComponent(0.16).setFill()
            path.fill()
            Self.taskImportantColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
            drawCheckboxGlyph("!", in: rect, color: Self.taskImportantColor)

        default: // ' '
            MainWindowTheme.bgCanvas.setFill()
            path.fill()
            NSColor.tertiaryLabelColor.setStroke()
            path.lineWidth = 1.25
            path.stroke()
        }
    }

    private func drawCheckboxGlyph(_ glyph: String, in rect: NSRect, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .bold),
            .foregroundColor: color,
        ]
        let nsGlyph = glyph as NSString
        let size = nsGlyph.size(withAttributes: attrs)
        nsGlyph.draw(
            in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height),
            withAttributes: attrs
        )
    }

    // MARK: - Hit Testing

    private func checkboxTargets() -> [CheckboxHitTarget] {
        guard editingMode == .livePreview,
              !hasMarkedText(),
              !isHidden,
              bounds.width > 1,
              let layoutManager = layoutManager,
              let textContainer = textContainer,
              let storage = textStorage,
              storage.length > 0,
              parsedDocumentTextSnapshot == storage.string else {
            return []
        }
        let origin = textContainerOrigin
        let totalLen = storage.length
        let activeLineSet = Set(activeLineRanges)
        var targets: [CheckboxHitTarget] = []

        for line in parsedDocument.lines {
            guard !activeLineSet.contains(line.lineRange),
                  case let .checklist(indentWidth, _, checkboxRange, statusChar, _, _) = line.blockKind,
                  let boxRect = checkboxVisualRect(for: line, indentWidth: indentWidth, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen) else {
                continue
            }
            targets.append(CheckboxHitTarget(
                checkboxRange: checkboxRange,
                visualRect: boxRect,
                hitRect: boxRect.insetBy(dx: -4, dy: -4),
                statusChar: statusChar
            ))
        }
        return targets
    }

    private func calloutFoldTargets() -> [CalloutFoldHitTarget] {
        guard editingMode == .livePreview,
              !hasMarkedText(),
              !isHidden,
              bounds.width > 1,
              let layoutManager = layoutManager,
              let textContainer = textContainer,
              let storage = textStorage,
              storage.length > 0,
              parsedDocumentTextSnapshot == storage.string else {
            return []
        }
        let origin = textContainerOrigin
        let totalLen = storage.length
        let activeLineSet = Set(activeLineRanges)
        var targets: [CalloutFoldHitTarget] = []

        for line in parsedDocument.lines {
            guard !activeLineSet.contains(line.lineRange),
                  case let .calloutHeader(_, foldState, _, _, _, _, depth) = line.blockKind,
                  let lineRect = safeLineFragmentRect(for: line.lineRange, layoutManager: layoutManager, textContainer: textContainer, origin: origin, totalLen: totalLen) else {
                continue
            }
            let baseIndent = CGFloat(max(0, depth - 1)) * 16
            let iconHitRect = NSRect(x: origin.x + baseIndent + 6, y: lineRect.minY, width: 22, height: lineRect.height)
            var hitRects = [iconHitRect]
            if foldState != .none {
                let chevronHitRect = NSRect(x: origin.x + textContainer.containerSize.width - 32, y: lineRect.minY, width: 28, height: lineRect.height)
                hitRects.append(chevronHitRect)
            }
            targets.append(CalloutFoldHitTarget(headerLineRange: line.lineRange, hitRects: hitRects))
        }
        return targets
    }

    private func characterIndexAt(viewPoint point: NSPoint) -> Int? {
        guard let layoutManager = layoutManager,
              let textContainer = textContainer,
              !string.isEmpty else {
            return nil
        }
        let containerPoint = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyphCount = layoutManager.numberOfGlyphs
        guard glyphCount > 0 else { return nil }
        let glyphIndex = layoutManager.glyphIndex(for: containerPoint, in: textContainer)
        guard glyphIndex < glyphCount else { return nil }
        let glyphRect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1), in: textContainer)
        guard glyphRect.insetBy(dx: -2, dy: -2).contains(containerPoint) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyphIndex)
    }

    private func linkURLAt(viewPoint point: NSPoint) -> URL? {
        guard !hasMarkedText(),
              parsedDocumentTextSnapshot == string,
              let charIndex = characterIndexAt(viewPoint: point) else { return nil }
        for token in parsedDocument.inlineTokens {
            if case let .link(_, _, labelRange, _, urlString) = token,
               NSLocationInRange(charIndex, labelRange) {
                let encoded = urlString.replacingOccurrences(of: " ", with: "%20")
                if let url = URL(string: encoded) ?? URL(string: urlString),
                   let scheme = url.scheme?.lowercased() {
                    if scheme == "mailto" {
                        let recipient = url.absoluteString.dropFirst("mailto:".count).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !recipient.isEmpty {
                            return url
                        }
                    } else if (scheme == "http" || scheme == "https"),
                              let host = url.host,
                              !host.isEmpty {
                        return url
                    }
                }
            }
        }
        return nil
    }

    private func wikilinkTargetAt(viewPoint point: NSPoint) -> String? {
        guard !hasMarkedText(),
              parsedDocumentTextSnapshot == string,
              let charIndex = characterIndexAt(viewPoint: point) else { return nil }
        for token in parsedDocument.inlineTokens {
            if case let .wikilink(_, _, displayRange, _, target, _) = token,
               NSLocationInRange(charIndex, displayRange) {
                return target
            }
        }
        return nil
    }

    private func tagNameAt(viewPoint point: NSPoint) -> String? {
        guard !hasMarkedText(),
              parsedDocumentTextSnapshot == string,
              let charIndex = characterIndexAt(viewPoint: point) else { return nil }
        for token in parsedDocument.inlineTokens {
            if case let .tag(fullRange, name) = token,
               NSLocationInRange(charIndex, fullRange) {
                return name
            }
        }
        return nil
    }

    private func isOverCommandClickableToken(at viewPoint: NSPoint) -> Bool {
        return (onTimestampSeek != nil && timestampAt(viewPoint: viewPoint) != nil)
            || wikilinkTargetAt(viewPoint: viewPoint) != nil
            || (onSearchTag != nil && tagNameAt(viewPoint: viewPoint) != nil)
            || linkURLAt(viewPoint: viewPoint) != nil
    }

    // MARK: - Popover Management

    private func updatePopovers() {
        guard !hasMarkedText(),
              !isApplyingMarkdownStyle,
              let window = window,
              window.firstResponder === self else {
            dismissPopovers()
            return
        }

        let sel = selectedRange()

        if let wikiTrigger = ObsidianMarkdownEngine.wikilinkQuery(in: string, selectedRange: sel) {
            slashPopover.dismiss()
            activeSlashTrigger = nil
            activeWikilinkTrigger = wikiTrigger
            let candidates = wikilinkSuggestionsProvider?() ?? []
            let anchor = caretScreenRect()
            if wikilinkPopover.isVisible {
                wikilinkPopover.updateQuery(wikiTrigger.query, candidates: candidates, anchorRect: anchor)
            } else {
                wikilinkPopover.show(
                    relativeTo: anchor,
                    candidates: candidates,
                    query: wikiTrigger.query,
                    hostWindow: self.window,
                    appearance: self.effectiveAppearance
                ) { [weak self] selectedTitle in
                    self?.acceptWikilink(selectedTitle)
                }
            }
            return
        }

        if let slashTrigger = ObsidianMarkdownEngine.slashCommandQuery(in: string, selectedRange: sel) {
            wikilinkPopover.dismiss()
            activeWikilinkTrigger = nil
            activeSlashTrigger = slashTrigger
            let anchor = caretScreenRect()
            if slashPopover.isVisible {
                slashPopover.updateQuery(slashTrigger.query, anchorRect: anchor)
            } else {
                slashPopover.show(
                    relativeTo: anchor,
                    query: slashTrigger.query,
                    hostWindow: self.window,
                    appearance: self.effectiveAppearance
                ) { [weak self] item in
                    self?.acceptSlashCommand(item)
                }
            }
            return
        }

        dismissPopovers()
    }

    private func dismissPopovers() {
        slashPopover.dismiss()
        wikilinkPopover.dismiss()
        floatingToolbar?.dismiss()
        activeSlashTrigger = nil
        activeWikilinkTrigger = nil
    }

    private func notifyFormatStateChanged() {
        let state = currentActiveFormatState()
        let canUndo = undoManager?.canUndo ?? false
        let canRedo = undoManager?.canRedo ?? false
        onSelectionFormatStateChanged?(state, canUndo, canRedo)
    }

    private func updateFloatingSelectionToolbar() {
        guard floatingSelectionToolbarEnabled,
              !hasMarkedText(),
              !isApplyingMarkdownStyle,
              !slashPopover.isVisible,
              !wikilinkPopover.isVisible,
              let window = window,
              window.isKeyWindow,
              window.firstResponder === self,
              selectedRange().length > 0 else {
            floatingToolbar?.dismiss()
            return
        }
        let rect = caretScreenRect()
        guard rect != .zero else {
            floatingToolbar?.dismiss()
            return
        }
        let toolbar = floatingToolbar ?? {
            let created = MarkdownFloatingSelectionToolbar(actions: makeToolbarActions())
            created.defaultHighlightColor = defaultHighlightColor
            floatingToolbar = created
            return created
        }()
        toolbar.show(above: rect, state: currentActiveFormatState(), appearance: effectiveAppearance, parentWindow: window)
    }

    private func makeToolbarActions() -> MarkdownEditingToolbarActions {
        MarkdownEditingToolbarActions(
            onUndo: { [weak self] in self?.undoEdit() },
            onRedo: { [weak self] in self?.redoEdit() },
            onSetHeading: { [weak self] level in self?.setHeadingLevel(level) },
            onToggleBold: { [weak self] in self?.toggleBold() },
            onToggleItalic: { [weak self] in self?.toggleItalic() },
            onToggleStrikethrough: { [weak self] in self?.toggleStrikethrough() },
            onToggleInlineCode: { [weak self] in self?.toggleInlineCode() },
            onApplyHighlight: { [weak self] color in self?.applyHighlight(color) },
            onToggleBullet: { [weak self] in self?.toggleBulletList() },
            onToggleOrdered: { [weak self] in self?.toggleOrderedList() },
            onToggleChecklist: { [weak self] in self?.toggleChecklist() },
            onOutdent: { [weak self] in self?.outdentSelection() },
            onIndent: { [weak self] in self?.indentSelection() },
            onToggleBlockquote: { [weak self] in self?.toggleBlockquote() },
            onInsertCallout: { [weak self] type in self?.insertCallout(type: type) },
            onInsertLink: { [weak self] in self?.insertLinkAction() },
            onInsertSnippet: { [weak self] snippet in self?.insertBlockSnippetAction(snippet) },
            onInsertWikilink: { [weak self] in self?.insertWikilinkTrigger() },
            onInsertTimestamp: { [weak self] in self?.onInsertTimestampRequested?() },
            onChangeToolbarMode: { [weak self] mode in self?.onToolbarModeChangeRequested?(mode) }
        )
    }

    private func acceptSlashCommand(_ item: MarkdownSlashCommandItem) {
        guard let trigger = activeSlashTrigger else { return }
        activeSlashTrigger = nil
        let nsLen = (string as NSString).length
        guard trigger.triggerRange.location >= 0, NSMaxRange(trigger.triggerRange) <= nsLen else { return }

        editorUndoManager.beginUndoGrouping()
        defer { editorUndoManager.endUndoGrouping() }

        // Remove the `/query` trigger first so callbacks insert cleanly at the caret.
        applyEdit(ObsidianMarkdownEngine.EditResult(
            replaceRange: trigger.triggerRange,
            replacement: "",
            newSelection: NSRange(location: trigger.triggerRange.location, length: 0)
        ))

        if item.id == "timestamp" {
            onInsertTimestampRequested?()
        } else if let snippet = ObsidianMarkdownEngine.BlockSnippet(rawValue: item.id) {
            applyEdit(ObsidianMarkdownEngine.insertBlockSnippet(in: string, selectedRange: selectedRange(), snippet: snippet))
        }
    }

    private func acceptWikilink(_ selectedTitle: String) {
        guard let trigger = activeWikilinkTrigger else { return }
        activeWikilinkTrigger = nil
        let ns = string as NSString
        let nsLen = ns.length
        guard trigger.triggerRange.location >= 0, NSMaxRange(trigger.triggerRange) <= nsLen else { return }

        // Consume an existing closing `]]` on the same line (before any `[` or newline) so we never produce `[[Title]]]]`.
        var replaceEnd = NSMaxRange(trigger.triggerRange)
        var scanIdx = replaceEnd
        while scanIdx + 1 < nsLen {
            let c = ns.character(at: scanIdx)
            if c == 0x0A || c == 0x0D || c == 0x5B {
                break
            }
            if c == 0x5D && ns.character(at: scanIdx + 1) == 0x5D {
                replaceEnd = scanIdx + 2
                break
            }
            scanIdx += 1
        }
        let replaceRange = NSRange(location: trigger.triggerRange.location, length: replaceEnd - trigger.triggerRange.location)

        let replacement = "[[\(selectedTitle)]]"
        let replacementLen = (replacement as NSString).length
        applyEdit(ObsidianMarkdownEngine.EditResult(
            replaceRange: replaceRange,
            replacement: replacement,
            newSelection: NSRange(location: replaceRange.location + replacementLen, length: 0)
        ))
    }

    private func caretScreenRect() -> NSRect {
        let sel = selectedRange()
        var screenRect = firstRect(forCharacterRange: sel, actualRange: nil)
        if screenRect == .zero {
            guard let window = window else { return .zero }
            let fallbackLocal = NSRect(x: bounds.minX + textContainerOrigin.x, y: bounds.minY + textContainerOrigin.y, width: 2, height: 18)
            let inWindow = convert(fallbackLocal, to: nil)
            screenRect = window.convertToScreen(inWindow)
        }
        guard let window = window, let clipView = enclosingScrollView?.contentView else {
            return screenRect
        }
        let clipInWindow = clipView.convert(clipView.bounds, to: nil)
        let clipOnScreen = window.convertToScreen(clipInWindow)
        let probeRect = NSRect(
            x: screenRect.origin.x,
            y: screenRect.origin.y,
            width: max(screenRect.width, 1),
            height: max(screenRect.height, 1)
        )
        let intersection = probeRect.intersection(clipOnScreen)
        if intersection.isNull || intersection.height < 1 {
            return .zero
        }
        return NSRect(
            x: intersection.origin.x,
            y: intersection.origin.y,
            width: min(screenRect.width, intersection.width),
            height: intersection.height
        )
    }

    // MARK: - Edit Application

    private func applyEdit(_ result: ObsidianMarkdownEngine.EditResult) {
        if result.replaceRange.length == 0 && result.replacement.isEmpty {
            let maxLoc = (string as NSString).length
            let clampedLoc = max(0, min(result.newSelection.location, maxLoc))
            let clampedLen = max(0, min(result.newSelection.length, maxLoc - clampedLoc))
            setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
            return
        }
        guard shouldChangeText(in: result.replaceRange, replacementString: result.replacement) else { return }
        isApplyingBulkEdit = true
        replaceCharacters(in: result.replaceRange, with: result.replacement)
        let maxLoc = (string as NSString).length
        let clampedLoc = max(0, min(result.newSelection.location, maxLoc))
        let clampedLen = max(0, min(result.newSelection.length, maxLoc - clampedLoc))
        setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
        isApplyingBulkEdit = false
        didChangeText()
    }

    private func adjustedSelection(_ prior: NSRange, after edit: ObsidianMarkdownEngine.EditResult, newLength: Int) -> NSRange {
        let editStart = edit.replaceRange.location
        let editEnd = NSMaxRange(edit.replaceRange)
        let replacementLen = (edit.replacement as NSString).length
        let delta = replacementLen - edit.replaceRange.length

        var newLoc = prior.location
        var newLen = prior.length
        let priorEnd = NSMaxRange(prior)

        if priorEnd <= editStart {
            // Strictly before edit
        } else if prior.location >= editEnd {
            newLoc += delta
        } else {
            if prior.location > editStart {
                newLoc = editStart + min(prior.location - editStart, replacementLen)
            }
            if priorEnd >= editEnd {
                newLen = max(0, (priorEnd + delta) - newLoc)
            } else {
                newLen = max(0, min(priorEnd, editStart + replacementLen) - newLoc)
            }
        }

        let clampedLoc = max(0, min(newLoc, newLength))
        let clampedLen = max(0, min(newLen, newLength - clampedLoc))
        return NSRange(location: clampedLoc, length: clampedLen)
    }

    func toggleCheckboxAtTestingIndex(_ checkboxRange: NSRange) -> Bool {
        guard let edit = ObsidianMarkdownEngine.toggleCheckbox(at: checkboxRange, in: string) else { return false }
        applyEdit(edit)
        return true
    }

    // MARK: - Mouse & Keyboard Interactions

    override func mouseDown(with event: NSEvent) {
        let viewPoint = convert(event.locationInWindow, from: nil)

        // Direct click on inactive checklist checkbox or callout fold icon/chevron (no ⌘ required)
        if !event.modifierFlags.contains(.command) {
            if let hit = checkboxTargets().first(where: { $0.hitRect.contains(viewPoint) }),
               let edit = ObsidianMarkdownEngine.toggleCheckbox(at: hit.checkboxRange, in: string) {
                let priorSelection = selectedRange()
                focusEditorIfNeeded()
                let newLen = (string as NSString).length + (edit.replacement as NSString).length - edit.replaceRange.length
                let restored = adjustedSelection(priorSelection, after: edit, newLength: newLen)
                applyEdit(ObsidianMarkdownEngine.EditResult(
                    replaceRange: edit.replaceRange,
                    replacement: edit.replacement,
                    newSelection: restored
                ))
                return
            }
            if let foldHit = calloutFoldTargets().first(where: { target in target.hitRects.contains(where: { $0.contains(viewPoint) }) }),
               let edit = ObsidianMarkdownEngine.toggleCalloutFold(at: foldHit.headerLineRange, in: string) {
                let priorSelection = selectedRange()
                focusEditorIfNeeded()
                let newLen = (string as NSString).length + (edit.replacement as NSString).length - edit.replaceRange.length
                let restored = adjustedSelection(priorSelection, after: edit, newLength: newLen)
                applyEdit(ObsidianMarkdownEngine.EditResult(
                    replaceRange: edit.replaceRange,
                    replacement: edit.replacement,
                    newSelection: restored
                ))
                return
            }
        }

        // ⌘-click timestamp seeking, wikilinks, tags, and safe Markdown links
        if event.modifierFlags.contains(.command) {
            if let onTimestampSeek, let seconds = timestampAt(viewPoint: viewPoint) {
                onTimestampSeek(seconds)
                return
            }
            if let target = wikilinkTargetAt(viewPoint: viewPoint) {
                onOpenWikilink?(target)
                return
            }
            if let onSearchTag, let tagName = tagNameAt(viewPoint: viewPoint) {
                onSearchTag(tagName)
                return
            }
            if let url = linkURLAt(viewPoint: viewPoint) {
                NSWorkspace.shared.open(url)
                return
            }
        }

        super.mouseDown(with: event)
    }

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
        let viewPoint = convert(event.locationInWindow, from: nil)
        let hoveredLink = linkURLAt(viewPoint: viewPoint)
        self.toolTip = hoveredLink?.absoluteString
        if !event.modifierFlags.contains(.command) {
            if checkboxTargets().contains(where: { $0.hitRect.contains(viewPoint) })
                || calloutFoldTargets().contains(where: { target in target.hitRects.contains(where: { $0.contains(viewPoint) }) }) {
                NSCursor.pointingHand.set()
                return
            }
        } else if isOverCommandClickableToken(at: viewPoint) {
            NSCursor.pointingHand.set()
            return
        }
        super.mouseMoved(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        super.flagsChanged(with: event)
        guard let window = window else { return }
        let windowPoint = window.mouseLocationOutsideOfEventStream
        if isCoveredByOverlay(atWindowPoint: windowPoint) {
            return
        }
        let viewPoint = convert(windowPoint, from: nil)
        guard bounds.contains(viewPoint) else { return }
        if event.modifierFlags.contains(.command), isOverCommandClickableToken(at: viewPoint) {
            NSCursor.pointingHand.set()
        } else if !event.modifierFlags.contains(.command),
                  (checkboxTargets().contains(where: { $0.hitRect.contains(viewPoint) })
                   || calloutFoldTargets().contains(where: { target in target.hitRects.contains(where: { $0.contains(viewPoint) }) })) {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.iBeam.set()
        }
    }

    override func doCommand(by selector: Selector) {
        if !hasMarkedText(), wikilinkPopover.isVisible {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                wikilinkPopover.moveSelection(delta: -1)
                return
            case #selector(NSResponder.moveDown(_:)):
                wikilinkPopover.moveSelection(delta: 1)
                return
            case #selector(NSResponder.insertNewline(_:)),
                 #selector(NSResponder.insertTab(_:)):
                if wikilinkPopover.confirmSelection() { return }
            case #selector(NSResponder.cancelOperation(_:)):
                dismissPopovers()
                return
            default:
                break
            }
        } else if !hasMarkedText(), slashPopover.isVisible {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                slashPopover.moveSelection(delta: -1)
                return
            case #selector(NSResponder.moveDown(_:)):
                slashPopover.moveSelection(delta: 1)
                return
            case #selector(NSResponder.insertNewline(_:)),
                 #selector(NSResponder.insertTab(_:)):
                if slashPopover.confirmSelection() { return }
            case #selector(NSResponder.cancelOperation(_:)):
                dismissPopovers()
                return
            default:
                break
            }
        }
        super.doCommand(by: selector)
    }

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(),
           !wikilinkPopover.isVisible,
           !slashPopover.isVisible,
           (event.keyCode == 36 || event.keyCode == 76) {
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if flags == .shift,
               let edit = ObsidianMarkdownEngine.handleShiftReturn(in: string, selectedRange: selectedRange()) {
                applyEdit(edit)
                return
            }
        }
        super.keyDown(with: event)
    }

    override func insertNewline(_ sender: Any?) {
        if !hasMarkedText(), wikilinkPopover.isVisible, wikilinkPopover.confirmSelection() {
            return
        }
        if !hasMarkedText(), slashPopover.isVisible, slashPopover.confirmSelection() {
            return
        }
        if !hasMarkedText(),
           let edit = ObsidianMarkdownEngine.handleReturn(in: string, selectedRange: selectedRange()) {
            applyEdit(edit)
            return
        }
        super.insertNewline(sender)
    }

    override func insertLineBreak(_ sender: Any?) {
        if !hasMarkedText(),
           let edit = ObsidianMarkdownEngine.handleShiftReturn(in: string, selectedRange: selectedRange()) {
            applyEdit(edit)
            return
        }
        super.insertLineBreak(sender)
    }

    override func insertTab(_ sender: Any?) {
        if !hasMarkedText(), wikilinkPopover.isVisible, wikilinkPopover.confirmSelection() {
            return
        }
        if !hasMarkedText(), slashPopover.isVisible, slashPopover.confirmSelection() {
            return
        }
        if !hasMarkedText(),
           let edit = ObsidianMarkdownEngine.handleTab(in: string, selectedRange: selectedRange(), isShift: false) {
            applyEdit(edit)
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        if !hasMarkedText(),
           let edit = ObsidianMarkdownEngine.handleTab(in: string, selectedRange: selectedRange(), isShift: true) {
            applyEdit(edit)
            return
        }
        super.insertBacktab(sender)
    }

    override func deleteBackward(_ sender: Any?) {
        if !hasMarkedText(),
           let edit = ObsidianMarkdownEngine.smartBackspace(in: string, selectedRange: selectedRange()) {
            applyEdit(edit)
            return
        }
        super.deleteBackward(sender)
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        if !hasMarkedText(),
           let typed = string as? String,
           typed.count == 1 {
            let sel = selectedRange()
            if sel.length > 0,
               let edit = ObsidianMarkdownEngine.wrapSelectionOnDelimiter(in: self.string, selectedRange: sel, typed: typed) {
                applyEdit(edit)
                return
            } else if sel.length == 0,
                      let edit = ObsidianMarkdownEngine.autoPairOnTypedChar(in: self.string, selectedRange: sel, typed: typed) {
                applyEdit(edit)
                return
            }
        }
        super.insertText(string, replacementRange: replacementRange)
    }

    override func paste(_ sender: Any?) {
        if !hasMarkedText(),
           selectedRange().length > 0,
           let pasted = NSPasteboard.general.string(forType: .string),
           let edit = ObsidianMarkdownEngine.smartPasteURL(in: string, selectedRange: selectedRange(), pastedText: pasted) {
            applyEdit(edit)
            return
        }
        super.paste(sender)
    }

    override func copy(_ sender: Any?) {
        if !hasMarkedText(),
           selectedRange().length == 0,
           let lineRange = ObsidianMarkdownEngine.lineRangeForEmptySelectionCopyOrCut(in: string, selectedRange: selectedRange()) {
            let lineText = (string as NSString).substring(with: lineRange)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(lineText, forType: .string)
            return
        }
        super.copy(sender)
    }

    override func cut(_ sender: Any?) {
        if !hasMarkedText(),
           selectedRange().length == 0,
           let lineRange = ObsidianMarkdownEngine.lineRangeForEmptySelectionCopyOrCut(in: string, selectedRange: selectedRange()) {
            let lineText = (string as NSString).substring(with: lineRange)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(lineText, forType: .string)
            applyEdit(ObsidianMarkdownEngine.EditResult(
                replaceRange: lineRange,
                replacement: "",
                newSelection: NSRange(location: lineRange.location, length: 0)
            ))
            return
        }
        super.cut(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, !hasMarkedText() else {
            return super.performKeyEquivalent(with: event)
        }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])

        // ⌥↑ / ⌥↓: move lines up/down
        if flags == .option {
            guard isEditable else { return super.performKeyEquivalent(with: event) }
            if event.keyCode == 126 {
                if let edit = ObsidianMarkdownEngine.moveLines(in: string, selectedRange: selectedRange(), up: true) {
                    applyEdit(edit)
                }
                return true
            }
            if event.keyCode == 125 {
                if let edit = ObsidianMarkdownEngine.moveLines(in: string, selectedRange: selectedRange(), up: false) {
                    applyEdit(edit)
                }
                return true
            }
        }

        guard let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }

        if flags == .command {
            if chars == "t", let onInsertTimestampRequested, isEditable {
                onInsertTimestampRequested()
                return true
            }
            guard isEditable else { return super.performKeyEquivalent(with: event) }
            switch chars {
            case "b":
                applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "**", close: "**"))
                return true
            case "i":
                applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "*", close: "*"))
                return true
            case "e", "`":
                applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "`", close: "`"))
                return true
            case "k":
                applyEdit(ObsidianMarkdownEngine.insertLink(in: string, selectedRange: selectedRange()))
                return true
            case "l":
                applyEdit(ObsidianMarkdownEngine.toggleCheckboxLines(in: string, selectedRange: selectedRange()))
                return true
            default:
                break
            }
        } else if flags == [.command, .shift] {
            if chars == "m" {
                toggleEditingMode()
                return true
            }
            guard isEditable else { return super.performKeyEquivalent(with: event) }
            switch chars {
            case "x":
                applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "~~", close: "~~"))
                return true
            case "h":
                applyHighlight(defaultHighlightColor)
                return true
            case "k":
                applyEdit(ObsidianMarkdownEngine.deleteCurrentLines(in: string, selectedRange: selectedRange()))
                return true
            default:
                break
            }
        }

        return super.performKeyEquivalent(with: event)
    }

    // MARK: - Context Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        menu.addItem(.separator())

        // Format ▸
        let formatItem = NSMenuItem(title: "Format", action: nil, keyEquivalent: "")
        let formatMenu = NSMenu(title: "Format")
        addContextItem("Bold", action: #selector(contextFormatBold), key: "b", mods: .command, to: formatMenu)
        addContextItem("Italic", action: #selector(contextFormatItalic), key: "i", mods: .command, to: formatMenu)
        addContextItem("Code", action: #selector(contextFormatCode), key: "e", mods: .command, to: formatMenu)
        addContextItem("Strikethrough", action: #selector(contextFormatStrikethrough), key: "x", mods: [.command, .shift], to: formatMenu)
        addContextItem("Highlight", action: #selector(contextFormatHighlight), key: "h", mods: [.command, .shift], to: formatMenu)
        formatMenu.addItem(.separator())
        addContextItem("Link", action: #selector(contextInsertLink), key: "k", mods: .command, to: formatMenu)
        addContextItem("Task", action: #selector(contextToggleTask), key: "l", mods: .command, to: formatMenu)
        formatItem.submenu = formatMenu
        menu.addItem(formatItem)

        // Insert ▸
        let insertItem = NSMenuItem(title: "Insert", action: nil, keyEquivalent: "")
        let insertMenu = NSMenu(title: "Insert")
        let snippetItems: [(String, ObsidianMarkdownEngine.BlockSnippet)] = [
            ("Heading 1", .h1),
            ("Heading 2", .h2),
            ("Heading 3", .h3),
            ("Callout", .callout),
            ("Code Block", .code),
            ("Math Block", .math),
            ("Table", .table),
            ("Quote", .quote),
            ("Horizontal Rule", .hr),
            ("Comment", .comment),
            ("Footnote", .footnote),
        ]
        for (title, snippet) in snippetItems {
            let item = NSMenuItem(title: title, action: #selector(contextInsertSnippet(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = snippet.rawValue
            insertMenu.addItem(item)
        }
        insertItem.submenu = insertMenu
        menu.addItem(insertItem)

        // Change Callout Type ▸ (when right-clicking or caret is on a callout line)
        let viewPoint = convert(event.locationInWindow, from: nil)
        let probeChar = characterIndexAt(viewPoint: viewPoint) ?? selectedRange().location
        let activeDoc = (parsedDocumentTextSnapshot == string) ? parsedDocument : ObsidianMarkdownEngine.parse(text: string)
        if !hasMarkedText(),
           let calloutBlock = activeDoc.calloutBlocks.last(where: {
               probeChar >= $0.blockRange.location && probeChar <= NSMaxRange($0.blockRange)
           }) {
            contextMenuTargetCalloutHeaderRange = calloutBlock.headerLineRange
            let currentCanonical = ObsidianCalloutStyle.style(for: calloutBlock.type).canonicalType

            let calloutItem = NSMenuItem(title: "Change Callout Type", action: nil, keyEquivalent: "")
            let calloutMenu = NSMenu(title: "Change Callout Type")
            for style in ObsidianCalloutStyle.allCanonicalTypes {
                let entry = NSMenuItem(title: style.defaultTitle, action: #selector(contextChangeCalloutType(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = style.canonicalType
                if style.canonicalType == currentCanonical {
                    entry.state = .on
                }
                calloutMenu.addItem(entry)
            }
            calloutItem.submenu = calloutMenu
            menu.addItem(calloutItem)
        } else {
            contextMenuTargetCalloutHeaderRange = nil
        }

        menu.addItem(.separator())
        if onCopyNotesMarkdown != nil {
            addContextItem("Copy notes Markdown", action: #selector(contextCopyNotesMarkdown), key: "", mods: [], to: menu)
        }
        let modeTitle = (editingMode == .livePreview) ? "Switch to Source Mode" : "Switch to Live Preview"
        addContextItem(modeTitle, action: #selector(contextToggleEditingMode), key: "m", mods: [.command, .shift], to: menu)

        if onToolbarModeChangeRequested != nil {
            let toolbarMenuItem = NSMenuItem(title: "Editing Toolbar", action: nil, keyEquivalent: "")
            let toolbarMenu = NSMenu(title: "Editing Toolbar")
            for mode in EditingToolbarMode.allCases {
                let entry = NSMenuItem(title: mode.displayTitle, action: #selector(contextSelectToolbarMode(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = mode.rawValue
                toolbarMenu.addItem(entry)
            }
            toolbarMenuItem.submenu = toolbarMenu
            menu.addItem(toolbarMenuItem)
        }

        return menu
    }

    private func addContextItem(_ title: String, action: Selector, key: String, mods: NSEvent.ModifierFlags, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        item.target = self
        menu.addItem(item)
    }

    @objc private func contextFormatBold() {
        applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "**", close: "**"))
    }

    @objc private func contextFormatItalic() {
        applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "*", close: "*"))
    }

    @objc private func contextFormatCode() {
        applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "`", close: "`"))
    }

    @objc private func contextFormatStrikethrough() {
        applyEdit(ObsidianMarkdownEngine.toggleInlineWrap(in: string, selectedRange: selectedRange(), open: "~~", close: "~~"))
    }

    @objc private func contextFormatHighlight() {
        applyHighlight(defaultHighlightColor)
    }

    @objc private func contextInsertLink() {
        applyEdit(ObsidianMarkdownEngine.insertLink(in: string, selectedRange: selectedRange()))
    }

    @objc private func contextToggleTask() {
        applyEdit(ObsidianMarkdownEngine.toggleCheckboxLines(in: string, selectedRange: selectedRange()))
    }

    @objc private func contextInsertSnippet(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let snippet = ObsidianMarkdownEngine.BlockSnippet(rawValue: raw) else { return }
        applyEdit(ObsidianMarkdownEngine.insertBlockSnippet(in: string, selectedRange: selectedRange(), snippet: snippet))
    }

    @objc private func contextChangeCalloutType(_ sender: NSMenuItem) {
        defer { contextMenuTargetCalloutHeaderRange = nil }
        guard let headerRange = contextMenuTargetCalloutHeaderRange,
              let newType = sender.representedObject as? String,
              let edit = ObsidianMarkdownEngine.changeCalloutType(in: string, headerLineRange: headerRange, newType: newType) else { return }
        applyEdit(edit)
    }

    @objc private func contextCopyNotesMarkdown() {
        onCopyNotesMarkdown?()
    }

    @objc private func contextToggleEditingMode() {
        toggleEditingMode()
    }

    @objc private func contextSelectToolbarMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = EditingToolbarMode(rawValue: raw) else { return }
        onToolbarModeChangeRequested?(mode)
    }
}
