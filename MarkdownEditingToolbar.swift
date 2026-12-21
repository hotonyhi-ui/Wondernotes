import AppKit
import Foundation

// MARK: - Actions

struct MarkdownEditingToolbarActions {
    var onUndo: () -> Void
    var onRedo: () -> Void
    var onSetHeading: (Int) -> Void
    var onToggleBold: () -> Void
    var onToggleItalic: () -> Void
    var onToggleStrikethrough: () -> Void
    var onToggleInlineCode: () -> Void
    var onApplyHighlight: (ObsidianMarkdownEngine.HighlightColor) -> Void
    var onToggleBullet: () -> Void
    var onToggleOrdered: () -> Void
    var onToggleChecklist: () -> Void
    var onOutdent: () -> Void
    var onIndent: () -> Void
    var onToggleBlockquote: () -> Void
    var onInsertCallout: (String) -> Void
    var onInsertLink: () -> Void
    var onInsertSnippet: (ObsidianMarkdownEngine.BlockSnippet) -> Void
    var onInsertWikilink: () -> Void
    var onInsertTimestamp: () -> Void
    var onChangeToolbarMode: (EditingToolbarMode) -> Void
    var onOpenToolbarSettings: (() -> Void)? = nil
}

// MARK: - Shared Helpers

private func toolbarResolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
    var resolved = color.cgColor
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.cgColor
    }
    return resolved
}

enum ToolbarHighlightSwatches {
    static func color(for highlight: ObsidianMarkdownEngine.HighlightColor) -> NSColor {
        switch highlight {
        case .defaultYellow: return NSColor(srgbRed: 0.92, green: 0.70, blue: 0.03, alpha: 1.0)
        case .red: return NSColor(srgbRed: 0.94, green: 0.27, blue: 0.27, alpha: 1.0)
        case .orange: return NSColor(srgbRed: 0.98, green: 0.45, blue: 0.09, alpha: 1.0)
        case .yellow: return NSColor(srgbRed: 0.98, green: 0.80, blue: 0.08, alpha: 1.0)
        case .green: return NSColor(srgbRed: 0.13, green: 0.77, blue: 0.37, alpha: 1.0)
        case .blue: return NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 1.0)
        case .purple: return NSColor(srgbRed: 0.66, green: 0.33, blue: 0.97, alpha: 1.0)
        }
    }

    static func displayName(for highlight: ObsidianMarkdownEngine.HighlightColor) -> String {
        switch highlight {
        case .defaultYellow: return "Default Yellow"
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        }
    }

    static func swatchImage(color: NSColor, diameter: CGFloat = 10) -> NSImage {
        let image = NSImage(size: NSSize(width: diameter, height: diameter))
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 0.5, y: 0.5, width: diameter - 1, height: diameter - 1)).fill()
        image.unlockFocus()
        return image
    }
}

private final class ToolbarDividerView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        updateColor()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        updateColor()
    }

    private func updateColor() {
        layer?.backgroundColor = toolbarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }
}

private final class ToolbarIconButton: NSButton {
    var isActiveFormat: Bool = false {
        didSet { refreshAppearance() }
    }
    var showsDropdownChevron: Bool = false
    var highlightUnderlineColor: NSColor? {
        didSet { needsDisplay = true }
    }

    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private let baseWidth: CGFloat
    private let chevronView: NSImageView?

    override var acceptsFirstResponder: Bool { false }

    init(
        symbolName: String? = nil,
        titleText: String? = nil,
        titleFont: NSFont? = nil,
        strikethrough: Bool = false,
        toolTip: String,
        width: CGFloat = 26,
        dropdown: Bool = false,
        target: AnyObject?,
        action: Selector
    ) {
        self.baseWidth = width
        self.showsDropdownChevron = dropdown
        if dropdown {
            let iv = NSImageView()
            iv.translatesAutoresizingMaskIntoConstraints = false
            let cfg = NSImage.SymbolConfiguration(pointSize: 7, weight: .bold)
            iv.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg)
            iv.contentTintColor = .secondaryLabelColor
            self.chevronView = iv
        } else {
            self.chevronView = nil
        }

        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .none
        refusesFirstResponder = true
        self.toolTip = toolTip
        self.target = target
        self.action = action

        if let symbolName {
            let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
            image = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?
                .withSymbolConfiguration(cfg)
            imagePosition = dropdown ? .imageLeft : .imageOnly
            title = ""
        } else if let titleText {
            let font = titleFont ?? .systemFont(ofSize: 12.5, weight: .semibold)
            if strikethrough {
                attributedTitle = NSAttributedString(
                    string: titleText,
                    attributes: [
                        .font: font,
                        .foregroundColor: NSColor.labelColor,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    ]
                )
            } else {
                self.font = font
                self.title = titleText
            }
            imagePosition = .noImage
            alignment = dropdown ? .left : .center
        }

        if let chevronView {
            addSubview(chevronView)
            NSLayoutConstraint.activate([
                chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
                chevronView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 0.5),
                chevronView.widthAnchor.constraint(equalToConstant: 8),
                chevronView.heightAnchor.constraint(equalToConstant: 8),
            ])
        }

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: 24),
        ])

        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setHeadingBadge(level: Int) {
        let label = level >= 1 && level <= 6 ? "H\(level)" : "H"
        font = .systemFont(ofSize: level >= 1 ? 10.5 : 12, weight: .bold)
        title = label
        isActiveFormat = level >= 1 && level <= 6
    }

    override var isEnabled: Bool {
        didSet { refreshAppearance() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        refreshAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        refreshAppearance()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if let color = highlightUnderlineColor {
            color.setFill()
            let rect = NSRect(x: 6, y: bounds.height - 4, width: showsDropdownChevron ? 12 : 14, height: 2)
            NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
        }
    }

    func refreshAppearance() {
        if !isEnabled {
            layer?.backgroundColor = nil
            alphaValue = 0.4
            contentTintColor = .secondaryLabelColor
            chevronView?.contentTintColor = .tertiaryLabelColor
            return
        }
        alphaValue = 1.0
        if isActiveFormat {
            layer?.backgroundColor = toolbarResolvedCGColor(NSColor.controlAccentColor.withAlphaComponent(0.16), for: self)
            contentTintColor = .controlAccentColor
            chevronView?.contentTintColor = .controlAccentColor
        } else if isHovered {
            layer?.backgroundColor = toolbarResolvedCGColor(MainWindowTheme.bgChip, for: self)
            contentTintColor = .labelColor
            chevronView?.contentTintColor = .labelColor
        } else {
            layer?.backgroundColor = nil
            contentTintColor = .labelColor
            chevronView?.contentTintColor = .secondaryLabelColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
        needsDisplay = true
    }
}

private final class ToolbarCliplessScrollView: NSScrollView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point)
    }
}

// MARK: - Top Fixed Editing Toolbar View

final class MarkdownEditingToolbarView: NSView {
    static let barHeight: CGFloat = 34

    private let actions: MarkdownEditingToolbarActions
    private var currentMode: EditingToolbarMode = .top
    private var defaultHighlightColor: ObsidianMarkdownEngine.HighlightColor = .defaultYellow
    private var currentState = ObsidianMarkdownEngine.ActiveFormatState()
    private var groupViews: [[NSView]] = []
    private var groupDividers: [NSView] = []

    private let scrollView = ToolbarCliplessScrollView()
    private let contentStack = NSStackView()
    private let trailingStack = NSStackView()

    private var undoButton: ToolbarIconButton!
    private var redoButton: ToolbarIconButton!
    private var headingButton: ToolbarIconButton!
    private var boldButton: ToolbarIconButton!
    private var italicButton: ToolbarIconButton!
    private var strikeButton: ToolbarIconButton!
    private var codeButton: ToolbarIconButton!
    private var highlightButton: ToolbarIconButton!
    private var bulletButton: ToolbarIconButton!
    private var orderedButton: ToolbarIconButton!
    private var checklistButton: ToolbarIconButton!
    private var outdentButton: ToolbarIconButton!
    private var indentButton: ToolbarIconButton!
    private var quoteButton: ToolbarIconButton!
    private var calloutButton: ToolbarIconButton!
    private var linkButton: ToolbarIconButton!
    private var insertButton: ToolbarIconButton!
    private var modeButton: ToolbarIconButton!

    private var allButtons: [ToolbarIconButton] = []

    init(actions: MarkdownEditingToolbarActions) {
        self.actions = actions
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.automaticallyAdjustsContentInsets = false

        contentStack.orientation = .horizontal
        contentStack.alignment = .centerY
        contentStack.spacing = 2
        contentStack.edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let docContainer = NSView()
        docContainer.translatesAutoresizingMaskIntoConstraints = false
        docContainer.addSubview(contentStack)
        scrollView.documentView = docContainer
        addSubview(scrollView)

        // Build groups
        undoButton = makeBtn(symbol: "arrow.uturn.backward", tip: "Undo (⌘Z)", action: #selector(handleUndo))
        redoButton = makeBtn(symbol: "arrow.uturn.forward", tip: "Redo (⌘⇧Z)", action: #selector(handleRedo))
        redoButton.isEnabled = false
        let undoGroup: [NSView] = [undoButton, redoButton]
        addItems(undoGroup)
        let div0 = addDivider()

        headingButton = makeBtn(title: "H", font: .systemFont(ofSize: 12, weight: .bold), tip: "Headings", width: 32, dropdown: true, action: #selector(handleHeadingMenu))
        let headingsGroup: [NSView] = [headingButton]
        addItems(headingsGroup)
        let div1 = addDivider()

        boldButton = makeBtn(title: "B", font: .systemFont(ofSize: 12.5, weight: .bold), tip: "Bold (⌘B)", action: #selector(handleBold))
        italicButton = makeBtn(title: "I", font: NSFontManager.shared.convert(.systemFont(ofSize: 12.5, weight: .medium), toHaveTrait: .italicFontMask), tip: "Italic (⌘I)", action: #selector(handleItalic))
        strikeButton = makeBtn(title: "S", font: .systemFont(ofSize: 12, weight: .medium), strikethrough: true, tip: "Strikethrough (⌘⇧X)", action: #selector(handleStrike))
        codeButton = makeBtn(symbol: "chevron.left.forwardslash.chevron.right", tip: "Inline Code (⌘E / ⌘`)", action: #selector(handleCode))
        highlightButton = makeBtn(symbol: "highlighter", tip: "Highlight Color (⌘⇧H)", width: 33, dropdown: true, action: #selector(handleHighlightMenu))
        highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: defaultHighlightColor)
        let inlineGroup: [NSView] = [boldButton, italicButton, strikeButton, codeButton, highlightButton]
        addItems(inlineGroup)
        let div2 = addDivider()

        bulletButton = makeBtn(symbol: "list.bullet", tip: "Bullet List", action: #selector(handleBullet))
        orderedButton = makeBtn(symbol: "list.number", tip: "Numbered List", action: #selector(handleOrdered))
        checklistButton = makeBtn(symbol: "checklist", tip: "Task Checklist (⌘L)", action: #selector(handleChecklist))
        outdentButton = makeBtn(symbol: "decrease.indent", tip: "Outdent (⇧Tab)", action: #selector(handleOutdent))
        indentButton = makeBtn(symbol: "increase.indent", tip: "Indent (Tab)", action: #selector(handleIndent))
        let listsGroup: [NSView] = [bulletButton, orderedButton, checklistButton, outdentButton, indentButton]
        addItems(listsGroup)
        let div3 = addDivider()

        quoteButton = makeBtn(symbol: "text.quote", tip: "Blockquote", action: #selector(handleQuote))
        calloutButton = makeBtn(symbol: "info.circle", tip: "Insert Callout", width: 32, dropdown: true, action: #selector(handleCalloutMenu))
        linkButton = makeBtn(symbol: "link", tip: "Insert Link (⌘K)", action: #selector(handleLink))
        insertButton = makeBtn(symbol: "plus", tip: "Insert More…", width: 30, dropdown: true, action: #selector(handleInsertMenu))
        let blocksGroup: [NSView] = [quoteButton, calloutButton, linkButton, insertButton]
        addItems(blocksGroup)

        groupViews = [undoGroup, headingsGroup, inlineGroup, listsGroup, blocksGroup]
        groupDividers = [div0, div1, div2, div3]

        // Pinned trailing mode switch
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 4
        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        let modeDivider = makeDividerView()
        modeButton = makeBtn(symbol: "rectangle.topthird.inset.filled", tip: "Editing Toolbar Position", action: #selector(handleModeMenu))
        trailingStack.addArrangedSubview(modeDivider)
        trailingStack.addArrangedSubview(modeButton)
        addSubview(trailingStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.barHeight),

            trailingStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            trailingStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingStack.leadingAnchor, constant: -4),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            contentStack.leadingAnchor.constraint(equalTo: docContainer.leadingAnchor),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: docContainer.trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: docContainer.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: docContainer.bottomAnchor),

            docContainer.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            docContainer.bottomAnchor.constraint(equalTo: scrollView.contentView.bottomAnchor),
            docContainer.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            docContainer.heightAnchor.constraint(equalTo: scrollView.contentView.heightAnchor),
            docContainer.widthAnchor.constraint(greaterThanOrEqualTo: contentStack.widthAnchor),
        ])

        updateSurfaceAppearance()
    }

    private func makeBtn(
        symbol: String? = nil,
        title: String? = nil,
        font: NSFont? = nil,
        strikethrough: Bool = false,
        tip: String,
        width: CGFloat = 26,
        dropdown: Bool = false,
        action: Selector
    ) -> ToolbarIconButton {
        let btn = ToolbarIconButton(
            symbolName: symbol,
            titleText: title,
            titleFont: font,
            strikethrough: strikethrough,
            toolTip: tip,
            width: width,
            dropdown: dropdown,
            target: self,
            action: action
        )
        allButtons.append(btn)
        return btn
    }

    private func addItems(_ views: [NSView]) {
        for v in views { contentStack.addArrangedSubview(v) }
    }

    private func makeDividerView() -> NSView {
        let d = ToolbarDividerView()
        NSLayoutConstraint.activate([
            d.widthAnchor.constraint(equalToConstant: 1),
            d.heightAnchor.constraint(equalToConstant: 16),
        ])
        return d
    }

    @discardableResult
    private func addDivider() -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        let d = makeDividerView()
        wrapper.addSubview(d)
        NSLayoutConstraint.activate([
            wrapper.widthAnchor.constraint(equalToConstant: 7),
            wrapper.heightAnchor.constraint(equalToConstant: 16),
            d.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            d.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        contentStack.addArrangedSubview(wrapper)
        return wrapper
    }

    // MARK: - Public API

    func updateActiveState(_ state: ObsidianMarkdownEngine.ActiveFormatState, canUndo: Bool, canRedo: Bool) {
        currentState = state
        undoButton.isEnabled = canUndo
        redoButton.isEnabled = canRedo
        headingButton.setHeadingBadge(level: state.headingLevel)
        boldButton.isActiveFormat = state.isBold
        italicButton.isActiveFormat = state.isItalic
        strikeButton.isActiveFormat = state.isStrikethrough
        codeButton.isActiveFormat = state.isInlineCode
        highlightButton.isActiveFormat = state.isHighlight
        if let hlColor = state.highlightColor {
            highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: hlColor)
        } else {
            highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: defaultHighlightColor)
        }
        bulletButton.isActiveFormat = state.isBullet
        orderedButton.isActiveFormat = state.isOrdered
        checklistButton.isActiveFormat = state.isChecklist
        quoteButton.isActiveFormat = state.isBlockquote
        calloutButton.isActiveFormat = (state.calloutType != nil)
    }

    func updateToolbarMode(_ mode: EditingToolbarMode) {
        currentMode = mode
    }

    func applyPreferences(_ prefs: EditingToolbarPreferences) {
        currentMode = prefs.mode
        defaultHighlightColor = ObsidianMarkdownEngine.HighlightColor(rawValue: prefs.defaultHighlightColorRaw) ?? .defaultYellow

        let visibility = [
            prefs.showUndoRedoGroup,
            prefs.showHeadingsGroup,
            prefs.showInlineFormatGroup,
            prefs.showListsGroup,
            prefs.showBlocksInsertGroup,
        ]

        for (index, views) in groupViews.enumerated() where index < visibility.count {
            let hidden = !visibility[index]
            for view in views {
                view.isHidden = hidden
            }
        }

        // Only show a divider between visible groups so no dangling or doubled dividers appear.
        for (dividerIndex, divider) in groupDividers.enumerated() {
            let hasLeft = visibility[0...dividerIndex].contains(true)
            let hasRight = visibility[(dividerIndex + 1)...].contains(true)
            divider.isHidden = !(hasLeft && hasRight)
        }

        if currentState.highlightColor == nil {
            highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: defaultHighlightColor)
        }
    }

    // MARK: - Menu Popups

    private func popMenu(_ menu: NSMenu, below button: NSButton) {
        let anchor = NSPoint(x: 0, y: button.bounds.height + 3)
        menu.popUp(positioning: nil, at: anchor, in: button)
    }

    // MARK: - Handlers

    @objc private func handleUndo() { actions.onUndo() }
    @objc private func handleRedo() { actions.onRedo() }
    @objc private func handleBold() { actions.onToggleBold() }
    @objc private func handleItalic() { actions.onToggleItalic() }
    @objc private func handleStrike() { actions.onToggleStrikethrough() }
    @objc private func handleCode() { actions.onToggleInlineCode() }
    @objc private func handleBullet() { actions.onToggleBullet() }
    @objc private func handleOrdered() { actions.onToggleOrdered() }
    @objc private func handleChecklist() { actions.onToggleChecklist() }
    @objc private func handleOutdent() { actions.onOutdent() }
    @objc private func handleIndent() { actions.onIndent() }
    @objc private func handleQuote() { actions.onToggleBlockquote() }
    @objc private func handleLink() { actions.onInsertLink() }

    @objc private func handleHeadingMenu() {
        let menu = ToolbarMenus.headingMenu(activeLevel: currentState.headingLevel, target: self, action: #selector(selectHeadingItem(_:)))
        popMenu(menu, below: headingButton)
    }

    @objc private func handleHighlightMenu() {
        let menu = ToolbarMenus.highlightMenu(activeColor: currentState.highlightColor, target: self, action: #selector(selectHighlightItem(_:)))
        popMenu(menu, below: highlightButton)
    }

    @objc private func handleCalloutMenu() {
        let menu = ToolbarMenus.calloutMenu(activeType: currentState.calloutType, target: self, action: #selector(selectCalloutItem(_:)))
        popMenu(menu, below: calloutButton)
    }

    @objc private func handleInsertMenu() {
        let menu = ToolbarMenus.insertMenu(target: self, snippetAction: #selector(selectSnippetItem(_:)), wikilinkAction: #selector(selectWikilinkItem), timestampAction: #selector(selectTimestampItem))
        popMenu(menu, below: insertButton)
    }

    @objc private func handleModeMenu() {
        let menu = NSMenu()
        for mode in EditingToolbarMode.allCases {
            let item = NSMenuItem(title: mode.displayTitle, action: #selector(selectModeItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == currentMode) ? .on : .off
            menu.addItem(item)
        }
        if actions.onOpenToolbarSettings != nil {
            menu.addItem(.separator())
            let prefsItem = NSMenuItem(title: "Toolbar Preferences…", action: #selector(selectToolbarSettingsItem), keyEquivalent: "")
            prefsItem.target = self
            menu.addItem(prefsItem)
        }
        popMenu(menu, below: modeButton)
    }

    @objc private func selectHeadingItem(_ sender: NSMenuItem) { actions.onSetHeading(sender.tag) }
    @objc private func selectHighlightItem(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let color = ObsidianMarkdownEngine.HighlightColor(rawValue: raw) else { return }
        actions.onApplyHighlight(color)
    }
    @objc private func selectCalloutItem(_ sender: NSMenuItem) {
        guard let type = sender.representedObject as? String else { return }
        actions.onInsertCallout(type)
    }
    @objc private func selectSnippetItem(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let snippet = ObsidianMarkdownEngine.BlockSnippet(rawValue: raw) else { return }
        actions.onInsertSnippet(snippet)
    }
    @objc private func selectWikilinkItem() { actions.onInsertWikilink() }
    @objc private func selectTimestampItem() { actions.onInsertTimestamp() }
    @objc private func selectModeItem(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = EditingToolbarMode(rawValue: raw) else { return }
        actions.onChangeToolbarMode(mode)
    }
    @objc private func selectToolbarSettingsItem() {
        actions.onOpenToolbarSettings?()
    }

    // MARK: - Appearance

    private func updateSurfaceAppearance() {
        layer?.backgroundColor = toolbarResolvedCGColor(MainWindowTheme.bgDrawer, for: self)
        layer?.borderColor = toolbarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSurfaceAppearance()
        for button in allButtons {
            button.refreshAppearance()
        }
    }
}

// MARK: - Shared Menu Builders

private enum ToolbarMenus {
    static func headingMenu(activeLevel: Int, target: AnyObject?, action: Selector) -> NSMenu {
        let menu = NSMenu()
        let bodyItem = NSMenuItem(title: "Paragraph", action: action, keyEquivalent: "")
        bodyItem.target = target
        bodyItem.tag = 0
        bodyItem.state = (activeLevel == 0) ? .on : .off
        menu.addItem(bodyItem)
        menu.addItem(.separator())
        for level in 1...6 {
            let item = NSMenuItem(title: "Heading \(level)   \(String(repeating: "#", count: level))", action: action, keyEquivalent: "")
            item.target = target
            item.tag = level
            item.state = (activeLevel == level) ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    static func highlightMenu(activeColor: ObsidianMarkdownEngine.HighlightColor?, target: AnyObject?, action: Selector) -> NSMenu {
        let menu = NSMenu()
        for color in ObsidianMarkdownEngine.HighlightColor.allCases {
            let item = NSMenuItem(title: ToolbarHighlightSwatches.displayName(for: color), action: action, keyEquivalent: "")
            item.target = target
            item.representedObject = color.rawValue
            item.image = ToolbarHighlightSwatches.swatchImage(color: ToolbarHighlightSwatches.color(for: color))
            item.state = (activeColor == color) ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    static func calloutMenu(activeType: String?, target: AnyObject?, action: Selector) -> NSMenu {
        let menu = NSMenu()
        for style in ObsidianCalloutStyle.allCanonicalTypes {
            let item = NSMenuItem(title: style.defaultTitle, action: action, keyEquivalent: "")
            item.target = target
            item.representedObject = style.canonicalType
            if let img = NSImage(systemSymbolName: style.sfSymbolName, accessibilityDescription: style.defaultTitle)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)) {
                item.image = img
            }
            if let activeType, ObsidianCalloutStyle.style(for: activeType).canonicalType == style.canonicalType {
                item.state = .on
            }
            menu.addItem(item)
        }
        return menu
    }

    static func insertMenu(target: AnyObject?, snippetAction: Selector, wikilinkAction: Selector, timestampAction: Selector) -> NSMenu {
        let menu = NSMenu()
        let snippets: [(String, String, ObsidianMarkdownEngine.BlockSnippet)] = [
            ("Code Block", "chevron.left.forwardslash.chevron.right", .code),
            ("Math Block", "function", .math),
            ("Pipe Table", "tablecells", .table),
            ("Horizontal Rule", "minus", .hr),
            ("Comment", "text.bubble", .comment),
            ("Footnote", "number", .footnote),
        ]
        for (title, symbol, snippet) in snippets {
            let item = NSMenuItem(title: title, action: snippetAction, keyEquivalent: "")
            item.target = target
            item.representedObject = snippet.rawValue
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let wiki = NSMenuItem(title: "Wikilink ([[)", action: wikilinkAction, keyEquivalent: "")
        wiki.target = target
        wiki.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: "Wikilink")
        menu.addItem(wiki)

        let ts = NSMenuItem(title: "Timestamp (⌘T)", action: timestampAction, keyEquivalent: "")
        ts.target = target
        ts.image = NSImage(systemSymbolName: "clock", accessibilityDescription: "Timestamp")
        menu.addItem(ts)
        return menu
    }
}

// MARK: - Non-Activating Floating Selection Toolbar (Following Mode)

private final class NonActivatingToolbarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 296, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .normal
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = true
        collectionBehavior = [.transient, .ignoresCycle]
    }
}

private final class FloatingToolbarCardView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColors() {
        layer?.backgroundColor = toolbarResolvedCGColor(MainWindowTheme.bgCanvas, for: self)
        layer?.borderColor = toolbarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

final class MarkdownFloatingSelectionToolbar {
    private let actions: MarkdownEditingToolbarActions
    private let panel = NonActivatingToolbarPanel()
    private let card = FloatingToolbarCardView()
    private let stack = NSStackView()
    private var currentState = ObsidianMarkdownEngine.ActiveFormatState()
    var defaultHighlightColor: ObsidianMarkdownEngine.HighlightColor = .defaultYellow

    private var boldButton: ToolbarIconButton!
    private var italicButton: ToolbarIconButton!
    private var strikeButton: ToolbarIconButton!
    private var codeButton: ToolbarIconButton!
    private var highlightButton: ToolbarIconButton!
    private var headingButton: ToolbarIconButton!
    private var linkButton: ToolbarIconButton!
    private var quoteButton: ToolbarIconButton!
    private var calloutButton: ToolbarIconButton!
    private var allButtons: [ToolbarIconButton] = []

    var isVisible: Bool { panel.isVisible }
    var panelWindowLevel: NSWindow.Level { panel.level }
    var attachedParentWindow: NSWindow? { panel.parent }

    init(actions: MarkdownEditingToolbarActions) {
        self.actions = actions
        setup()
    }

    private func setup() {
        card.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 5, left: 6, bottom: 5, right: 6)
        stack.translatesAutoresizingMaskIntoConstraints = false

        boldButton = makeBtn(title: "B", font: .systemFont(ofSize: 12, weight: .bold), tip: "Bold (⌘B)", action: #selector(handleBold))
        italicButton = makeBtn(title: "I", font: NSFontManager.shared.convert(.systemFont(ofSize: 12, weight: .medium), toHaveTrait: .italicFontMask), tip: "Italic (⌘I)", action: #selector(handleItalic))
        strikeButton = makeBtn(title: "S", font: .systemFont(ofSize: 11.5, weight: .medium), strikethrough: true, tip: "Strikethrough (⌘⇧X)", action: #selector(handleStrike))
        codeButton = makeBtn(symbol: "chevron.left.forwardslash.chevron.right", tip: "Inline Code (⌘E)", action: #selector(handleCode))
        highlightButton = makeBtn(symbol: "highlighter", tip: "Highlight (⌘⇧H)", width: 32, dropdown: true, action: #selector(handleHighlightMenu))
        highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: .defaultYellow)

        let divider = ToolbarDividerView()
        NSLayoutConstraint.activate([
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 16),
        ])

        headingButton = makeBtn(title: "H", font: .systemFont(ofSize: 11.5, weight: .bold), tip: "Headings", width: 30, dropdown: true, action: #selector(handleHeadingMenu))
        linkButton = makeBtn(symbol: "link", tip: "Insert Link (⌘K)", action: #selector(handleLink))
        quoteButton = makeBtn(symbol: "text.quote", tip: "Blockquote", action: #selector(handleQuote))
        calloutButton = makeBtn(symbol: "info.circle", tip: "Insert Callout", width: 30, dropdown: true, action: #selector(handleCalloutMenu))

        for view in [boldButton!, italicButton!, strikeButton!, codeButton!, highlightButton!, divider, headingButton!, linkButton!, quoteButton!, calloutButton!] as [NSView] {
            stack.addArrangedSubview(view)
        }

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])
        panel.contentView = card
    }

    private func makeBtn(
        symbol: String? = nil,
        title: String? = nil,
        font: NSFont? = nil,
        strikethrough: Bool = false,
        tip: String,
        width: CGFloat = 25,
        dropdown: Bool = false,
        action: Selector
    ) -> ToolbarIconButton {
        let btn = ToolbarIconButton(
            symbolName: symbol,
            titleText: title,
            titleFont: font,
            strikethrough: strikethrough,
            toolTip: tip,
            width: width,
            dropdown: dropdown,
            target: self,
            action: action
        )
        allButtons.append(btn)
        return btn
    }

    func show(
        above screenRect: NSRect,
        state: ObsidianMarkdownEngine.ActiveFormatState,
        appearance: NSAppearance? = nil,
        parentWindow: NSWindow? = nil
    ) {
        currentState = state
        boldButton.isActiveFormat = state.isBold
        italicButton.isActiveFormat = state.isItalic
        strikeButton.isActiveFormat = state.isStrikethrough
        codeButton.isActiveFormat = state.isInlineCode
        highlightButton.isActiveFormat = state.isHighlight
        if let color = state.highlightColor {
            highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: color)
        } else {
            highlightButton.highlightUnderlineColor = ToolbarHighlightSwatches.color(for: defaultHighlightColor)
        }
        headingButton.setHeadingBadge(level: state.headingLevel)
        quoteButton.isActiveFormat = state.isBlockquote
        calloutButton.isActiveFormat = (state.calloutType != nil)

        if let appearance {
            panel.appearance = appearance
        }

        card.layoutSubtreeIfNeeded()
        let size = card.fittingSize
        let visibleFrame = (NSScreen.screens.first { $0.frame.intersects(screenRect) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var originX = screenRect.midX - size.width / 2
        originX = max(visibleFrame.minX + 8, min(originX, visibleFrame.maxX - size.width - 8))

        var originY = screenRect.maxY + 8
        if originY + size.height > visibleFrame.maxY - 8 {
            originY = max(visibleFrame.minY + 8, screenRect.minY - size.height - 8)
        }

        panel.setFrame(NSRect(x: originX, y: originY, width: size.width, height: size.height), display: true)
        if let parentWindow {
            panel.level = parentWindow.level
            if panel.parent !== parentWindow {
                panel.parent?.removeChildWindow(panel)
                parentWindow.addChildWindow(panel, ordered: .above)
            } else if !panel.isVisible {
                panel.order(.above, relativeTo: parentWindow.windowNumber)
            }
        } else {
            panel.level = .normal
            panel.orderFront(nil)
        }
    }

    func dismiss() {
        if let parent = panel.parent {
            parent.removeChildWindow(panel)
        }
        if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    @objc private func handleBold() { actions.onToggleBold() }
    @objc private func handleItalic() { actions.onToggleItalic() }
    @objc private func handleStrike() { actions.onToggleStrikethrough() }
    @objc private func handleCode() { actions.onToggleInlineCode() }
    @objc private func handleLink() { actions.onInsertLink() }
    @objc private func handleQuote() { actions.onToggleBlockquote() }

    @objc private func handleHighlightMenu() {
        let menu = ToolbarMenus.highlightMenu(activeColor: currentState.highlightColor, target: self, action: #selector(selectHighlight(_:)))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: highlightButton.bounds.height + 3), in: highlightButton)
    }

    @objc private func handleHeadingMenu() {
        let menu = ToolbarMenus.headingMenu(activeLevel: currentState.headingLevel, target: self, action: #selector(selectHeading(_:)))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: headingButton.bounds.height + 3), in: headingButton)
    }

    @objc private func handleCalloutMenu() {
        let menu = ToolbarMenus.calloutMenu(activeType: currentState.calloutType, target: self, action: #selector(selectCallout(_:)))
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: calloutButton.bounds.height + 3), in: calloutButton)
    }

    @objc private func selectHighlight(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let color = ObsidianMarkdownEngine.HighlightColor(rawValue: raw) else { return }
        actions.onApplyHighlight(color)
    }

    @objc private func selectHeading(_ sender: NSMenuItem) { actions.onSetHeading(sender.tag) }

    @objc private func selectCallout(_ sender: NSMenuItem) {
        guard let type = sender.representedObject as? String else { return }
        actions.onInsertCallout(type)
    }
}
