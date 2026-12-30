import AppKit
import Foundation

// MARK: - Obsidian Callout Style

struct ObsidianCalloutStyle: Equatable {
    let canonicalType: String
    let defaultTitle: String
    let sfSymbolName: String
    let accentColor: NSColor
    let backgroundColor: NSColor

    static let note = ObsidianCalloutStyle(
        canonicalType: "note",
        defaultTitle: "Note",
        sfSymbolName: "pencil",
        accentColor: MainWindowTheme.color(0x086DDD, 0x4DA3FF, name: "Callout.note.accent"),
        backgroundColor: MainWindowTheme.color(0x086DDD, 0x4DA3FF, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.note.bg")
    )

    static let abstract = ObsidianCalloutStyle(
        canonicalType: "abstract",
        defaultTitle: "Abstract",
        sfSymbolName: "doc.text",
        accentColor: MainWindowTheme.color(0x00A8B5, 0x3FD2DE, name: "Callout.abstract.accent"),
        backgroundColor: MainWindowTheme.color(0x00A8B5, 0x3FD2DE, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.abstract.bg")
    )

    static let info = ObsidianCalloutStyle(
        canonicalType: "info",
        defaultTitle: "Info",
        sfSymbolName: "info.circle",
        accentColor: MainWindowTheme.color(0x007AFF, 0x5AC8FA, name: "Callout.info.accent"),
        backgroundColor: MainWindowTheme.color(0x007AFF, 0x5AC8FA, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.info.bg")
    )

    static let todo = ObsidianCalloutStyle(
        canonicalType: "todo",
        defaultTitle: "Todo",
        sfSymbolName: "checkmark.circle",
        accentColor: MainWindowTheme.color(0x2F80ED, 0x5EA1FF, name: "Callout.todo.accent"),
        backgroundColor: MainWindowTheme.color(0x2F80ED, 0x5EA1FF, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.todo.bg")
    )

    static let tip = ObsidianCalloutStyle(
        canonicalType: "tip",
        defaultTitle: "Tip",
        sfSymbolName: "flame",
        accentColor: MainWindowTheme.color(0x00A693, 0x2DD4BF, name: "Callout.tip.accent"),
        backgroundColor: MainWindowTheme.color(0x00A693, 0x2DD4BF, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.tip.bg")
    )

    static let success = ObsidianCalloutStyle(
        canonicalType: "success",
        defaultTitle: "Success",
        sfSymbolName: "checkmark",
        accentColor: MainWindowTheme.color(0x16A34A, 0x34D399, name: "Callout.success.accent"),
        backgroundColor: MainWindowTheme.color(0x16A34A, 0x34D399, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.success.bg")
    )

    static let question = ObsidianCalloutStyle(
        canonicalType: "question",
        defaultTitle: "Question",
        sfSymbolName: "questionmark.circle",
        accentColor: MainWindowTheme.color(0xD97706, 0xFBBF24, name: "Callout.question.accent"),
        backgroundColor: MainWindowTheme.color(0xD97706, 0xFBBF24, lightAlpha: 0.09, darkAlpha: 0.16, name: "Callout.question.bg")
    )

    static let warning = ObsidianCalloutStyle(
        canonicalType: "warning",
        defaultTitle: "Warning",
        sfSymbolName: "exclamationmark.triangle",
        accentColor: MainWindowTheme.color(0xEA580C, 0xFB923C, name: "Callout.warning.accent"),
        backgroundColor: MainWindowTheme.color(0xEA580C, 0xFB923C, lightAlpha: 0.09, darkAlpha: 0.16, name: "Callout.warning.bg")
    )

    static let failure = ObsidianCalloutStyle(
        canonicalType: "failure",
        defaultTitle: "Failure",
        sfSymbolName: "xmark.circle",
        accentColor: MainWindowTheme.color(0xDC2626, 0xF87171, name: "Callout.failure.accent"),
        backgroundColor: MainWindowTheme.color(0xDC2626, 0xF87171, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.failure.bg")
    )

    static let danger = ObsidianCalloutStyle(
        canonicalType: "danger",
        defaultTitle: "Danger",
        sfSymbolName: "bolt.fill",
        accentColor: MainWindowTheme.color(0xE11D48, 0xFB7185, name: "Callout.danger.accent"),
        backgroundColor: MainWindowTheme.color(0xE11D48, 0xFB7185, lightAlpha: 0.09, darkAlpha: 0.16, name: "Callout.danger.bg")
    )

    static let bug = ObsidianCalloutStyle(
        canonicalType: "bug",
        defaultTitle: "Bug",
        sfSymbolName: "ladybug",
        accentColor: MainWindowTheme.color(0xDB2777, 0xF472B6, name: "Callout.bug.accent"),
        backgroundColor: MainWindowTheme.color(0xDB2777, 0xF472B6, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.bug.bg")
    )

    static let example = ObsidianCalloutStyle(
        canonicalType: "example",
        defaultTitle: "Example",
        sfSymbolName: "list.bullet.rectangle",
        accentColor: MainWindowTheme.color(0x7C3AED, 0xA78BFA, name: "Callout.example.accent"),
        backgroundColor: MainWindowTheme.color(0x7C3AED, 0xA78BFA, lightAlpha: 0.08, darkAlpha: 0.15, name: "Callout.example.bg")
    )

    static let quote = ObsidianCalloutStyle(
        canonicalType: "quote",
        defaultTitle: "Quote",
        sfSymbolName: "quote.opening",
        accentColor: MainWindowTheme.color(0x6B7280, 0x9CA3AF, name: "Callout.quote.accent"),
        backgroundColor: MainWindowTheme.color(0x6B7280, 0x9CA3AF, lightAlpha: 0.09, darkAlpha: 0.14, name: "Callout.quote.bg")
    )

    static let allCanonicalTypes: [ObsidianCalloutStyle] = [
        .note,
        .abstract,
        .info,
        .todo,
        .tip,
        .success,
        .question,
        .warning,
        .failure,
        .danger,
        .bug,
        .example,
        .quote,
    ]

    private static let lookupTable: [String: ObsidianCalloutStyle] = [
        "note": .note,
        "abstract": .abstract,
        "summary": .abstract,
        "tldr": .abstract,
        "info": .info,
        "todo": .todo,
        "tip": .tip,
        "hint": .tip,
        "important": .tip,
        "success": .success,
        "check": .success,
        "done": .success,
        "question": .question,
        "help": .question,
        "faq": .question,
        "warning": .warning,
        "caution": .warning,
        "attention": .warning,
        "failure": .failure,
        "fail": .failure,
        "missing": .failure,
        "danger": .danger,
        "error": .danger,
        "bug": .bug,
        "example": .example,
        "quote": .quote,
        "cite": .quote,
    ]

    static func style(for rawType: String) -> ObsidianCalloutStyle {
        let normalized = rawType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lookupTable[normalized] ?? .note
    }
}

// MARK: - Slash Command Item

struct MarkdownSlashCommandItem: Equatable {
    let id: String
    let title: String
    let subtitle: String
    let sfSymbolName: String
    let keywords: [String]

    static let catalog: [MarkdownSlashCommandItem] = [
        MarkdownSlashCommandItem(
            id: "h1",
            title: "Heading 1",
            subtitle: "Large section heading",
            sfSymbolName: "textformat.size.larger",
            keywords: ["title", "header", "heading", "#"]
        ),
        MarkdownSlashCommandItem(
            id: "h2",
            title: "Heading 2",
            subtitle: "Medium section heading",
            sfSymbolName: "textformat.size",
            keywords: ["subtitle", "header", "heading", "##"]
        ),
        MarkdownSlashCommandItem(
            id: "h3",
            title: "Heading 3",
            subtitle: "Small section heading",
            sfSymbolName: "textformat.size.smaller",
            keywords: ["subhead", "header", "heading", "###"]
        ),
        MarkdownSlashCommandItem(
            id: "todo",
            title: "To-do list",
            subtitle: "Track tasks with a checkbox",
            sfSymbolName: "checkmark.square",
            keywords: ["task", "checkbox", "check", "checklist"]
        ),
        MarkdownSlashCommandItem(
            id: "bullet",
            title: "Bullet list",
            subtitle: "Create a simple bulleted list",
            sfSymbolName: "list.bullet",
            keywords: ["unordered", "list", "dots", "ul"]
        ),
        MarkdownSlashCommandItem(
            id: "number",
            title: "Numbered list",
            subtitle: "Create a numbered list",
            sfSymbolName: "list.number",
            keywords: ["ordered", "list", "ol", "1."]
        ),
        MarkdownSlashCommandItem(
            id: "callout",
            title: "Callout",
            subtitle: "Insert a note callout block",
            sfSymbolName: "pencil",
            keywords: ["note", "admonition", "box", "alert"]
        ),
        MarkdownSlashCommandItem(
            id: "tip",
            title: "Tip callout",
            subtitle: "Highlight a helpful tip",
            sfSymbolName: "flame",
            keywords: ["hint", "important", "callout", "admonition"]
        ),
        MarkdownSlashCommandItem(
            id: "warning",
            title: "Warning callout",
            subtitle: "Flag a caution or warning",
            sfSymbolName: "exclamationmark.triangle",
            keywords: ["caution", "attention", "alert", "callout"]
        ),
        MarkdownSlashCommandItem(
            id: "code",
            title: "Code block",
            subtitle: "Insert a fenced code snippet",
            sfSymbolName: "chevron.left.forwardslash.chevron.right",
            keywords: ["snippet", "fence", "pre", "programming"]
        ),
        MarkdownSlashCommandItem(
            id: "math",
            title: "Math block",
            subtitle: "Insert a LaTeX equation block",
            sfSymbolName: "function",
            keywords: ["latex", "equation", "formula", "$$"]
        ),
        MarkdownSlashCommandItem(
            id: "table",
            title: "Table",
            subtitle: "Insert a Markdown pipe table",
            sfSymbolName: "tablecells",
            keywords: ["grid", "rows", "columns", "markdown"]
        ),
        MarkdownSlashCommandItem(
            id: "quote",
            title: "Blockquote",
            subtitle: "Capture a quoted passage",
            sfSymbolName: "quote.opening",
            keywords: ["cite", "citation", "excerpt", ">"]
        ),
        MarkdownSlashCommandItem(
            id: "hr",
            title: "Divider",
            subtitle: "Insert a horizontal rule",
            sfSymbolName: "minus",
            keywords: ["rule", "line", "separator", "---"]
        ),
        MarkdownSlashCommandItem(
            id: "timestamp",
            title: "Timestamp",
            subtitle: "Insert current lecture time",
            sfSymbolName: "clock",
            keywords: ["time", "audio", "playback", "marker"]
        ),
        MarkdownSlashCommandItem(
            id: "comment",
            title: "Comment",
            subtitle: "Insert a hidden %% comment",
            sfSymbolName: "eye.slash",
            keywords: ["hidden", "obsidian", "%%", "note"]
        ),
        MarkdownSlashCommandItem(
            id: "footnote",
            title: "Footnote",
            subtitle: "Insert a footnote reference",
            sfSymbolName: "text.append",
            keywords: ["reference", "citation", "note", "[^"]
        ),
    ]

    static func filtered(query: String) -> [MarkdownSlashCommandItem] {
        var normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.hasPrefix("/") {
            normalized.removeFirst()
        }
        guard !normalized.isEmpty else { return catalog }

        var ranked: [(rank: Int, index: Int, item: MarkdownSlashCommandItem)] = []
        ranked.reserveCapacity(catalog.count)

        for (index, item) in catalog.enumerated() {
            let idLower = item.id.lowercased()
            let titleLower = item.title.lowercased()
            let keywordsLower = item.keywords.map { $0.lowercased() }

            let rank: Int?
            if idLower == normalized {
                rank = 0
            } else if idLower.hasPrefix(normalized) {
                rank = 1
            } else if titleLower.hasPrefix(normalized) {
                rank = 2
            } else if keywordsLower.contains(where: { $0.hasPrefix(normalized) }) {
                rank = 3
            } else if idLower.contains(normalized) {
                rank = 4
            } else if titleLower.contains(normalized) {
                rank = 5
            } else if keywordsLower.contains(where: { $0.contains(normalized) }) {
                rank = 6
            } else {
                rank = nil
            }

            if let rank {
                ranked.append((rank: rank, index: index, item: item))
            }
        }

        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.index < rhs.index
        }
        return ranked.map(\.item)
    }
}

// MARK: - Shared Floating Popover Infrastructure

private final class NonActivatingPopoverPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = true
        isMovable = false
        isReleasedWhenClosed = false
        collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct PopoverRowModel {
    let iconName: String
    let title: String
    let subtitle: String?
    let trailingHint: String?
    let isPlaceholder: Bool
}

private final class PopoverCardView: NSView {
    static let cornerRadius: CGFloat = 10
    static let verticalPadding: CGFloat = 4

    let scrollView = NSScrollView()
    let listView: PopoverListView

    init(rowHeight: CGFloat, iconSize: CGFloat, showsSubtitles: Bool) {
        self.listView = PopoverListView(
            rowHeight: rowHeight,
            iconSize: iconSize,
            showsSubtitles: showsSubtitles
        )
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.masksToBounds = true

        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = .init(top: 0, left: 0, bottom: 0, right: 0)
        scrollView.documentView = listView

        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override func layout() {
        super.layout()
        let inset = Self.verticalPadding
        scrollView.frame = NSRect(
            x: 0,
            y: inset,
            width: bounds.width,
            height: max(0, bounds.height - inset * 2)
        )
        listView.frame.size.width = scrollView.contentView.bounds.width
        listView.updateContentSize()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        listView.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        // Draw card fill and hairline border inside the rounded path so the panel shadow matches the card contour.
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: Self.cornerRadius,
            yRadius: Self.cornerRadius
        )
        MainWindowTheme.bgCanvas.setFill()
        path.fill()

        MainWindowTheme.borderSubtle.setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

private final class PopoverListView: NSView {
    let rowHeight: CGFloat
    let iconSize: CGFloat
    let showsSubtitles: Bool

    var rows: [PopoverRowModel] = [] {
        didSet {
            updateContentSize()
            needsDisplay = true
        }
    }

    var selectedIndex: Int = 0 {
        didSet {
            needsDisplay = true
        }
    }

    var onSelectRow: ((Int) -> Void)?
    private var trackingArea: NSTrackingArea?

    init(rowHeight: CGFloat, iconSize: CGFloat, showsSubtitles: Bool) {
        self.rowHeight = rowHeight
        self.iconSize = iconSize
        self.showsSubtitles = showsSubtitles
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    func updateContentSize() {
        let width = max(frame.width, enclosingScrollView?.contentView.bounds.width ?? 0)
        let height = CGFloat(rows.count) * rowHeight
        if abs(frame.width - width) > 0.5 || abs(frame.height - height) > 0.5 {
            setFrameSize(NSSize(width: width, height: height))
        }
    }

    func scrollRowToVisible(_ index: Int) {
        guard index >= 0, index < rows.count else { return }
        let rowRect = NSRect(
            x: 0,
            y: CGFloat(index) * rowHeight,
            width: bounds.width,
            height: rowHeight
        )
        scrollToVisible(rowRect)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = rowIndex(at: point), !rows[index].isPlaceholder else { return }
        if selectedIndex != index {
            selectedIndex = index
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = rowIndex(at: point), !rows[index].isPlaceholder else { return }
        selectedIndex = index
        onSelectRow?(index)
    }

    private func rowIndex(at point: NSPoint) -> Int? {
        guard !rows.isEmpty, point.y >= 0 else { return nil }
        let index = Int(point.y / rowHeight)
        guard index >= 0, index < rows.count else { return nil }
        return index
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !rows.isEmpty else { return }

        let selectedIconConfig = NSImage.SymbolConfiguration(pointSize: iconSize, weight: .medium)
            .applying(.init(paletteColors: [.labelColor]))
        let normalIconConfig = NSImage.SymbolConfiguration(pointSize: iconSize, weight: .medium)
            .applying(.init(paletteColors: [.secondaryLabelColor]))
        let truncationStyle = NSMutableParagraphStyle()
        truncationStyle.lineBreakMode = .byTruncatingTail

        let titleFont = NSFont.systemFont(ofSize: 13, weight: showsSubtitles ? .medium : .regular)
        let subtitleFont = NSFont.systemFont(ofSize: 11, weight: .regular)
        let hintFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

        for (index, row) in rows.enumerated() {
            let rowRect = NSRect(
                x: 0,
                y: CGFloat(index) * rowHeight,
                width: bounds.width,
                height: rowHeight
            )
            guard rowRect.intersects(dirtyRect) else { continue }

            if row.isPlaceholder {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: truncationStyle,
                ]
                let text = row.title as NSString
                let size = text.size(withAttributes: attrs)
                let drawRect = NSRect(
                    x: 14,
                    y: rowRect.midY - size.height / 2,
                    width: max(0, rowRect.width - 28),
                    height: size.height
                )
                text.draw(in: drawRect, withAttributes: attrs)
                continue
            }

            let isSelected = (index == selectedIndex)
            if isSelected {
                let pillRect = rowRect.insetBy(dx: 5, dy: 2)
                let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6)
                MainWindowTheme.bgChipActive.setFill()
                pillPath.fill()
            }

            // Icon
            let leadingX: CGFloat = 12
            let iconBoxWidth: CGFloat = iconSize + 6
            let textLeadingX = leadingX + iconBoxWidth + 6
            if let baseImage = NSImage(systemSymbolName: row.iconName, accessibilityDescription: nil),
               let configured = baseImage.withSymbolConfiguration(isSelected ? selectedIconConfig : normalIconConfig) {
                let imgSize = configured.size
                let imgRect = NSRect(
                    x: leadingX + (iconBoxWidth - imgSize.width) / 2,
                    y: rowRect.midY - imgSize.height / 2,
                    width: imgSize.width,
                    height: imgSize.height
                )
                configured.draw(
                    in: imgRect,
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0,
                    respectFlipped: true,
                    hints: nil
                )
            }

            // Trailing hint (e.g. /h1)
            var trailingReserved: CGFloat = 12
            if let hint = row.trailingHint, !hint.isEmpty {
                let hintAttrs: [NSAttributedString.Key: Any] = [
                    .font: hintFont,
                    .foregroundColor: NSColor.tertiaryLabelColor,
                ]
                let hintString = hint as NSString
                let hintSize = hintString.size(withAttributes: hintAttrs)
                let hintRect = NSRect(
                    x: rowRect.maxX - 12 - hintSize.width,
                    y: rowRect.midY - hintSize.height / 2,
                    width: hintSize.width,
                    height: hintSize.height
                )
                hintString.draw(in: hintRect, withAttributes: hintAttrs)
                trailingReserved = hintSize.width + 20
            }

            let availableTextWidth = max(0, rowRect.width - textLeadingX - trailingReserved)

            // Title (+ optional subtitle)
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: titleFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: truncationStyle,
            ]
            let titleString = row.title as NSString
            let titleSize = titleString.size(withAttributes: titleAttrs)

            if showsSubtitles, let subtitle = row.subtitle, !subtitle.isEmpty {
                let subtitleAttrs: [NSAttributedString.Key: Any] = [
                    .font: subtitleFont,
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .paragraphStyle: truncationStyle,
                ]
                let subtitleString = subtitle as NSString
                let subtitleSize = subtitleString.size(withAttributes: subtitleAttrs)
                let combinedHeight = titleSize.height + 1 + subtitleSize.height
                let topY = rowRect.midY - combinedHeight / 2

                titleString.draw(
                    in: NSRect(x: textLeadingX, y: topY, width: availableTextWidth, height: titleSize.height),
                    withAttributes: titleAttrs
                )
                subtitleString.draw(
                    in: NSRect(
                        x: textLeadingX,
                        y: topY + titleSize.height + 1,
                        width: availableTextWidth,
                        height: subtitleSize.height
                    ),
                    withAttributes: subtitleAttrs
                )
            } else {
                titleString.draw(
                    in: NSRect(
                        x: textLeadingX,
                        y: rowRect.midY - titleSize.height / 2,
                        width: availableTextWidth,
                        height: titleSize.height
                    ),
                    withAttributes: titleAttrs
                )
            }
        }
    }
}

private enum PopoverPlacementHelper {
    static func attach(
        panel: NSPanel,
        to hostWindow: NSWindow?,
        previousParent: inout NSWindow?,
        appearance: NSAppearance?
    ) {
        detach(panel: panel, previousParent: &previousParent)
        panel.appearance = appearance

        if let hostWindow {
            let isFloatingOrNonActivating = hostWindow.level.rawValue >= NSWindow.Level.floating.rawValue
                || hostWindow.styleMask.contains(.nonactivatingPanel)
            if isFloatingOrNonActivating {
                panel.hidesOnDeactivate = false
                panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace, .fullScreenAuxiliary]
                panel.level = NSWindow.Level(rawValue: hostWindow.level.rawValue + 1)
                panel.orderFrontRegardless()
            } else {
                panel.hidesOnDeactivate = true
                panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
                panel.level = hostWindow.level
                hostWindow.addChildWindow(panel, ordered: .above)
                previousParent = hostWindow
                panel.orderFront(nil)
            }
        } else {
            panel.hidesOnDeactivate = true
            panel.collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]
            panel.level = .floating
            panel.orderFront(nil)
        }
    }

    static func detach(panel: NSPanel, previousParent: inout NSWindow?) {
        if let parent = previousParent {
            parent.removeChildWindow(panel)
            previousParent = nil
        }
    }

    static func frame(for size: NSSize, relativeTo screenRect: NSRect) -> NSRect {
        let gap: CGFloat = 4
        let edgeMargin: CGFloat = 8
        let anchorCenter = NSPoint(x: screenRect.midX, y: screenRect.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorCenter) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var originX = screenRect.minX
        let maxX = visibleFrame.maxX - edgeMargin - size.width
        let minX = visibleFrame.minX + edgeMargin
        if maxX >= minX {
            originX = min(max(originX, minX), maxX)
        } else {
            originX = visibleFrame.minX
        }

        // Prefer placing below the caret; flip above when insufficient room remains below.
        var originY = screenRect.minY - gap - size.height
        if originY < visibleFrame.minY + edgeMargin {
            let aboveY = screenRect.maxY + gap
            if aboveY + size.height <= visibleFrame.maxY - edgeMargin {
                originY = aboveY
            } else {
                let maxY = visibleFrame.maxY - edgeMargin - size.height
                let minY = visibleFrame.minY + edgeMargin
                originY = maxY >= minY ? min(max(originY, minY), maxY) : visibleFrame.minY
            }
        }

        return NSRect(x: round(originX), y: round(originY), width: size.width, height: size.height)
    }
}

// MARK: - Slash Command Popover

final class MarkdownSlashCommandPopover {
    private static let panelWidth: CGFloat = 300
    private static let rowHeight: CGFloat = 40
    private static let maxVisibleRows = 8

    private let panel = NonActivatingPopoverPanel()
    private let cardView = PopoverCardView(rowHeight: rowHeight, iconSize: 14, showsSubtitles: true)

    private var anchorRect: NSRect = .zero
    private var onSelect: ((MarkdownSlashCommandItem) -> Void)?
    private weak var attachedParentWindow: NSWindow?

    private(set) var currentItems: [MarkdownSlashCommandItem] = []
    var selectedIndex: Int {
        get { cardView.listView.selectedIndex }
        set {
            let clamped = currentItems.isEmpty ? 0 : min(max(newValue, 0), currentItems.count - 1)
            cardView.listView.selectedIndex = clamped
        }
    }

    var isVisible: Bool { panel.isVisible }

    init() {
        panel.contentView = cardView
        cardView.listView.onSelectRow = { [weak self] _ in
            _ = self?.confirmSelection()
        }
    }

    deinit {
        PopoverPlacementHelper.detach(panel: panel, previousParent: &attachedParentWindow)
        panel.orderOut(nil)
    }

    func show(
        relativeTo screenRect: NSRect,
        query: String,
        hostWindow: NSWindow? = nil,
        appearance: NSAppearance? = nil,
        onSelect: @escaping (MarkdownSlashCommandItem) -> Void
    ) {
        self.anchorRect = screenRect
        self.onSelect = onSelect
        applyQuery(query)
        repositionPanel()
        PopoverPlacementHelper.attach(
            panel: panel,
            to: hostWindow,
            previousParent: &attachedParentWindow,
            appearance: appearance
        )
        panel.invalidateShadow()
    }

    func updateQuery(_ query: String, anchorRect: NSRect? = nil) {
        if let anchorRect {
            self.anchorRect = anchorRect
        }
        applyQuery(query)
        guard isVisible else { return }
        repositionPanel()
        panel.invalidateShadow()
    }

    func moveSelection(delta: Int) {
        let count = currentItems.count
        guard count > 0 else { return }
        let next = ((selectedIndex + delta) % count + count) % count
        cardView.listView.selectedIndex = next
        cardView.listView.scrollRowToVisible(next)
    }

    @discardableResult
    func confirmSelection() -> Bool {
        guard isVisible, !currentItems.isEmpty else { return false }
        let index = min(max(selectedIndex, 0), currentItems.count - 1)
        let item = currentItems[index]
        let callback = onSelect
        dismiss()
        callback?(item)
        return true
    }

    func dismiss() {
        PopoverPlacementHelper.detach(panel: panel, previousParent: &attachedParentWindow)
        panel.orderOut(nil)
        onSelect = nil
    }

    private func applyQuery(_ query: String) {
        currentItems = MarkdownSlashCommandItem.filtered(query: query)
        if currentItems.isEmpty {
            cardView.listView.rows = [
                PopoverRowModel(
                    iconName: "magnifyingglass",
                    title: "No matching commands",
                    subtitle: nil,
                    trailingHint: nil,
                    isPlaceholder: true
                )
            ]
            cardView.listView.selectedIndex = 0
        } else {
            cardView.listView.rows = currentItems.map { item in
                PopoverRowModel(
                    iconName: item.sfSymbolName,
                    title: item.title,
                    subtitle: item.subtitle,
                    trailingHint: "/\(item.id)",
                    isPlaceholder: false
                )
            }
            cardView.listView.selectedIndex = 0
            cardView.listView.scrollRowToVisible(0)
        }
    }

    private func repositionPanel() {
        let visibleRowCount = min(max(cardView.listView.rows.count, 1), Self.maxVisibleRows)
        let height = CGFloat(visibleRowCount) * Self.rowHeight + PopoverCardView.verticalPadding * 2
        let frame = PopoverPlacementHelper.frame(
            for: NSSize(width: Self.panelWidth, height: height),
            relativeTo: anchorRect
        )
        panel.setFrame(frame, display: true)
        cardView.needsLayout = true
        cardView.layoutSubtreeIfNeeded()
        cardView.needsDisplay = true
        cardView.listView.needsDisplay = true
    }
}

// MARK: - Wikilink Autocomplete Popover

final class MarkdownWikilinkPopover {
    private static let panelWidth: CGFloat = 280
    private static let rowHeight: CGFloat = 30
    private static let maxVisibleRows = 8

    private let panel = NonActivatingPopoverPanel()
    private let cardView = PopoverCardView(rowHeight: rowHeight, iconSize: 13, showsSubtitles: false)

    private var anchorRect: NSRect = .zero
    private var allCandidates: [String] = []
    private var onSelect: ((String) -> Void)?
    private weak var attachedParentWindow: NSWindow?

    private(set) var currentSuggestions: [String] = []
    var selectedIndex: Int {
        get { cardView.listView.selectedIndex }
        set {
            let clamped = currentSuggestions.isEmpty ? 0 : min(max(newValue, 0), currentSuggestions.count - 1)
            cardView.listView.selectedIndex = clamped
        }
    }

    var isVisible: Bool { panel.isVisible }

    init() {
        panel.contentView = cardView
        cardView.listView.onSelectRow = { [weak self] _ in
            _ = self?.confirmSelection()
        }
    }

    deinit {
        PopoverPlacementHelper.detach(panel: panel, previousParent: &attachedParentWindow)
        panel.orderOut(nil)
    }

    func show(
        relativeTo screenRect: NSRect,
        candidates: [String],
        query: String,
        hostWindow: NSWindow? = nil,
        appearance: NSAppearance? = nil,
        onSelect: @escaping (String) -> Void
    ) {
        self.anchorRect = screenRect
        self.allCandidates = candidates
        self.onSelect = onSelect
        applyQuery(query)
        repositionPanel()
        PopoverPlacementHelper.attach(
            panel: panel,
            to: hostWindow,
            previousParent: &attachedParentWindow,
            appearance: appearance
        )
        panel.invalidateShadow()
    }

    func updateQuery(_ query: String, candidates: [String]? = nil, anchorRect: NSRect? = nil) {
        if let candidates {
            self.allCandidates = candidates
        }
        if let anchorRect {
            self.anchorRect = anchorRect
        }
        applyQuery(query)
        guard isVisible else { return }
        repositionPanel()
        panel.invalidateShadow()
    }

    func moveSelection(delta: Int) {
        let count = currentSuggestions.count
        guard count > 0 else { return }
        let next = ((selectedIndex + delta) % count + count) % count
        cardView.listView.selectedIndex = next
        cardView.listView.scrollRowToVisible(next)
    }

    @discardableResult
    func confirmSelection() -> Bool {
        guard isVisible, !currentSuggestions.isEmpty else { return false }
        let index = min(max(selectedIndex, 0), currentSuggestions.count - 1)
        let title = currentSuggestions[index]
        let callback = onSelect
        dismiss()
        callback?(title)
        return true
    }

    func dismiss() {
        PopoverPlacementHelper.detach(panel: panel, previousParent: &attachedParentWindow)
        panel.orderOut(nil)
        onSelect = nil
    }

    private func applyQuery(_ query: String) {
        currentSuggestions = Self.filteredCandidates(allCandidates, query: query)
        if currentSuggestions.isEmpty {
            cardView.listView.rows = [
                PopoverRowModel(
                    iconName: "doc.text",
                    title: "No matching notes",
                    subtitle: nil,
                    trailingHint: nil,
                    isPlaceholder: true
                )
            ]
            cardView.listView.selectedIndex = 0
        } else {
            cardView.listView.rows = currentSuggestions.map { title in
                PopoverRowModel(
                    iconName: "doc.text",
                    title: title,
                    subtitle: nil,
                    trailingHint: nil,
                    isPlaceholder: false
                )
            }
            cardView.listView.selectedIndex = 0
            cardView.listView.scrollRowToVisible(0)
        }
    }

    private func repositionPanel() {
        let visibleRowCount = min(max(cardView.listView.rows.count, 1), Self.maxVisibleRows)
        let height = CGFloat(visibleRowCount) * Self.rowHeight + PopoverCardView.verticalPadding * 2
        let frame = PopoverPlacementHelper.frame(
            for: NSSize(width: Self.panelWidth, height: height),
            relativeTo: anchorRect
        )
        panel.setFrame(frame, display: true)
        cardView.needsLayout = true
        cardView.layoutSubtreeIfNeeded()
        cardView.needsDisplay = true
        cardView.listView.needsDisplay = true
    }

    private static func filteredCandidates(_ candidates: [String], query: String) -> [String] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        var seen = Set<String>()
        var ranked: [(rank: Int, index: Int, title: String)] = []

        for (index, rawTitle) in candidates.enumerated() {
            let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }

            let lower = trimmed.lowercased()
            let rank: Int?
            if normalized.isEmpty {
                rank = 0
            } else if lower == normalized {
                rank = 0
            } else if lower.hasPrefix(normalized) {
                rank = 1
            } else if lower.contains(normalized) {
                rank = 2
            } else {
                rank = nil
            }

            if let rank {
                ranked.append((rank: rank, index: index, title: trimmed))
            }
        }

        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.index < rhs.index
        }

        return Array(ranked.prefix(maxVisibleRows).map(\.title))
    }
}
