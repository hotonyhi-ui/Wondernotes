import AppKit
import Foundation
import QuartzCore

// MARK: - Sidebar View State & Actions

struct LiveRecordingSidebarBanner: Equatable {
    let lectureID: String
    let title: String
    let elapsedText: String
    let isPaused: Bool
}

struct LectureSidebarSelection: Equatable {
    var primaryID: String?
    var selectedIDs: Set<String> = []
    var anchorID: String?

    mutating func click(_ id: String, modifiers: NSEvent.ModifierFlags, visibleIDs: [String]) {
        let flags = modifiers.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.shift) {
            let resolvedAnchor: String
            if let anchorID, visibleIDs.contains(anchorID) {
                resolvedAnchor = anchorID
            } else if let primaryID, visibleIDs.contains(primaryID) {
                resolvedAnchor = primaryID
            } else {
                resolvedAnchor = id
            }
            selectedIDs = Set(Self.rangeIDs(from: resolvedAnchor, to: id, visibleIDs: visibleIDs))
            if selectedIDs.isEmpty {
                selectedIDs = [id]
            }
            primaryID = id
            anchorID = resolvedAnchor
            return
        }

        if flags.contains(.command) {
            if selectedIDs.contains(id) {
                if selectedIDs.count == 1 {
                    return
                }
                selectedIDs.remove(id)
                if primaryID == id {
                    primaryID = visibleIDs.first(where: { selectedIDs.contains($0) }) ?? selectedIDs.first
                }
            } else {
                selectedIDs.insert(id)
                primaryID = id
            }
            anchorID = id
            return
        }

        selectedIDs = [id]
        primaryID = id
        anchorID = id
    }

    mutating func replace(primaryID: String?, selectedIDs: Set<String>, anchorID: String?) {
        self.primaryID = primaryID
        self.selectedIDs = selectedIDs
        self.anchorID = anchorID
    }

    mutating func prune(visibleIDs: [String]) {
        let visible = Set(visibleIDs)
        selectedIDs = selectedIDs.intersection(visible)
        if primaryID == nil || !selectedIDs.contains(primaryID!) {
            self.primaryID = visibleIDs.first(where: { selectedIDs.contains($0) })
        }
        if anchorID == nil || !visible.contains(anchorID!) {
            self.anchorID = primaryID
        }
        if selectedIDs.isEmpty {
            primaryID = nil
            anchorID = nil
        }
    }

    static func rangeIDs(from startID: String, to endID: String, visibleIDs: [String]) -> [String] {
        guard let start = visibleIDs.firstIndex(of: startID),
              let end = visibleIDs.firstIndex(of: endID) else {
            return [endID]
        }
        let bounds = start <= end ? start...end : end...start
        return Array(visibleIDs[bounds])
    }

    static func encodeDragIDs(_ ids: [String]) -> String {
        ids.joined(separator: "\n")
    }

    static func decodeDragIDs(_ raw: String) -> [String] {
        raw.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }
    }
}

struct SpacesSidebarViewState {
    let spaces: [SpaceRecord]
    let spaceCounts: [String: Int]
    let allLecturesCount: Int
    let activeFilter: SpaceFilter
    let searchQuery: String
    let groupedLectures: [(group: LectureDateGroup, lectures: [LectureRecord])]
    let selectedLectureID: String?
    let selectedLectureIDs: Set<String>
    let liveBanner: LiveRecordingSidebarBanner?
}

struct SpacesSidebarActions {
    var onSelectFilter: (SpaceFilter) -> Void
    var onSearchChanged: (String) -> Void
    var onNewLecture: () -> Void
    var onCreateSpace: () -> Void
    var onRenameSpace: (String) -> Void
    var onChangeSpaceColor: (String, SpaceColor) -> Void
    var onDeleteSpace: (String) -> Void
    var onSelectLecture: (String, NSEvent.ModifierFlags) -> Void
    var onSelectLiveLecture: () -> Void
    var onAssignLectureToSpace: (String, String?) -> Void
    var onAssignLecturesToSpace: (([String], String?) -> Void)? = nil
    var onRenameLecture: (String) -> Void
    var onRevealLectureAudio: (String) -> Void
    var onExportLecture: ((String) -> Void)? = nil
    var onTrashLecture: (String) -> Void
    var onTrashLectures: (([String]) -> Void)? = nil
    var onOpenSettings: () -> Void
}

// MARK: - Local Helpers

private func sidebarResolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
    var resolved = color.cgColor
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.cgColor
    }
    return resolved
}

private func sidebarSpaceDotImage(color: NSColor, diameter: CGFloat = 10) -> NSImage {
    let image = NSImage(size: NSSize(width: diameter, height: diameter))
    image.lockFocus()
    let rect = NSRect(x: 0.5, y: 0.5, width: diameter - 1, height: diameter - 1)
    let path = NSBezierPath(ovalIn: rect)
    color.setFill()
    path.fill()
    image.unlockFocus()
    return image
}

private func sidebarTrackedHeader(
    _ text: String,
    font: NSFont = .systemFont(ofSize: 10.5, weight: .bold),
    color: NSColor = .tertiaryLabelColor,
    kern: CGFloat = 0.6
) -> NSAttributedString {
    NSAttributedString(
        string: text,
        attributes: [
            .font: font,
            .foregroundColor: color,
            .kern: kern,
        ]
    )
}

private func sidebarFormatDuration(_ seconds: Double) -> String? {
    guard seconds.isFinite && seconds >= 1 else { return nil }
    let clamped = min(seconds.rounded(), Double(Int.max / 2))
    let total = Int(clamped)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, secs)
    }
    return String(format: "%d:%02d", minutes, secs)
}

private func sidebarLocalizedDateGroupTitle(_ group: LectureDateGroup) -> String {
    switch group {
    case .today: return L10n.tr("sidebar.group.today")
    case .yesterday: return L10n.tr("sidebar.group.yesterday")
    case .earlier: return L10n.tr("sidebar.group.earlier")
    }
}

private func sidebarLocalizedSpaceColorName(_ color: SpaceColor) -> String {
    switch color {
    case .blue: return L10n.tr("space.color.blue")
    case .green: return L10n.tr("space.color.green")
    case .purple: return L10n.tr("space.color.purple")
    case .orange: return L10n.tr("space.color.orange")
    case .pink: return L10n.tr("space.color.pink")
    case .gray: return L10n.tr("space.color.gray")
    }
}

private func sidebarFormatDate(_ date: Date, calendar: Calendar = .current) -> String {
    if calendar.isDateInToday(date) {
        return SidebarDateFormatters.timeFormatter.string(from: date)
    }
    if calendar.isDateInYesterday(date) {
        return L10n.tr("sidebar.date.yesterday")
    }
    return SidebarDateFormatters.dayFormatter.string(from: date)
}

private enum SidebarDateFormatters {
    static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()
}

// MARK: - Hairline Divider

private final class SidebarDividerView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        updateColor()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        updateColor()
    }

    private func updateColor() {
        layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }
}


// MARK: - Flipped Document View

private final class FlippedStackContainerView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Live Recording Banner View

private final class LiveRecordingBannerView: NSControl {
    private static let pulseAnimationKey = "recordingDotPulse"

    private let dotView = NSView()
    private let eyebrowLabel = NSTextField(labelWithString: L10n.tr("sidebar.live.recording_now"))
    private let titleLabel = NSTextField(labelWithString: "")
    private let elapsedLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPaused = false
    private var onActivate: (() -> Void)?

    init(onActivate: @escaping () -> Void) {
        self.onActivate = onActivate
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 4

        eyebrowLabel.translatesAutoresizingMaskIntoConstraints = false
        eyebrowLabel.attributedStringValue = sidebarTrackedHeader(
            L10n.tr("sidebar.live.recording_now"),
            font: .systemFont(ofSize: 9.5, weight: .bold),
            color: MainWindowTheme.stateRecording,
            kern: 0.65
        )
        eyebrowLabel.lineBreakMode = .byTruncatingTail

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        elapsedLabel.translatesAutoresizingMaskIntoConstraints = false
        elapsedLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        elapsedLabel.textColor = .secondaryLabelColor
        elapsedLabel.lineBreakMode = .byTruncatingTail
        elapsedLabel.maximumNumberOfLines = 1

        let topRow = NSStackView(views: [dotView, eyebrowLabel])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 6
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let contentStack = NSStackView(views: [topRow, titleLabel, elapsedLabel])
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 3
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(contentStack)

        NSLayoutConstraint.activate([
            dotView.widthAnchor.constraint(equalToConstant: 8),
            dotView.heightAnchor.constraint(equalToConstant: 8),

            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])

        refreshAppearance()
    }

    func apply(_ banner: LiveRecordingSidebarBanner) {
        isPaused = banner.isPaused
        let displayTitle = banner.title.trimmingCharacters(in: .whitespacesAndNewlines)
        titleLabel.stringValue = displayTitle.isEmpty ? L10n.tr("sidebar.live.untitled_lecture") : displayTitle
        elapsedLabel.stringValue = banner.isPaused
            ? L10n.tr("sidebar.live.paused_elapsed", banner.elapsedText)
            : L10n.tr("sidebar.live.recording_elapsed", banner.elapsedText)

        let eyebrowText = banner.isPaused ? L10n.tr("sidebar.live.paused") : L10n.tr("sidebar.live.recording_now")
        let eyebrowColor = banner.isPaused ? MainWindowTheme.stateWarning : MainWindowTheme.stateRecording
        eyebrowLabel.attributedStringValue = sidebarTrackedHeader(
            eyebrowText,
            font: .systemFont(ofSize: 9.5, weight: .bold),
            color: eyebrowColor,
            kern: 0.65
        )
        refreshAppearance()
        updatePulseAnimation()
    }

    func setPulseActive(_ active: Bool) {
        if active && !isPaused && !isHidden && window != nil {
            updatePulseAnimation()
        } else {
            dotView.layer?.removeAnimation(forKey: Self.pulseAnimationKey)
            dotView.layer?.opacity = 1.0
        }
    }

    private func updatePulseAnimation() {
        guard let dotLayer = dotView.layer else { return }
        if isPaused || isHidden || window == nil {
            dotLayer.removeAnimation(forKey: Self.pulseAnimationKey)
            dotLayer.opacity = 1.0
            return
        }
        guard dotLayer.animation(forKey: Self.pulseAnimationKey) == nil else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1.0
        pulse.toValue = 0.3
        pulse.duration = 0.85
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.isRemovedOnCompletion = false
        dotLayer.add(pulse, forKey: Self.pulseAnimationKey)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePulseAnimation()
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

    override func mouseUp(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else { return }
        onActivate?()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    func refreshAppearance() {
        let bgColor = isHovered
            ? MainWindowTheme.bgLiveCard.blended(withFraction: 0.05, of: .labelColor) ?? MainWindowTheme.bgLiveCard
            : MainWindowTheme.bgLiveCard
        layer?.backgroundColor = sidebarResolvedCGColor(bgColor, for: self)
        layer?.borderColor = sidebarResolvedCGColor(MainWindowTheme.borderLiveCard, for: self)

        let dotColor = isPaused ? MainWindowTheme.stateWarning : MainWindowTheme.stateRecording
        dotView.layer?.backgroundColor = sidebarResolvedCGColor(dotColor, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }
}

// MARK: - Space Row View (Filter + Drop Target + Context Menu)

private final class SpaceRowView: NSView {
    enum LeadingIndicator {
        case allIcon
        case uncategorizedDot
        case spaceColor(SpaceColor)
    }

    let filter: SpaceFilter
    let targetSpaceID: String?
    let acceptsDrop: Bool
    private let indicator: LeadingIndicator
    private let leadingContainer = NSView()
    private let iconImageView = NSImageView()
    private let dotView = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "0")
    private var isSelected: Bool
    private var isDropHighlighted = false
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    private let onSelect: (SpaceFilter) -> Void
    private let onDropLecture: (String, String?) -> Void
    private let onDropLectures: (([String], String?) -> Void)?
    private let onRenameSpace: ((String) -> Void)?
    private let onChangeSpaceColor: ((String, SpaceColor) -> Void)?
    private let onDeleteSpace: ((String) -> Void)?
    private let onMenuWillOpen: ((NSView, NSMenu) -> Void)?
    private let currentColor: SpaceColor?

    init(
        title: String,
        count: Int,
        filter: SpaceFilter,
        indicator: LeadingIndicator,
        isSelected: Bool,
        acceptsDrop: Bool,
        targetSpaceID: String?,
        currentColor: SpaceColor? = nil,
        onSelect: @escaping (SpaceFilter) -> Void,
        onDropLecture: @escaping (String, String?) -> Void,
        onDropLectures: (([String], String?) -> Void)? = nil,
        onRenameSpace: ((String) -> Void)? = nil,
        onChangeSpaceColor: ((String, SpaceColor) -> Void)? = nil,
        onDeleteSpace: ((String) -> Void)? = nil,
        onMenuWillOpen: ((NSView, NSMenu) -> Void)? = nil
    ) {
        self.filter = filter
        self.indicator = indicator
        self.isSelected = isSelected
        self.acceptsDrop = acceptsDrop
        self.targetSpaceID = targetSpaceID
        self.currentColor = currentColor
        self.onSelect = onSelect
        self.onDropLecture = onDropLecture
        self.onDropLectures = onDropLectures
        self.onRenameSpace = onRenameSpace
        self.onChangeSpaceColor = onChangeSpaceColor
        self.onDeleteSpace = onDeleteSpace
        self.onMenuWillOpen = onMenuWillOpen
        super.init(frame: .zero)
        setup(title: title, count: count)
    }

    func updateSelected(_ selected: Bool) {
        guard isSelected != selected else { return }
        isSelected = selected
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(title: String, count: Int) {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous

        if acceptsDrop {
            registerForDraggedTypes([SpacesSidebarView.lectureDragPasteboardType])
        }

        leadingContainer.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 4

        switch indicator {
        case .allIcon:
            let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
            iconImageView.image = NSImage(systemSymbolName: "tray.full", accessibilityDescription: "All Lectures")?
                .withSymbolConfiguration(cfg)
            iconImageView.contentTintColor = .secondaryLabelColor
            leadingContainer.addSubview(iconImageView)
            NSLayoutConstraint.activate([
                iconImageView.centerXAnchor.constraint(equalTo: leadingContainer.centerXAnchor),
                iconImageView.centerYAnchor.constraint(equalTo: leadingContainer.centerYAnchor),
                iconImageView.widthAnchor.constraint(equalToConstant: 14),
                iconImageView.heightAnchor.constraint(equalToConstant: 14),
            ])
        case .uncategorizedDot, .spaceColor:
            leadingContainer.addSubview(dotView)
            NSLayoutConstraint.activate([
                dotView.centerXAnchor.constraint(equalTo: leadingContainer.centerXAnchor),
                dotView.centerYAnchor.constraint(equalTo: leadingContainer.centerYAnchor),
                dotView.widthAnchor.constraint(equalToConstant: 8),
                dotView.heightAnchor.constraint(equalToConstant: 8),
            ])
        }

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 12.5, weight: isSelected ? .semibold : .regular)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.stringValue = "\(count)"
        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countLabel.textColor = .tertiaryLabelColor
        countLabel.alignment = .right
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        addSubview(leadingContainer)
        addSubview(titleLabel)
        addSubview(countLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),

            leadingContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            leadingContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            leadingContainer.widthAnchor.constraint(equalToConstant: 14),
            leadingContainer.heightAnchor.constraint(equalToConstant: 14),

            titleLabel.leadingAnchor.constraint(equalTo: leadingContainer.trailingAnchor, constant: 7),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 6),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        refreshAppearance()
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

    override func mouseUp(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else { return }
        onSelect(filter)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard case let .space(spaceID) = filter else { return nil }
        let menu = NSMenu()

        let renameItem = NSMenuItem(title: L10n.tr("common.rename_ellipsis"), action: #selector(handleRename), keyEquivalent: "")
        renameItem.target = self
        renameItem.representedObject = spaceID
        menu.addItem(renameItem)

        let colorItem = NSMenuItem(title: L10n.tr("sidebar.space.color"), action: nil, keyEquivalent: "")
        let colorSubmenu = NSMenu(title: L10n.tr("sidebar.space.color"))
        for color in SpaceColor.allCases {
            let item = NSMenuItem(title: sidebarLocalizedSpaceColorName(color), action: #selector(handleChangeColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = color
            item.image = sidebarSpaceDotImage(color: color.nsColor)
            item.state = (color == currentColor) ? .on : .off
            colorSubmenu.addItem(item)
        }
        colorItem.submenu = colorSubmenu
        menu.addItem(colorItem)

        menu.addItem(.separator())

        let deleteItem = NSMenuItem(title: L10n.tr("sidebar.space.delete_ellipsis"), action: #selector(handleDelete), keyEquivalent: "")
        deleteItem.target = self
        deleteItem.representedObject = spaceID
        menu.addItem(deleteItem)

        onMenuWillOpen?(self, menu)
        return menu
    }

    @objc private func handleRename() {
        guard case let .space(spaceID) = filter else { return }
        onRenameSpace?(spaceID)
    }

    @objc private func handleChangeColor(_ sender: NSMenuItem) {
        guard case let .space(spaceID) = filter,
              let color = sender.representedObject as? SpaceColor else { return }
        onChangeSpaceColor?(spaceID, color)
    }

    @objc private func handleDelete() {
        guard case let .space(spaceID) = filter else { return }
        onDeleteSpace?(spaceID)
    }

    // MARK: - Drag Destination

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard acceptsDrop, !lectureIDs(from: sender).isEmpty else { return [] }
        isDropHighlighted = true
        refreshAppearance()
        return .move
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard acceptsDrop, !lectureIDs(from: sender).isEmpty else { return [] }
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDropHighlighted = false
        refreshAppearance()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        if isDropHighlighted {
            isDropHighlighted = false
            refreshAppearance()
        }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDropHighlighted = false
        refreshAppearance()
        guard acceptsDrop else { return false }
        let ids = lectureIDs(from: sender)
        guard !ids.isEmpty else { return false }
        if ids.count > 1, let onDropLectures {
            onDropLectures(ids, targetSpaceID)
        } else {
            for id in ids {
                onDropLecture(id, targetSpaceID)
            }
        }
        return true
    }

    private func lectureIDs(from draggingInfo: NSDraggingInfo) -> [String] {
        let pb = draggingInfo.draggingPasteboard
        guard let value = pb.string(forType: SpacesSidebarView.lectureDragPasteboardType),
              !value.isEmpty else { return [] }
        return LectureSidebarSelection.decodeDragIDs(value)
    }

    // MARK: - Appearance

    func refreshAppearance() {
        if isDropHighlighted {
            layer?.backgroundColor = sidebarResolvedCGColor(NSColor.controlAccentColor.withAlphaComponent(0.14), for: self)
            layer?.borderColor = sidebarResolvedCGColor(NSColor.controlAccentColor, for: self)
            layer?.borderWidth = 1.5
        } else if isSelected {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChipActive, for: self)
            layer?.borderWidth = 0
            layer?.borderColor = nil
        } else if isHovered {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChip, for: self)
            layer?.borderWidth = 0
            layer?.borderColor = nil
        } else {
            layer?.backgroundColor = nil
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }

        switch indicator {
        case .allIcon:
            iconImageView.contentTintColor = isSelected ? .labelColor : .secondaryLabelColor
        case .uncategorizedDot:
            dotView.layer?.backgroundColor = nil
            dotView.layer?.borderWidth = 1.25
            dotView.layer?.borderColor = sidebarResolvedCGColor(.tertiaryLabelColor, for: self)
        case let .spaceColor(color):
            dotView.layer?.borderWidth = 0
            dotView.layer?.backgroundColor = sidebarResolvedCGColor(color.nsColor, for: self)
        }

        titleLabel.font = .systemFont(ofSize: 12.5, weight: isSelected ? .semibold : .regular)
        countLabel.textColor = isSelected ? .secondaryLabelColor : .tertiaryLabelColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }
}

// MARK: - Lecture Row Card (Drag Source + Context Menu)

private final class LectureRowCardView: NSView, NSDraggingSource {
    let lecture: LectureRecord
    private let spaces: [SpaceRecord]
    private var isSelected: Bool
    private var isHovered = false
    private var mouseDownPoint: NSPoint?
    private var didStartDrag = false
    private var trackingArea: NSTrackingArea?
    private var selectedLectureIDs: Set<String>
    private var dragLectureIDs: [String]
    private var actionLectureIDs: [String]

    private let titleLabel = NSTextField(labelWithString: "")
    private let metadataLabel = NSTextField(labelWithString: "")
    private let audioDot = NSView()
    private let summaryDot = NSView()

    private let onSelect: (String, NSEvent.ModifierFlags) -> Void
    private let onAssignToSpace: ([String], String?) -> Void
    private let onRename: (String) -> Void
    private let onRevealAudio: (String) -> Void
    private let onExport: ((String) -> Void)?
    private let onTrash: ([String]) -> Void
    private let onMenuWillOpen: ((NSView, NSMenu) -> Void)?

    init(
        lecture: LectureRecord,
        spaces: [SpaceRecord],
        isSelected: Bool,
        selectedLectureIDs: Set<String>,
        dragLectureIDs: [String],
        actionLectureIDs: [String],
        onSelect: @escaping (String, NSEvent.ModifierFlags) -> Void,
        onAssignToSpace: @escaping ([String], String?) -> Void,
        onRename: @escaping (String) -> Void,
        onRevealAudio: @escaping (String) -> Void,
        onExport: ((String) -> Void)? = nil,
        onTrash: @escaping ([String]) -> Void,
        onMenuWillOpen: ((NSView, NSMenu) -> Void)? = nil
    ) {
        self.lecture = lecture
        self.spaces = spaces
        self.isSelected = isSelected
        self.selectedLectureIDs = selectedLectureIDs
        self.dragLectureIDs = dragLectureIDs
        self.actionLectureIDs = actionLectureIDs
        self.onSelect = onSelect
        self.onAssignToSpace = onAssignToSpace
        self.onRename = onRename
        self.onRevealAudio = onRevealAudio
        self.onExport = onExport
        self.onTrash = onTrash
        self.onMenuWillOpen = onMenuWillOpen
        super.init(frame: .zero)
        setup()
    }

    func updateSelection(
        isSelected: Bool,
        selectedLectureIDs: Set<String>,
        dragLectureIDs: [String],
        actionLectureIDs: [String]
    ) {
        self.isSelected = isSelected
        self.selectedLectureIDs = selectedLectureIDs
        self.dragLectureIDs = dragLectureIDs
        self.actionLectureIDs = actionLectureIDs
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.stringValue = lecture.displayTitle
        titleLabel.font = .systemFont(ofSize: 12.5, weight: isSelected ? .semibold : .medium)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var metaParts: [String] = [sidebarFormatDate(lecture.createdAt)]
        if let duration = sidebarFormatDuration(lecture.durationSeconds) {
            metaParts.append(duration)
        }
        metadataLabel.translatesAutoresizingMaskIntoConstraints = false
        metadataLabel.stringValue = metaParts.joined(separator: " · ")
        metadataLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        metadataLabel.textColor = .secondaryLabelColor
        metadataLabel.lineBreakMode = .byTruncatingTail
        metadataLabel.maximumNumberOfLines = 1
        metadataLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        audioDot.translatesAutoresizingMaskIntoConstraints = false
        audioDot.wantsLayer = true
        audioDot.layer?.cornerRadius = 3
        audioDot.toolTip = L10n.tr("sidebar.lecture.audio_available")
        audioDot.isHidden = !lecture.hasAudio

        summaryDot.translatesAutoresizingMaskIntoConstraints = false
        summaryDot.wantsLayer = true
        summaryDot.layer?.cornerRadius = 3
        summaryDot.toolTip = L10n.tr("sidebar.lecture.summary_available")
        summaryDot.isHidden = !lecture.hasSummary

        let dotsStack = NSStackView(views: [audioDot, summaryDot])
        dotsStack.orientation = .horizontal
        dotsStack.alignment = .centerY
        dotsStack.spacing = 4
        dotsStack.translatesAutoresizingMaskIntoConstraints = false
        dotsStack.setContentHuggingPriority(.required, for: .horizontal)
        dotsStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let metaRow = NSStackView(views: [metadataLabel, spacer, dotsStack])
        metaRow.orientation = .horizontal
        metaRow.alignment = .centerY
        metaRow.spacing = 6
        metaRow.translatesAutoresizingMaskIntoConstraints = false

        let contentStack = NSStackView(views: [titleLabel, metaRow])
        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 3
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(contentStack)

        NSLayoutConstraint.activate([
            audioDot.widthAnchor.constraint(equalToConstant: 6),
            audioDot.heightAnchor.constraint(equalToConstant: 6),
            summaryDot.widthAnchor.constraint(equalToConstant: 6),
            summaryDot.heightAnchor.constraint(equalToConstant: 6),

            metaRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor),

            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])

        refreshAppearance()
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

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        if hypot(current.x - start.x, current.y - start.y) < 4 { return }

        didStartDrag = true
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(
            LectureSidebarSelection.encodeDragIDs(dragLectureIDs),
            forType: SpacesSidebarView.lectureDragPasteboardType
        )
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(bounds, contents: snapshotImage())
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            mouseDownPoint = nil
            didStartDrag = false
        }
        guard !didStartDrag else { return }
        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else { return }
        onSelect(lecture.id, event.modifierFlags)
    }

    private func snapshotImage() -> NSImage? {
        guard bounds.width > 1, bounds.height > 1,
              let rep = bitmapImageRepForCachingDisplay(in: bounds) else {
            return nil
        }
        cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }

    // MARK: - NSDraggingSource

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        mouseDownPoint = nil
        didStartDrag = false
        if isHovered {
            isHovered = false
            refreshAppearance()
        }
    }

    // MARK: - Context Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        if !selectedLectureIDs.contains(lecture.id) {
            onSelect(lecture.id, [])
        }
        let menu = NSMenu()

        let moveItem = NSMenuItem(title: L10n.tr("sidebar.lecture.move_to_space"), action: nil, keyEquivalent: "")
        let moveSubmenu = NSMenu(title: L10n.tr("sidebar.lecture.move_to_space"))

        let uncategorizedItem = NSMenuItem(
            title: L10n.tr("sidebar.uncategorized"),
            action: #selector(handleMoveToSpace(_:)),
            keyEquivalent: ""
        )
        uncategorizedItem.target = self
        uncategorizedItem.representedObject = NSNull()
        uncategorizedItem.state = (lecture.spaceID == nil) ? .on : .off
        moveSubmenu.addItem(uncategorizedItem)

        if !spaces.isEmpty {
            moveSubmenu.addItem(.separator())
            for space in spaces {
                let item = NSMenuItem(
                    title: space.name,
                    action: #selector(handleMoveToSpace(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = space.id
                item.image = sidebarSpaceDotImage(color: space.color.nsColor)
                item.state = (lecture.spaceID == space.id) ? .on : .off
                moveSubmenu.addItem(item)
            }
        }
        moveItem.submenu = moveSubmenu
        menu.addItem(moveItem)

        let renameItem = NSMenuItem(title: L10n.tr("common.rename_ellipsis"), action: #selector(handleRename), keyEquivalent: "")
        renameItem.target = self
        menu.addItem(renameItem)

        if onExport != nil {
            let exportItem = NSMenuItem(
                title: L10n.tr("sidebar.lecture.export_pdf_word"),
                action: #selector(handleExport),
                keyEquivalent: ""
            )
            exportItem.target = self
            menu.addItem(exportItem)
        }

        let revealItem = NSMenuItem(
            title: L10n.tr("sidebar.lecture.reveal_audio"),
            action: #selector(handleRevealAudio),
            keyEquivalent: ""
        )
        revealItem.target = self
        revealItem.isEnabled = lecture.hasAudio
        menu.addItem(revealItem)

        menu.addItem(.separator())

        let trashTitle = actionLectureIDs.count > 1
            ? L10n.tr("sidebar.lecture.trash_many", actionLectureIDs.count)
            : L10n.tr("common.move_to_trash_ellipsis")
        let trashItem = NSMenuItem(title: trashTitle, action: #selector(handleTrash), keyEquivalent: "")
        trashItem.target = self
        menu.addItem(trashItem)

        onMenuWillOpen?(self, menu)
        return menu
    }

    @objc private func handleMoveToSpace(_ sender: NSMenuItem) {
        if let spaceID = sender.representedObject as? String {
            onAssignToSpace(actionLectureIDs, spaceID)
        } else {
            onAssignToSpace(actionLectureIDs, nil)
        }
    }

    @objc private func handleRename() {
        onRename(lecture.id)
    }

    @objc private func handleRevealAudio() {
        onRevealAudio(lecture.id)
    }

    @objc private func handleExport() {
        onExport?(lecture.id)
    }

    @objc private func handleTrash() {
        onTrash(actionLectureIDs)
    }

    // MARK: - Appearance

    func refreshAppearance() {
        if isSelected {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgCanvas, for: self)
            layer?.borderColor = sidebarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
            layer?.borderWidth = 1
            layer?.shadowColor = NSColor.black.cgColor
            layer?.shadowOpacity = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.28 : 0.08
            layer?.shadowRadius = 4
            layer?.shadowOffset = CGSize(width: 0, height: -1)
            layer?.masksToBounds = false
        } else if isHovered {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChip, for: self)
            layer?.borderWidth = 0
            layer?.borderColor = nil
            layer?.shadowOpacity = 0
        } else {
            layer?.backgroundColor = nil
            layer?.borderWidth = 0
            layer?.borderColor = nil
            layer?.shadowOpacity = 0
        }

        titleLabel.font = .systemFont(ofSize: 12.5, weight: isSelected ? .semibold : .medium)
        audioDot.layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.accentLinkText, for: self)
        summaryDot.layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.stateSaved, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }
}

// MARK: - Settings Footer Row View

private final class SidebarSettingsFooterRowView: NSControl {
    private let iconImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: L10n.tr("settings.window.title"))
    private let shortcutBadgeView = NSView()
    private let shortcutLabel = NSTextField(labelWithString: "⌘,")
    private let onActivate: () -> Void

    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    init(onActivate: @escaping () -> Void) {
        self.onActivate = onActivate
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        toolTip = L10n.tr("settings.window.title")
        setAccessibilityRole(.button)
        setAccessibilityLabel(L10n.tr("settings.window.title"))

        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: L10n.tr("settings.window.title"))?
            .withSymbolConfiguration(config)
        iconImageView.imageScaling = .scaleProportionallyDown

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        shortcutBadgeView.translatesAutoresizingMaskIntoConstraints = false
        shortcutBadgeView.wantsLayer = true
        shortcutBadgeView.layer?.cornerRadius = 4.5
        shortcutBadgeView.layer?.cornerCurve = .continuous
        shortcutBadgeView.layer?.borderWidth = 0.75

        shortcutLabel.translatesAutoresizingMaskIntoConstraints = false
        shortcutLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        shortcutLabel.textColor = .secondaryLabelColor
        shortcutLabel.setContentHuggingPriority(.required, for: .horizontal)
        shortcutLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        shortcutBadgeView.addSubview(shortcutLabel)

        addSubview(iconImageView)
        addSubview(titleLabel)
        addSubview(shortcutBadgeView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),

            iconImageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 15),
            iconImageView.heightAnchor.constraint(equalToConstant: 15),

            titleLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            shortcutBadgeView.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            shortcutBadgeView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            shortcutBadgeView.centerYAnchor.constraint(equalTo: centerYAnchor),

            shortcutLabel.leadingAnchor.constraint(equalTo: shortcutBadgeView.leadingAnchor, constant: 5),
            shortcutLabel.trailingAnchor.constraint(equalTo: shortcutBadgeView.trailingAnchor, constant: -5),
            shortcutLabel.topAnchor.constraint(equalTo: shortcutBadgeView.topAnchor, constant: 2),
            shortcutLabel.bottomAnchor.constraint(equalTo: shortcutBadgeView.bottomAnchor, constant: -2),
        ])

        refreshAppearance()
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
        isPressed = false
        refreshAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        refreshAppearance()
    }

    override func mouseUp(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        let shouldActivate = isPressed && bounds.contains(localPoint)
        isPressed = false
        refreshAppearance()
        if shouldActivate {
            onActivate()
        }
    }

    override func performClick(_ sender: Any?) {
        onActivate()
    }

    func refreshLocalization() {
        let title = L10n.tr("settings.window.title")
        titleLabel.stringValue = title
        toolTip = title
        setAccessibilityLabel(title)
    }

    func refreshAppearance() {
        if isPressed {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChipActive, for: self)
        } else if isHovered {
            layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChip, for: self)
        } else {
            layer?.backgroundColor = nil
        }

        iconImageView.contentTintColor = (isHovered || isPressed) ? .labelColor : .secondaryLabelColor
        shortcutBadgeView.layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgChip, for: self)
        shortcutBadgeView.layer?.borderColor = sidebarResolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }
}

// MARK: - Spaces Sidebar View

final class SpacesSidebarView: NSView, NSMenuDelegate {
    static let preferredWidth: CGFloat = 248
    static let minWidth: CGFloat = 210
    static let maxWidth: CGFloat = 380
    static let lectureDragPasteboardType = NSPasteboard.PasteboardType("com.tony.lecturenotes.lecture-id")

    private let actions: SpacesSidebarActions

    private let rightBorderView = SidebarDividerView()
    private let spacesHeaderLabel = NSTextField(labelWithString: L10n.tr("sidebar.spaces.header"))
    private let addSpaceButton = HoverAwareButton()
    private let spacesStack = NSStackView()
    private let sectionDivider = SidebarDividerView()
    private lazy var liveBannerView = LiveRecordingBannerView { [weak self] in
        self?.actions.onSelectLiveLecture()
    }
    private let scrollView = NSScrollView()
    private let lecturesDocumentView = FlippedStackContainerView()
    private let lecturesStack = NSStackView()
    private let emptyStateLabel = NSTextField(labelWithString: "")
    private let footerDivider = SidebarDividerView()
    private lazy var settingsFooterRow = SidebarSettingsFooterRowView { [weak self] in
        self?.actions.onOpenSettings()
    }

    private var spaceRowViews: [SpaceRowView] = []
    private var lectureRowViews: [LectureRowCardView] = []
    private var retainedMenuOwner: NSView?
    private weak var activeContextMenu: NSMenu?
    private var contextMenuGeneration: Int = 0
    private var languageChangeObserver: NSObjectProtocol?

    private var lastState: SpacesSidebarViewState?

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.preferredWidth, height: NSView.noIntrinsicMetric)
    }

    init(actions: SpacesSidebarActions) {
        self.actions = actions
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        retainedMenuOwner = nil
        activeContextMenu = nil
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        if menu.delegate === self {
            menu.delegate = nil
        }
        guard activeContextMenu == nil || activeContextMenu === menu else {
            return
        }
        activeContextMenu = nil
        let closedGeneration = contextMenuGeneration
        // AppKit invokes menuDidClose(_:) synchronously before dispatching the clicked NSMenuItem action.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.contextMenuGeneration == closedGeneration else { return }
            self.retainedMenuOwner = nil
        }
    }

    private func registerOpenContextMenu(owner: NSView, menu: NSMenu) {
        contextMenuGeneration &+= 1
        retainedMenuOwner = owner
        activeContextMenu = menu
        menu.delegate = self
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        updateBackgroundColor()

        // Right hairline border
        rightBorderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rightBorderView)

        // SPACES header + add button
        spacesHeaderLabel.translatesAutoresizingMaskIntoConstraints = false
        spacesHeaderLabel.attributedStringValue = sidebarTrackedHeader(L10n.tr("sidebar.spaces.header"))

        let addSpaceConfig = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        addSpaceButton.translatesAutoresizingMaskIntoConstraints = false
        addSpaceButton.isBordered = false
        addSpaceButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: L10n.tr("sidebar.spaces.new"))?
            .withSymbolConfiguration(addSpaceConfig)
        addSpaceButton.contentTintColor = .secondaryLabelColor
        addSpaceButton.toolTip = L10n.tr("sidebar.spaces.new")
        addSpaceButton.target = self
        addSpaceButton.action = #selector(handleCreateSpace)
        addSpaceButton.wantsLayer = true
        addSpaceButton.layer?.cornerRadius = 6
        addSpaceButton.appliesDefaultHoverFill = true
        addSpaceButton.onHoverAppearance = { [weak self] hovered in
            self?.addSpaceButton.contentTintColor = hovered ? .labelColor : .secondaryLabelColor
        }

        let spacesHeaderRow = NSStackView(views: [spacesHeaderLabel, NSView(), addSpaceButton])
        spacesHeaderRow.orientation = .horizontal
        spacesHeaderRow.alignment = .centerY
        spacesHeaderRow.spacing = 4
        spacesHeaderRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spacesHeaderRow)

        // Spaces rows stack
        spacesStack.orientation = .vertical
        spacesStack.alignment = .leading
        spacesStack.spacing = 2
        spacesStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spacesStack)

        // Divider between spaces and live/lectures
        sectionDivider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(sectionDivider)

        // Live banner wrapper inside a vertical stack so collapsing removes height cleanly
        let bannerWrapper = NSStackView(views: [liveBannerView])
        bannerWrapper.orientation = .vertical
        bannerWrapper.alignment = .leading
        bannerWrapper.edgeInsets = NSEdgeInsets()
        bannerWrapper.translatesAutoresizingMaskIntoConstraints = false
        liveBannerView.isHidden = true
        bannerWrapper.isHidden = true
        addSubview(bannerWrapper)

        // Scrollable date-grouped lectures list
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        lecturesDocumentView.translatesAutoresizingMaskIntoConstraints = false
        lecturesStack.orientation = .vertical
        lecturesStack.alignment = .leading
        lecturesStack.spacing = 2
        lecturesStack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 14, right: 10)
        lecturesStack.translatesAutoresizingMaskIntoConstraints = false

        emptyStateLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyStateLabel.font = .systemFont(ofSize: 12)
        emptyStateLabel.textColor = .tertiaryLabelColor
        emptyStateLabel.alignment = .center
        emptyStateLabel.maximumNumberOfLines = 2
        emptyStateLabel.lineBreakMode = .byWordWrapping
        emptyStateLabel.isHidden = true

        lecturesDocumentView.addSubview(lecturesStack)
        lecturesDocumentView.addSubview(emptyStateLabel)
        scrollView.documentView = lecturesDocumentView
        addSubview(scrollView)

        footerDivider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footerDivider)
        addSubview(settingsFooterRow)

        let minWidthConstraint = widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minWidth)
        minWidthConstraint.priority = .defaultHigh

        NSLayoutConstraint.activate([
            minWidthConstraint,

            rightBorderView.trailingAnchor.constraint(equalTo: trailingAnchor),
            rightBorderView.topAnchor.constraint(equalTo: topAnchor),
            rightBorderView.bottomAnchor.constraint(equalTo: bottomAnchor),
            rightBorderView.widthAnchor.constraint(equalToConstant: 1),

            spacesHeaderRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            spacesHeaderRow.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor, constant: -10),
            spacesHeaderRow.topAnchor.constraint(equalTo: topAnchor, constant: 12),

            addSpaceButton.widthAnchor.constraint(equalToConstant: 20),
            addSpaceButton.heightAnchor.constraint(equalToConstant: 20),

            spacesStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            spacesStack.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor, constant: -8),
            spacesStack.topAnchor.constraint(equalTo: spacesHeaderRow.bottomAnchor, constant: 5),

            sectionDivider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            sectionDivider.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor, constant: -10),
            sectionDivider.topAnchor.constraint(equalTo: spacesStack.bottomAnchor, constant: 10),
            sectionDivider.heightAnchor.constraint(equalToConstant: 1),

            bannerWrapper.leadingAnchor.constraint(equalTo: leadingAnchor),
            bannerWrapper.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor),
            bannerWrapper.topAnchor.constraint(equalTo: sectionDivider.bottomAnchor),

            liveBannerView.widthAnchor.constraint(equalTo: bannerWrapper.widthAnchor, constant: -20),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor),
            scrollView.topAnchor.constraint(equalTo: bannerWrapper.bottomAnchor),
            scrollView.bottomAnchor.constraint(equalTo: footerDivider.topAnchor),

            footerDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
            footerDivider.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor),
            footerDivider.heightAnchor.constraint(equalToConstant: 1),

            settingsFooterRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            settingsFooterRow.trailingAnchor.constraint(equalTo: rightBorderView.leadingAnchor, constant: -8),
            settingsFooterRow.topAnchor.constraint(equalTo: footerDivider.bottomAnchor, constant: 7),
            settingsFooterRow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),

            lecturesDocumentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            lecturesDocumentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            lecturesDocumentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            lecturesDocumentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            lecturesDocumentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.contentView.heightAnchor),

            lecturesStack.leadingAnchor.constraint(equalTo: lecturesDocumentView.leadingAnchor),
            lecturesStack.trailingAnchor.constraint(equalTo: lecturesDocumentView.trailingAnchor),
            lecturesStack.topAnchor.constraint(equalTo: lecturesDocumentView.topAnchor),
            lecturesStack.bottomAnchor.constraint(lessThanOrEqualTo: lecturesDocumentView.bottomAnchor),

            emptyStateLabel.leadingAnchor.constraint(equalTo: lecturesDocumentView.leadingAnchor, constant: 18),
            emptyStateLabel.trailingAnchor.constraint(equalTo: lecturesDocumentView.trailingAnchor, constant: -18),
            emptyStateLabel.topAnchor.constraint(equalTo: lecturesDocumentView.topAnchor, constant: 32),
        ])

        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
    }

    // MARK: - Public API

    func refreshLocalization() {
        spacesHeaderLabel.attributedStringValue = sidebarTrackedHeader(L10n.tr("sidebar.spaces.header"))
        addSpaceButton.toolTip = L10n.tr("sidebar.spaces.new")
        settingsFooterRow.refreshLocalization()
        if let state = lastState {
            if let banner = state.liveBanner {
                liveBannerView.apply(banner)
            }
            rebuildSpacesList(state: state)
            rebuildLecturesList(state: state)
        }
    }

    func update(state: SpacesSidebarViewState) {
        let previous = lastState
        lastState = state

        // Update live recording banner without rebuilding lists if only the timer ticked.
        let bannerWrapper = liveBannerView.superview as? NSStackView
        if let banner = state.liveBanner {
            bannerWrapper?.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 2, right: 10)
            bannerWrapper?.isHidden = false
            liveBannerView.isHidden = false
            liveBannerView.apply(banner)
            liveBannerView.setPulseActive(true)
        } else {
            liveBannerView.setPulseActive(false)
            liveBannerView.isHidden = true
            bannerWrapper?.edgeInsets = NSEdgeInsets()
            bannerWrapper?.isHidden = true
        }

        let spacesStructureChanged = previous == nil
            || previous?.spaces != state.spaces
            || previous?.spaceCounts != state.spaceCounts
            || previous?.allLecturesCount != state.allLecturesCount

        if spacesStructureChanged {
            rebuildSpacesList(state: state)
        } else if previous?.activeFilter != state.activeFilter {
            let previousHadUncategorized = spaceRowViews.contains { $0.filter == .uncategorized }
            let categorizedCount = state.spaces.reduce(0) { $0 + (state.spaceCounts[$1.id] ?? 0) }
            let uncategorizedCount = max(0, state.allLecturesCount - categorizedCount)
            let needsUncategorizedRow = uncategorizedCount > 0 || state.activeFilter == .uncategorized
            if previousHadUncategorized != needsUncategorizedRow {
                rebuildSpacesList(state: state)
            } else {
                for row in spaceRowViews {
                    row.updateSelected(row.filter == state.activeFilter)
                }
            }
        }

        let lecturesStructureChanged = previous == nil
            || previous?.spaces != state.spaces
            || previous?.searchQuery != state.searchQuery
            || previous?.activeFilter != state.activeFilter
            || !groupedLecturesEqual(previous?.groupedLectures, state.groupedLectures)

        if lecturesStructureChanged {
            rebuildLecturesList(state: state)
        } else if previous?.selectedLectureID != state.selectedLectureID
                    || previous?.selectedLectureIDs != state.selectedLectureIDs {
            updateLectureSelectionInPlace(state: state)
        }
    }

    func clickSettingsFooterForTesting() {
        settingsFooterRow.performClick(nil)
    }

    // MARK: - Actions

    @objc private func handleCreateSpace() {
        actions.onCreateSpace()
    }

    // MARK: - List Builders

    private func rebuildSpacesList(state: SpacesSidebarViewState) {
        for view in spacesStack.arrangedSubviews {
            spacesStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        spaceRowViews.removeAll()

        func appendSpaceRow(_ row: SpaceRowView) {
            spacesStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: spacesStack.widthAnchor).isActive = true
            spaceRowViews.append(row)
        }

        appendSpaceRow(
            SpaceRowView(
                title: L10n.tr("sidebar.all_lectures"),
                count: state.allLecturesCount,
                filter: .all,
                indicator: .allIcon,
                isSelected: state.activeFilter == .all,
                acceptsDrop: false,
                targetSpaceID: nil,
                onSelect: actions.onSelectFilter,
                onDropLecture: actions.onAssignLectureToSpace,
                onDropLectures: actions.onAssignLecturesToSpace
            )
        )

        let categorizedCount = state.spaces.reduce(0) { $0 + (state.spaceCounts[$1.id] ?? 0) }
        let uncategorizedCount = max(0, state.allLecturesCount - categorizedCount)
        if uncategorizedCount > 0 || state.activeFilter == .uncategorized {
            appendSpaceRow(
                SpaceRowView(
                    title: L10n.tr("sidebar.uncategorized"),
                    count: uncategorizedCount,
                    filter: .uncategorized,
                    indicator: .uncategorizedDot,
                    isSelected: state.activeFilter == .uncategorized,
                    acceptsDrop: true,
                    targetSpaceID: nil,
                    onSelect: actions.onSelectFilter,
                    onDropLecture: actions.onAssignLectureToSpace,
                    onDropLectures: actions.onAssignLecturesToSpace
                )
            )
        }

        for space in state.spaces {
            appendSpaceRow(
                SpaceRowView(
                    title: space.name,
                    count: state.spaceCounts[space.id] ?? 0,
                    filter: .space(space.id),
                    indicator: .spaceColor(space.color),
                    isSelected: state.activeFilter == .space(space.id),
                    acceptsDrop: true,
                    targetSpaceID: space.id,
                    currentColor: space.color,
                    onSelect: actions.onSelectFilter,
                    onDropLecture: actions.onAssignLectureToSpace,
                    onDropLectures: actions.onAssignLecturesToSpace,
                    onRenameSpace: actions.onRenameSpace,
                    onChangeSpaceColor: actions.onChangeSpaceColor,
                    onDeleteSpace: actions.onDeleteSpace,
                    onMenuWillOpen: { [weak self] owner, menu in
                        self?.registerOpenContextMenu(owner: owner, menu: menu)
                    }
                )
            )
        }
    }

    private func updateLectureSelectionInPlace(state: SpacesSidebarViewState) {
        let visibleIDs = state.groupedLectures
            .filter { !$0.lectures.isEmpty }
            .flatMap { $0.lectures.map(\.id) }
        for row in lectureRowViews {
            let lecture = row.lecture
            let selectedIDs = state.selectedLectureIDs.isEmpty && state.selectedLectureID == lecture.id
                ? Set([lecture.id])
                : state.selectedLectureIDs
            let actionIDs = selectedIDs.contains(lecture.id) && selectedIDs.count > 1
                ? visibleIDs.filter { selectedIDs.contains($0) }
                : [lecture.id]
            let dragIDs = actionIDs
            row.updateSelection(
                isSelected: selectedIDs.contains(lecture.id),
                selectedLectureIDs: selectedIDs,
                dragLectureIDs: dragIDs,
                actionLectureIDs: actionIDs
            )
        }
    }

    private func rebuildLecturesList(state: SpacesSidebarViewState) {
        for view in lecturesStack.arrangedSubviews {
            lecturesStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        lectureRowViews.removeAll()

        let nonEmptyGroups = state.groupedLectures.filter { !$0.lectures.isEmpty }
        guard !nonEmptyGroups.isEmpty else {
            emptyStateLabel.isHidden = false
            let trimmedQuery = state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedQuery.isEmpty {
                emptyStateLabel.stringValue = L10n.tr("sidebar.empty.search", trimmedQuery)
            } else if case .space = state.activeFilter {
                emptyStateLabel.stringValue = L10n.tr("sidebar.empty.space")
            } else if case .uncategorized = state.activeFilter {
                emptyStateLabel.stringValue = L10n.tr("sidebar.empty.uncategorized")
            } else {
                emptyStateLabel.stringValue = L10n.tr("sidebar.empty.all")
            }
            return
        }

        emptyStateLabel.isHidden = true
        let visibleIDs = nonEmptyGroups.flatMap { $0.lectures.map(\.id) }

        for (index, entry) in nonEmptyGroups.enumerated() {
            let headerContainer = NSView()
            headerContainer.translatesAutoresizingMaskIntoConstraints = false
            let headerLabel = NSTextField(labelWithString: "")
            headerLabel.translatesAutoresizingMaskIntoConstraints = false
            headerLabel.attributedStringValue = sidebarTrackedHeader(sidebarLocalizedDateGroupTitle(entry.group))
            headerContainer.addSubview(headerLabel)
            NSLayoutConstraint.activate([
                headerLabel.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 6),
                headerLabel.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor, constant: -6),
                headerLabel.topAnchor.constraint(equalTo: headerContainer.topAnchor, constant: index == 0 ? 2 : 10),
                headerLabel.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor, constant: -4),
            ])
            lecturesStack.addArrangedSubview(headerContainer)
            headerContainer.widthAnchor.constraint(equalTo: lecturesStack.widthAnchor, constant: -20).isActive = true

            for lecture in entry.lectures {
                let selectedIDs = state.selectedLectureIDs.isEmpty && state.selectedLectureID == lecture.id
                    ? Set([lecture.id])
                    : state.selectedLectureIDs
                let actionIDs: [String]
                if selectedIDs.contains(lecture.id), selectedIDs.count > 1 {
                    actionIDs = visibleIDs.filter { selectedIDs.contains($0) }
                } else {
                    actionIDs = [lecture.id]
                }
                let dragIDs = selectedIDs.contains(lecture.id) && selectedIDs.count > 1
                    ? visibleIDs.filter { selectedIDs.contains($0) }
                    : [lecture.id]
                let row = LectureRowCardView(
                    lecture: lecture,
                    spaces: state.spaces,
                    isSelected: selectedIDs.contains(lecture.id),
                    selectedLectureIDs: selectedIDs,
                    dragLectureIDs: dragIDs,
                    actionLectureIDs: actionIDs,
                    onSelect: actions.onSelectLecture,
                    onAssignToSpace: { [weak self] ids, spaceID in
                        guard let self else { return }
                        if let bulk = self.actions.onAssignLecturesToSpace {
                            bulk(ids, spaceID)
                        } else {
                            for id in ids {
                                self.actions.onAssignLectureToSpace(id, spaceID)
                            }
                        }
                    },
                    onRename: actions.onRenameLecture,
                    onRevealAudio: actions.onRevealLectureAudio,
                    onExport: actions.onExportLecture,
                    onTrash: { [weak self] ids in
                        guard let self else { return }
                        if let bulk = self.actions.onTrashLectures {
                            bulk(ids)
                        } else {
                            for id in ids {
                                self.actions.onTrashLecture(id)
                            }
                        }
                    },
                    onMenuWillOpen: { [weak self] owner, menu in
                        self?.registerOpenContextMenu(owner: owner, menu: menu)
                    }
                )
                lecturesStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: lecturesStack.widthAnchor, constant: -20).isActive = true
                lectureRowViews.append(row)
            }
        }
    }

    private func groupedLecturesEqual(
        _ lhs: [(group: LectureDateGroup, lectures: [LectureRecord])]?,
        _ rhs: [(group: LectureDateGroup, lectures: [LectureRecord])]
    ) -> Bool {
        guard let lhs, lhs.count == rhs.count else { return false }
        for (l, r) in zip(lhs, rhs) {
            if l.group != r.group || l.lectures != r.lectures {
                return false
            }
        }
        return true
    }

    // MARK: - Appearance

    private func updateBackgroundColor() {
        layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgDrawer, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackgroundColor()
        liveBannerView.refreshAppearance()
        settingsFooterRow.refreshAppearance()
        for row in spaceRowViews {
            row.refreshAppearance()
        }
        for row in lectureRowViews {
            row.refreshAppearance()
        }
    }
}

// MARK: - Lecture Search Board

final class LectureSearchBoardView: NSView, NSSearchFieldDelegate {
    var onQueryChanged: ((String) -> Void)?
    var onSelectLecture: ((String) -> Void)?
    var onDismiss: (() -> Void)?

    private let dimView = NSView()
    private let cardView = NSView()
    private let searchField = NSSearchField()
    private let resultsScrollView = NSScrollView()
    private let resultsDocumentView = SearchBoardFlippedView()
    private let resultsStack = NSStackView()
    private let resultsHeading = NSTextField(labelWithString: L10n.tr("search.notes_matches"))
    private let emptyLabel = NSTextField(labelWithString: L10n.tr("search.no_matching_lectures"))
    private var resultButtons: [SearchBoardResultButton] = []
    private var isSuppressingSearchCallback = false
    private var currentQuery = ""
    private var resultsHeadingHeightConstraint: NSLayoutConstraint!
    private(set) var isPresented = false
    private var languageChangeObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refreshLocalization() {
        searchField.placeholderString = L10n.tr("search.placeholder")
        searchField.setAccessibilityLabel(L10n.tr("search.accessibility"))
        resultsHeading.stringValue = L10n.tr("search.notes_matches")
        emptyLabel.stringValue = L10n.tr("search.no_matching_lectures")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        wantsLayer = true

        dimView.translatesAutoresizingMaskIntoConstraints = false
        dimView.wantsLayer = true
        addSubview(dimView)

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.wantsLayer = true
        cardView.layer?.cornerRadius = 12
        cardView.layer?.cornerCurve = .continuous
        cardView.layer?.borderWidth = 1
        cardView.shadow = NSShadow()
        cardView.layer?.shadowOpacity = 0.18
        cardView.layer?.shadowRadius = 24
        cardView.layer?.shadowOffset = CGSize(width: 0, height: -8)
        addSubview(cardView)

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = L10n.tr("search.placeholder")
        searchField.font = .systemFont(ofSize: 15)
        searchField.controlSize = .large
        searchField.sendsSearchStringImmediately = true
        searchField.sendsWholeSearchString = false
        searchField.focusRingType = .default
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(handleSearchFieldAction(_:))
        searchField.setAccessibilityLabel(L10n.tr("search.accessibility"))
        cardView.addSubview(searchField)

        resultsScrollView.translatesAutoresizingMaskIntoConstraints = false
        resultsScrollView.drawsBackground = false
        resultsScrollView.hasVerticalScroller = true
        resultsScrollView.hasHorizontalScroller = false
        resultsScrollView.autohidesScrollers = true
        resultsScrollView.borderType = .noBorder
        resultsDocumentView.translatesAutoresizingMaskIntoConstraints = false
        resultsStack.orientation = .vertical
        resultsStack.alignment = .leading
        resultsStack.spacing = 2
        resultsStack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 10, right: 8)
        resultsStack.translatesAutoresizingMaskIntoConstraints = false
        resultsDocumentView.addSubview(resultsStack)
        resultsScrollView.documentView = resultsDocumentView
        cardView.addSubview(resultsScrollView)

        resultsHeading.translatesAutoresizingMaskIntoConstraints = false
        resultsHeading.font = .systemFont(ofSize: 11, weight: .semibold)
        resultsHeading.textColor = .tertiaryLabelColor
        resultsHeading.isHidden = true
        cardView.addSubview(resultsHeading)
        resultsHeadingHeightConstraint = resultsHeading.heightAnchor.constraint(equalToConstant: 0)

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.font = .systemFont(ofSize: 12.5)
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.isHidden = true
        cardView.addSubview(emptyLabel)

        let preferredCardWidth = cardView.widthAnchor.constraint(equalToConstant: 520)
        preferredCardWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            cardView.centerXAnchor.constraint(equalTo: centerXAnchor),
            cardView.topAnchor.constraint(equalTo: topAnchor, constant: 88),
            preferredCardWidth,
            cardView.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -32),
            cardView.heightAnchor.constraint(equalToConstant: 420),

            searchField.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            searchField.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 16),
            searchField.heightAnchor.constraint(equalToConstant: 32),

            resultsHeading.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 18),
            resultsHeading.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -18),
            resultsHeading.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            resultsHeadingHeightConstraint,

            resultsScrollView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            resultsScrollView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            resultsScrollView.topAnchor.constraint(equalTo: resultsHeading.bottomAnchor, constant: 4),
            resultsScrollView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            resultsDocumentView.leadingAnchor.constraint(equalTo: resultsScrollView.contentView.leadingAnchor),
            resultsDocumentView.trailingAnchor.constraint(equalTo: resultsScrollView.contentView.trailingAnchor),
            resultsDocumentView.topAnchor.constraint(equalTo: resultsScrollView.contentView.topAnchor),
            resultsDocumentView.widthAnchor.constraint(equalTo: resultsScrollView.contentView.widthAnchor),
            resultsDocumentView.heightAnchor.constraint(greaterThanOrEqualTo: resultsScrollView.contentView.heightAnchor),

            resultsStack.leadingAnchor.constraint(equalTo: resultsDocumentView.leadingAnchor),
            resultsStack.trailingAnchor.constraint(equalTo: resultsDocumentView.trailingAnchor),
            resultsStack.topAnchor.constraint(equalTo: resultsDocumentView.topAnchor),
            resultsStack.bottomAnchor.constraint(lessThanOrEqualTo: resultsDocumentView.bottomAnchor),

            emptyLabel.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 20),
            emptyLabel.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -20),
            emptyLabel.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 36),
        ])

        refreshAppearance()

        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
    }

    func present(query: String, results: [LectureSearchHit]) {
        isPresented = true
        isHidden = false
        update(query: query, results: results)
        window?.makeFirstResponder(searchField)
    }

    func update(query: String, results: [LectureSearchHit]) {
        currentQuery = query
        if searchField.currentEditor() == nil && searchField.stringValue != query {
            isSuppressingSearchCallback = true
            searchField.stringValue = query
            isSuppressingSearchCallback = false
        }
        rebuildResults(results)
    }

    func dismiss() {
        guard isPresented else { return }
        isPresented = false
        isHidden = true
        window?.makeFirstResponder(nil)
        onDismiss?()
    }

    func focusSearchField() {
        window?.makeFirstResponder(searchField)
    }

    func setQueryForTesting(_ query: String) {
        isSuppressingSearchCallback = true
        searchField.stringValue = query
        isSuppressingSearchCallback = false
        currentQuery = query
    }

    func selectFirstResultForTesting() {
        resultButtons.first?.performClick(nil)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !cardView.frame.contains(point) {
            dismiss()
            return
        }
        super.mouseDown(with: event)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    @objc private func handleSearchFieldAction(_ sender: NSSearchField) {
        guard !isSuppressingSearchCallback, sender === searchField else { return }
        onQueryChanged?(sender.stringValue)
    }

    func controlTextDidChange(_ obj: Notification) {
        guard !isSuppressingSearchCallback,
              let field = obj.object as? NSSearchField,
              field === searchField else { return }
        onQueryChanged?(field.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            dismiss()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            selectFirstResultForTesting()
            return true
        }
        return false
    }

    private func rebuildResults(_ results: [LectureSearchHit]) {
        for view in resultsStack.arrangedSubviews {
            resultsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        resultButtons.removeAll()
        emptyLabel.isHidden = !results.isEmpty
        resultsScrollView.isHidden = results.isEmpty
        let trimmedQuery = currentQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBodyMatch = results.contains { $0.source == .notes || $0.source == .summary || $0.source == .transcript }
        let showHeading = !trimmedQuery.isEmpty && hasBodyMatch
        resultsHeading.isHidden = !showHeading
        resultsHeading.stringValue = L10n.tr("search.notes_matches")
        resultsHeadingHeightConstraint.constant = showHeading ? 14 : 0

        for hit in results.prefix(40) {
            let button = SearchBoardResultButton(hit: hit, query: trimmedQuery) { [weak self] lectureID in
                self?.onSelectLecture?(lectureID)
            }
            resultsStack.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: resultsStack.widthAnchor, constant: -16).isActive = true
            resultButtons.append(button)
        }
    }

    private func refreshAppearance() {
        dimView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.28).cgColor
        cardView.layer?.backgroundColor = sidebarResolvedCGColor(MainWindowTheme.bgCanvas, for: cardView)
        cardView.layer?.borderColor = sidebarResolvedCGColor(MainWindowTheme.borderSubtle, for: cardView)
        resultsHeading.textColor = .tertiaryLabelColor
        for button in resultButtons {
            button.refreshAppearance()
        }
    }
}

private final class SearchBoardFlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class SearchBoardResultButton: HoverAwareButton {
    private let lectureID: String
    private let onSelect: (String) -> Void
    private let query: String
    private let titleLabel = NSTextField(labelWithString: "")
    private let snippetLabel = NSTextField(wrappingLabelWithString: "")
    private let metaLabel = NSTextField(labelWithString: "")
    private let lectureTitle: String
    private let snippetText: String

    init(hit: LectureSearchHit, query: String, onSelect: @escaping (String) -> Void) {
        self.lectureID = hit.lecture.id
        self.onSelect = onSelect
        self.query = query
        self.lectureTitle = hit.lecture.displayTitle
        self.snippetText = hit.snippet
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        title = ""
        imagePosition = .noImage
        target = self
        action = #selector(handleClick)
        appliesDefaultHoverFill = true
        setAccessibilityLabel(hit.lecture.displayTitle)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        snippetLabel.translatesAutoresizingMaskIntoConstraints = false
        snippetLabel.font = .systemFont(ofSize: 12)
        snippetLabel.textColor = .secondaryLabelColor
        snippetLabel.maximumNumberOfLines = 2
        snippetLabel.lineBreakMode = .byWordWrapping
        snippetLabel.isHidden = hit.snippet.isEmpty
        addSubview(snippetLabel)

        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.stringValue = LectureLibraryStore.formatDisplayDate(hit.lecture.createdAt)
        metaLabel.font = .systemFont(ofSize: 11.5)
        metaLabel.textColor = .secondaryLabelColor
        addSubview(metaLabel)

        let hasSnippet = !hit.snippet.isEmpty
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: hasSnippet ? 78 : 44),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            snippetLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            snippetLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            snippetLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(
                equalTo: hasSnippet ? snippetLabel.bottomAnchor : titleLabel.bottomAnchor,
                constant: hasSnippet ? 3 : 1
            ),
        ])
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    @objc private func handleClick() {
        onSelect(lectureID)
    }

    func refreshAppearance() {
        titleLabel.attributedStringValue = LectureSearchMatch.attributedSnippet(
            lectureTitle,
            query: query,
            baseColor: .labelColor,
            font: .systemFont(ofSize: 13, weight: .medium)
        )
        snippetLabel.attributedStringValue = LectureSearchMatch.attributedSnippet(
            snippetText,
            query: query,
            baseColor: .secondaryLabelColor,
            font: .systemFont(ofSize: 12)
        )
        metaLabel.textColor = .secondaryLabelColor
    }
}
