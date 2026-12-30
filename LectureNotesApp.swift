import AppKit
import AVFoundation
import Foundation
import Speech

final class LectureApplication: NSApplication {
    var commandShiftS: (() -> Void)?
    var commandShiftP: (() -> Void)?
    var shouldInterceptRecordingShortcuts: (() -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, (shouldInterceptRecordingShortcuts?() ?? true) {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.command), flags.contains(.shift), !flags.contains(.option), !flags.contains(.control) {
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "s":
                    commandShiftS?()
                    return
                case "p":
                    commandShiftP?()
                    return
                default:
                    break
                }
            }
        }
        super.sendEvent(event)
    }
}

private final class MainWindowDraggableHeaderView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

private final class PassThroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class FocusForwardingScrollView: NSScrollView {
    override func mouseDown(with event: NSEvent) {
        if let textView = documentView as? NSTextView, textView.isEditable {
            window?.makeFirstResponder(textView)
            let end = (textView.string as NSString).length
            textView.setSelectedRange(NSRange(location: end, length: 0))
            return
        }
        super.mouseDown(with: event)
    }
}

private final class BottomFadeGradientView: NSView {
    private let gradientLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        gradientLayer.locations = [0.0, 0.62, 1.0]
        layer?.addSublayer(gradientLayer)
        updateGradient()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateGradient()
    }

    private func updateGradient() {
        var resolved = NSColor.windowBackgroundColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = MainWindowTheme.bgCanvas.usingColorSpace(.sRGB) ?? .windowBackgroundColor
        }
        gradientLayer.colors = [
            resolved.withAlphaComponent(0.0).cgColor,
            resolved.withAlphaComponent(0.88).cgColor,
            resolved.withAlphaComponent(1.0).cgColor,
        ]
    }
}

private final class SolidThemedView: NSView {
    var colorToken: NSColor {
        didSet { applyColor() }
    }

    init(color: NSColor) {
        self.colorToken = color
        super.init(frame: .zero)
        wantsLayer = true
        applyColor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColor()
    }

    private func applyColor() {
        var cg = colorToken.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            cg = colorToken.cgColor
        }
        layer?.backgroundColor = cg
    }
}

private final class TitlebarAccentButton: HoverAwareButton {
    init(symbol: String, accessibilityDescription: String, toolTip: String, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        self.toolTip = toolTip
        self.target = target
        self.action = action
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: accessibilityDescription)?
            .withSymbolConfiguration(config)
        imagePosition = .imageOnly
        contentTintColor = .white
        translatesAutoresizingMaskIntoConstraints = false
        appliesDefaultHoverFill = false
        setAccessibilityLabel(accessibilityDescription)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 28),
        ])
        refreshAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { refreshAppearance() }
    }

    override func pointerHoverDidChange() {
        refreshAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    private func refreshAppearance() {
        let base = NSColor.controlAccentColor
        let pressed = isHighlighted ? base.blended(withFraction: 0.18, of: .black) ?? base : base
        let effective = (!isHighlighted && isPointerHovered && isEnabled)
            ? (pressed.blended(withFraction: 0.18, of: .white) ?? pressed)
            : pressed
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = effective.cgColor
        }
    }
}

private final class TitlebarIconButton: HoverAwareButton {
    var isActiveHighlight: Bool = false {
        didSet { updateHighlight() }
    }
    private let statusDot = NSView()
    var showsStatusDot: Bool = false {
        didSet { statusDot.isHidden = !showsStatusDot }
    }

    init(symbol: String, toolTip: String, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        self.toolTip = toolTip
        self.target = target
        self.action = action
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?.withSymbolConfiguration(config)
        imagePosition = .imageOnly
        contentTintColor = .secondaryLabelColor
        translatesAutoresizingMaskIntoConstraints = false
        appliesDefaultHoverFill = false

        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 3
        statusDot.translatesAutoresizingMaskIntoConstraints = false
        statusDot.isHidden = true
        addSubview(statusDot)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 26),
            statusDot.widthAnchor.constraint(equalToConstant: 6),
            statusDot.heightAnchor.constraint(equalToConstant: 6),
            statusDot.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
            statusDot.topAnchor.constraint(equalTo: topAnchor, constant: 3),
        ])
        updateHighlight()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateHighlight()
    }

    override func pointerHoverDidChange() {
        updateHighlight()
    }

    private func updateHighlight() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let fill: NSColor
            if isActiveHighlight {
                fill = MainWindowTheme.bgChipActive
            } else if isPointerHovered && isEnabled {
                fill = MainWindowTheme.bgChipActive
            } else {
                fill = .clear
            }
            layer?.backgroundColor = fill.cgColor
            statusDot.layer?.backgroundColor = MainWindowTheme.stateSaved.cgColor
            statusDot.layer?.borderWidth = 1
            statusDot.layer?.borderColor = MainWindowTheme.bgCanvas.cgColor
        }
        contentTintColor = (isActiveHighlight || (isPointerHovered && isEnabled)) ? .labelColor : .secondaryLabelColor
    }
}

private final class CompactChipPopUpButton: HoverAwarePopUpButton {
    var minChipWidth: CGFloat = 64
    var maxChipWidth: CGFloat = 168

    override init(frame buttonFrame: NSRect, pullsDown flag: Bool) {
        super.init(frame: buttonFrame, pullsDown: flag)
        autoenablesItems = false
        menu?.autoenablesItems = false
        cell?.lineBreakMode = .byTruncatingTail
        wantsLayer = true
        layer?.cornerRadius = 7
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        autoenablesItems = false
        menu?.autoenablesItems = false
        cell?.lineBreakMode = .byTruncatingTail
        wantsLayer = true
        layer?.cornerRadius = 7
    }

    override func pointerHoverDidChange() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (isPointerHovered && isEnabled)
                ? MainWindowTheme.bgChipActive.cgColor
                : NSColor.clear.cgColor
        }
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        let title = selectedItem?.title ?? titleOfSelectedItem ?? ""
        let font = self.font ?? .systemFont(ofSize: 11.5, weight: .medium)
        let textWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
        let imageExtra: CGFloat = selectedItem?.image != nil ? 16 : 0
        let width = min(maxChipWidth, max(minChipWidth, textWidth + 34 + imageExtra))
        return NSSize(width: width, height: base.height)
    }

    override func select(_ item: NSMenuItem?) {
        super.select(item)
        invalidateIntrinsicContentSize()
    }

    override func selectItem(at index: Int) {
        super.selectItem(at: index)
        invalidateIntrinsicContentSize()
    }

    override func selectItem(withTitle title: String) {
        super.selectItem(withTitle: title)
        invalidateIntrinsicContentSize()
    }

    override func removeAllItems() {
        super.removeAllItems()
        invalidateIntrinsicContentSize()
    }
}

private final class MetadataChipButton: HoverAwareButton {
    init(title: String, symbol: String, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.borderWidth = 0.5
        imagePosition = .imageLeading
        imageHugsTitle = true
        self.target = target
        self.action = action
        translatesAutoresizingMaskIntoConstraints = false
        let config = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .medium)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(config)
        contentTintColor = .secondaryLabelColor
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        )
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        appliesDefaultHoverFill = false
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: ceil(base.width) + 16, height: 24)
    }

    override var isEnabled: Bool {
        didSet { alphaValue = isEnabled ? 1.0 : 0.45 }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func setChipTitle(_ text: String, symbol: String, tint: NSColor = .secondaryLabelColor) {
        let config = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .medium)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)?.withSymbolConfiguration(config)
        contentTintColor = tint
        attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ]
        )
        invalidateIntrinsicContentSize()
    }

    override func pointerHoverDidChange() {
        updateColors()
    }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let fill = (isPointerHovered && isEnabled) ? MainWindowTheme.bgChipActive : MainWindowTheme.bgChip
            layer?.backgroundColor = fill.cgColor
            layer?.borderColor = MainWindowTheme.borderSubtle.cgColor
        }
        contentTintColor = (isPointerHovered && isEnabled) ? .labelColor : .secondaryLabelColor
    }
}

private final class NotesModeToggleButton: HoverAwareButton {
    init(target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 0.5
        self.target = target
        self.action = action
        toolTip = L10n.tr("notes.toggle_mode.tooltip")
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        heightAnchor.constraint(equalToConstant: 22).isActive = true
        appliesDefaultHoverFill = false
        setModeTitle(L10n.tr("notes.mode.live"))
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        return NSSize(width: ceil(base.width) + 14, height: 22)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func setModeTitle(_ text: String) {
        attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        invalidateIntrinsicContentSize()
    }

    override func pointerHoverDidChange() {
        updateColors()
    }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let fill = (isPointerHovered && isEnabled) ? MainWindowTheme.bgChipActive : MainWindowTheme.bgChip
            layer?.backgroundColor = fill.cgColor
            layer?.borderColor = MainWindowTheme.borderSubtle.cgColor
        }
    }
}

private final class DrawerResizeHandleView: NSView {
    private static let hitWidth: CGFloat = 9
    private static let indicatorWidth: CGFloat = 3

    var onDragBegan: (() -> CGFloat)?
    var onDragWidthChanged: ((CGFloat) -> Void)?
    var onDragEnded: (() -> Void)?
    var onDoubleClickReset: (() -> Void)?
    var deltaMultiplier: CGFloat

    private let indicator = NSView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isDragging = false
    private var dragStartWindowX: CGFloat = 0
    private var dragStartWidth: CGFloat = TranscriptDrawerView.preferredWidth

    init(deltaMultiplier: CGFloat = -1) {
        self.deltaMultiplier = deltaMultiplier
        super.init(frame: .zero)
        setup()
    }

    override init(frame frameRect: NSRect) {
        self.deltaMultiplier = -1
        super.init(frame: frameRect)
        setup()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        indicator.wantsLayer = true
        indicator.layer?.cornerRadius = Self.indicatorWidth / 2
        indicator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(indicator)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.hitWidth),
            indicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            indicator.topAnchor.constraint(equalTo: topAnchor),
            indicator.bottomAnchor.constraint(equalTo: bottomAnchor),
            indicator.widthAnchor.constraint(equalToConstant: Self.indicatorWidth),
        ])

        updateIndicatorColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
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
        updateIndicatorColor()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateIndicatorColor()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClickReset?()
            return
        }
        isDragging = true
        dragStartWindowX = event.locationInWindow.x
        dragStartWidth = onDragBegan?() ?? TranscriptDrawerView.preferredWidth
        updateIndicatorColor()
        NSCursor.resizeLeftRight.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        // Use window coordinates so moving the handle doesn't feed back into deltaX.
        let deltaX = event.locationInWindow.x - dragStartWindowX
        onDragWidthChanged?(dragStartWidth + deltaX * deltaMultiplier)
        NSCursor.resizeLeftRight.set()
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        updateIndicatorColor()
        window?.invalidateCursorRects(for: self)
        onDragEnded?()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateIndicatorColor()
    }

    private func updateIndicatorColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isDragging {
                indicator.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
            } else if isHovered {
                indicator.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
            } else {
                indicator.layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate, NSTextFieldDelegate, NSPopoverDelegate, NSMenuItemValidation {
    private static let defaultSidebarWidth: CGFloat = SpacesSidebarView.preferredWidth
    private static let minSidebarWidth: CGFloat = SpacesSidebarView.minWidth
    private static let maxSidebarWidth: CGFloat = SpacesSidebarView.maxWidth
    private static let defaultDrawerWidth: CGFloat = TranscriptDrawerView.preferredWidth
    private static let minDrawerWidth: CGFloat = TranscriptDrawerView.minWidth
    private static let maxDrawerWidth: CGFloat = TranscriptDrawerView.maxWidth
    private static let defaultSummaryWidth: CGFloat = SummaryInspectorView.preferredWidth
    private static let minSummaryWidth: CGFloat = SummaryInspectorView.minWidth
    private static let maxSummaryWidth: CGFloat = SummaryInspectorView.maxWidth
    private static let minCanvasWidth: CGFloat = MainWindowLayout.minNotesWidth
    private static let minWindowHeight: CGFloat = 540
    private static let defaultCanvasWidth: CGFloat = MainWindowLayout.defaultNotesWidth
    private static let defaultWindowHeight: CGFloat = 740
    private static let showSidebarDefaultsKey = "showSpacesSidebar"
    private static let sidebarWidthDefaultsKey = "spacesSidebarWidth"
    private static let drawerWidthDefaultsKey = "mainTranscriptDrawerWidth"
    private static let summaryWidthDefaultsKey = "mainSummaryInspectorWidth"
    private static let paneModeDefaultsKey = "mainWindowPaneMode"

    let libraryStore = LectureLibraryStore()
    var selectedLectureID: String?
    private var lectureSelection = LectureSidebarSelection()
    private var preservingSidebarMultiSelection = false
    private var draftSpaceID: String?
    private var activeFilter: SpaceFilter = .all
    private var sidebarSearchQuery: String = ""

    private var window: NSWindow!
    private var canvasPane: SolidThemedView!
    private var sidebarToggleButton: TitlebarIconButton!
    private var titlebarSearchButton: TitlebarIconButton!
    private var titlebarNewLectureButton: TitlebarAccentButton!
    private var searchBoardView: LectureSearchBoardView!
    private var spacesSidebarView: SpacesSidebarView!
    private var sidebarResizeHandle: DrawerResizeHandleView!
    private var sidebarWidthConstraint: NSLayoutConstraint!
    private var currentSidebarWidth: CGFloat = SpacesSidebarView.preferredWidth
    private var isSidebarOpen = true

    private var miniPillButton: TitlebarIconButton!
    private var summaryInspectorButton: TitlebarIconButton!
    private var exportButton: TitlebarIconButton!
    private var engineButton: TitlebarIconButton!
    private var paneModeSwitch: PaneModeSwitch!
    private var paneMode: MainWindowLayout.PaneMode = MainWindowLayout.defaultPaneMode
    private var exportSheetController: LectureExportSheetController?
    private var setupGuideSheetController: SetupGuideSheetController?
    var transcriptDrawerView: TranscriptDrawerView!
    private var drawerResizeHandle: DrawerResizeHandleView!
    private var drawerWidthConstraint: NSLayoutConstraint!
    private var canvasCollapsedWidthConstraint: NSLayoutConstraint!
    private var transcriptLeadingToCanvasConstraint: NSLayoutConstraint!
    private var transcriptLeadingToSidebarConstraint: NSLayoutConstraint!
    private var currentDrawerWidth: CGFloat = TranscriptDrawerView.preferredWidth
    private var isDrawerOpen = true
    private var bottomPillCenterXConstraint: NSLayoutConstraint!
    private var bottomPillLeadingConstraint: NSLayoutConstraint!
    private var bottomPillTrailingConstraint: NSLayoutConstraint!
    private var summaryInspectorView: SummaryInspectorView!
    private var summaryResizeHandle: DrawerResizeHandleView!
    private var summaryWidthConstraint: NSLayoutConstraint!
    private var currentSummaryWidth: CGFloat = SummaryInspectorView.preferredWidth
    private var isSummaryOpen = false

    var noteTitleField: NSTextField!
    private var spacePopup: NSPopUpButton!
    private var languagePopup: NSPopUpButton!
    private var modelPopup: NSPopUpButton!
    private var templatePopup: NSPopUpButton!
    private var templates: [NoteTemplate] = []
    private var templatePopUpObserver: NSObjectProtocol?

    private var audioBarContainer: NSView!
    private var audioPlayerBar: LectureAudioPlayerBar!
    private var audioBarTopConstraint: NSLayoutConstraint!
    private var audioBarHeightConstraint: NSLayoutConstraint!

    private var editingToolbarContainer: NSView!
    private var editingToolbarView: MarkdownEditingToolbarView!
    private var editingToolbarTopConstraint: NSLayoutConstraint!
    private var editingToolbarHeightConstraint: NSLayoutConstraint!

    private var notesMetaRightStack: NSStackView!
    private var notesSavedLabel: NSTextField!
    private var copyNotesMarkdownButton: MetadataChipButton!
    private var toolbarModeButton: MetadataChipButton!
    private var notesModeToggleButton: NotesModeToggleButton!
    private var insertTimestampButton: MetadataChipButton!
    private var searchMatchBadge: NSTextField!
    private var activeSearchMatchQuery = ""
    private var notesMetaSpacingConstraint: NSLayoutConstraint!
    private var copyResetWorkItem: DispatchWorkItem?
    private var copyNotesResetWorkItem: DispatchWorkItem?

    private var notesScroll: NSScrollView!
    var notesView: ObsidianMarkdownNotesTextView!
    private var notesPlaceholderLabel: NSTextField!
    private var summaryView: NSTextView!
    private var summaryEmptyLabel: NSTextField!

    var bottomPillView: AdaptiveBottomPillView!
    private var enginePopoverController: EngineSettingsPopoverController!
    private var enginePopover: NSPopover!
    private var settingsWindowController: SettingsWindowController?
    let settings = AppSettings.shared
    private var languageChangeObserver: NSObjectProtocol?
    private var availableLanguageChoices: [SettingsLanguageChoice] = [
        SettingsLanguageChoice(title: "English", localeIdentifier: "en_US")
    ]
    private var appleSupportedLocales: Set<String> = []
    private let modelDownloader = ASRModelDownloader()
    private var modelDownloadStates: [String: ModelDownloadProgress] = [:]
    private var hotKeyConflicts = HotKeyConflictState(
        scratchpadConflict: false,
        pauseConflict: false,
        stopConflict: false
    )

    private var notesSaveWorkItem: DispatchWorkItem?
    private var liveNotesSaveWorkItem: DispatchWorkItem?
    private var titleSaveWorkItem: DispatchWorkItem?
    private var windowWidthBeforeSummaryOpen: CGFloat?
    private var windowOriginBeforeSummaryOpen: NSPoint?
    private var hasSavedScratchpadNotes = false
    private var isSyncingNotes = false
    private var isSyncingTitle = false
    private var notesBelongToCompletedSession = false
    private var autoPersistedDraftLectureID: String?
    private var pendingReplacedDraftID: String?

    // Active recording session state (isolated when browsing past lectures mid-recording).
    private var activeRecordingID: String?
    private var activeRecordingURL: URL?
    var activePipelineLectureID: String?
    private var userNavigatedAwayFromPendingRecording = false
    private var liveSpaceID: String?
    private var liveTitle: String = ""
    private var liveNotesBuffer: String = ""
    private var liveHasSavedNotes = false
    private(set) var liveTranscriptText: String = L10n.tr("transcript.placeholder.idle")

    var lastSavedNotePath: String?
    private var lastSummaryMarkdown: String = ""
    private var lastTranscriptText: String = L10n.tr("transcript.placeholder.idle")
    private(set) var currentStatusText: String = L10n.tr("status.ready")
    private(set) var currentElapsedText: String = "00:00"
    private var canPauseRecording: Bool = false
    private var canStopRecording: Bool = false
    private var isStoppingRecording = false
    private var lastServerEntries: [ServerEntryStatus] = []
    private var lastServerStatusMessage: String?

    private var elapsedTimer: Timer?
    private var recordingStartedAt: Date?
    // Pause / resume. Elapsed time counts only while not paused.
    var isPaused = false
    private var elapsedAccumulated: TimeInterval = 0
    private var elapsedSegmentStart: Date?
    // Visible clock stays at 00:00 until the speech model is ready.
    private(set) var displayElapsedAccumulated: TimeInterval = 0
    private(set) var displayElapsedSegmentStart: Date?

    var recorder: Process?
    var recorderInput: Pipe?
    private var recorderOutput = ""
    private var recorderLineBuffer = ""
    private let subprocessLock = NSLock()
    private var activeSubprocesses: [ObjectIdentifier: Process] = [:]
    private var smoothedAudioLevel: CGFloat = 0
    private var lastAudibleAudioAt: Date?
    private var silenceWarningActive = false
    private let audibleLevelThreshold: Double = 0.003

    // Live transcript state (updated while recording).
    private let liveQueue = DispatchQueue(label: "com.tony.lecturenotes.live-transcript")
    private let liveLogQueue = DispatchQueue(label: "com.tony.lecturenotes.live-log")
    var liveTimer: Timer?
    private var liveSession = 0
    private var liveAudioPath: String?
    private var liveConsumedSeconds = 0.0
    private var liveLastCheckedFileSize: UInt64 = 0
    private var livePieces: [String] = []
    private var liveTimedSegments: [TranscriptTimedSegment] = []
    private var wordAlignmentTask: Task<Void, Never>?
    private var wordAlignmentGeneration: Int = 0
    private var liveBusy = false
    var liveRecording = false
    var liveShowing = false
    var liveAwaitingModel = false
    private var liveStartedAt: Date?
    private var liveChunkSeconds = 6.0
    var livePCMPath: String?
    private var liveUsesNativeStream = false
    private var liveStreamFellBack = false
    private var liveStreamDidStart = false
    private var liveStreamFinishCompleted = false
    private var liveStreamFinishSession: Int?
    private var liveStreamFinishFooter: String?
    private var liveStreamFinishUpdateDrawer: Bool?
    private var liveCaption = LiveCaptionAssembler()
    private var liveStreamModel: ASRModelSpec?
    private var liveStreamLocaleID = ""
    private var liveStreamAppleLocale = ""
    private var liveSpeechSession: AppleLiveSpeechSession?
    private var liveRealtimeProcess: Process?
    private var liveRealtimeInput: Pipe?
    private var liveWarmupProcess: Process?
    private var liveRealtimeLineBuffer = ""
    private var liveLogPath: String { LectureNotesPaths.liveLogURL.path }
    var recordingURL: URL?
    var busy = false

    private var recorderPath: String { LectureNotesPaths.helperPath("lecture-recorder") }
    private var asrDispatcherPath: String { LectureNotesPaths.helperPath("asr-transcribe") }
    private var transcribePath: String { LectureNotesPaths.helperPath("transcribe-recording") }
    private var summarizePath: String { LectureNotesPaths.helperPath("summarize-transcript") }
    private var savePath: String { LectureNotesPaths.helperPath("save-lecture-note") }
    private var manageServersPath: String { LectureNotesPaths.helperPath("manage-asr-servers") }
    private var legacyManageServersPath: String { LectureNotesPaths.helperPath("manage-llama-servers") }
    private let openTemplatesFolderSentinel = "__open_templates_folder__"
    private let manageLanguagesSentinel = "__manage_languages__"
    private let manageModelsSentinel = "__manage_models__"
    private let uncategorizedSpaceSentinel = "__uncategorized_space__"
    private let newSpaceSentinel = "__new_space__"
    private let defaultLocaleIdentifier = "en_US"

    private let globalHotKeys = GlobalHotKeyManager()
    private let backgroundNotifier = BackgroundNotifier()
    private var menuBarController: MenuBarController?
    private var floatingPill: FloatingPillController?

    private var serverPollTimer: Timer?
    private var serverCheckInFlight = false
    private var serverStopInFlight = false
    private var anyServerRunning = false
    private var lastServerActivityAt = Date()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = settings.appearance.nsAppearance
        NoteQuickOpen.refreshObsidianInstalledCache()
        syncNotifierSettings()
        libraryStore.loadAndReconcile()
        let defaults = UserDefaults.standard
        isSidebarOpen = defaults.object(forKey: Self.showSidebarDefaultsKey) == nil
            ? true
            : defaults.bool(forKey: Self.showSidebarDefaultsKey)
        let savedSidebarWidth = defaults.double(forKey: Self.sidebarWidthDefaultsKey)
        if savedSidebarWidth > 0 {
            currentSidebarWidth = min(max(CGFloat(savedSidebarWidth), Self.minSidebarWidth), Self.maxSidebarWidth)
        } else {
            currentSidebarWidth = Self.defaultSidebarWidth
        }
        if let savedPaneMode = defaults.string(forKey: Self.paneModeDefaultsKey),
           let restoredMode = MainWindowLayout.PaneMode(rawValue: savedPaneMode) {
            paneMode = restoredMode
        } else {
            paneMode = MainWindowLayout.defaultPaneMode
        }
        isDrawerOpen = MainWindowLayout.showsTranscript(in: paneMode)
        isSummaryOpen = settings.showSummaryInspectorByDefault
        let savedDrawerWidth = defaults.double(forKey: Self.drawerWidthDefaultsKey)
        if savedDrawerWidth > 0 {
            currentDrawerWidth = min(max(CGFloat(savedDrawerWidth), Self.minDrawerWidth), Self.maxDrawerWidth)
        } else {
            currentDrawerWidth = Self.defaultDrawerWidth
        }
        let drawerMigrationKey = "mainTranscriptDrawerWidthMigratedTo392"
        if !defaults.bool(forKey: drawerMigrationKey) {
            if currentDrawerWidth < Self.defaultDrawerWidth {
                currentDrawerWidth = Self.defaultDrawerWidth
            }
            defaults.set(Double(currentDrawerWidth), forKey: Self.drawerWidthDefaultsKey)
            defaults.set(true, forKey: drawerMigrationKey)
        }
        let savedSummaryWidth = defaults.double(forKey: Self.summaryWidthDefaultsKey)
        if savedSummaryWidth > 0 {
            currentSummaryWidth = min(max(CGFloat(savedSummaryWidth), Self.minSummaryWidth), Self.maxSummaryWidth)
        } else {
            currentSummaryWidth = Self.defaultSummaryWidth
        }
        let initialWidth = (isSidebarOpen ? currentSidebarWidth : 0)
            + (MainWindowLayout.showsNotes(in: paneMode) ? Self.defaultCanvasWidth : 0)
            + (MainWindowLayout.showsTranscript(in: paneMode) ? currentDrawerWidth : 0)
            + (isSummaryOpen ? currentSummaryWidth : 0)
        let rect = NSRect(x: 0, y: 0, width: initialWidth, height: Self.defaultWindowHeight)

        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Wondernotes"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(
            width: MainWindowLayout.minWindowWidth(
                sidebarOpen: isSidebarOpen,
                minSidebarWidth: Self.minSidebarWidth,
                summaryOpen: isSummaryOpen,
                paneMode: paneMode
            ),
            height: Self.minWindowHeight
        )
        window.delegate = self
        window.center()

        let rootView = SolidThemedView(color: MainWindowTheme.bgCanvas)
        rootView.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = rootView

        // Unified 44pt Titlebar
        let titlebar = MainWindowDraggableHeaderView()
        titlebar.translatesAutoresizingMaskIntoConstraints = false
        rootView.addSubview(titlebar)

        let titlebarDivider = SolidThemedView(color: MainWindowTheme.borderSubtle)
        titlebarDivider.translatesAutoresizingMaskIntoConstraints = false
        titlebar.addSubview(titlebarDivider)

        sidebarToggleButton = TitlebarIconButton(
            symbol: "sidebar.left",
            toolTip: L10n.tr("toolbar.sidebar"),
            target: self,
            action: #selector(toggleSpacesSidebar)
        )
        sidebarToggleButton.isActiveHighlight = isSidebarOpen
        titlebar.addSubview(sidebarToggleButton)

        titlebarSearchButton = TitlebarIconButton(
            symbol: "magnifyingglass",
            toolTip: L10n.tr("toolbar.search"),
            target: self,
            action: #selector(findInSpacesAction)
        )
        titlebarSearchButton.setAccessibilityLabel(L10n.tr("search.accessibility"))
        titlebar.addSubview(titlebarSearchButton)

        titlebarNewLectureButton = TitlebarAccentButton(
            symbol: "plus",
            accessibilityDescription: L10n.tr("menu.file.new_lecture"),
            toolTip: L10n.tr("toolbar.new_lecture"),
            target: self,
            action: #selector(newLectureAction)
        )
        titlebar.addSubview(titlebarNewLectureButton)

        miniPillButton = TitlebarIconButton(
            symbol: "pip",
            toolTip: L10n.tr("toolbar.mini_pill"),
            target: self,
            action: #selector(toggleFloatingPill)
        )
        summaryInspectorButton = TitlebarIconButton(
            symbol: "doc.text",
            toolTip: L10n.tr("summary.title"),
            target: self,
            action: #selector(toggleSummaryInspector)
        )
        summaryInspectorButton.isActiveHighlight = isSummaryOpen
        summaryInspectorButton.setAccessibilityLabel(L10n.tr("summary.title"))

        exportButton = TitlebarIconButton(
            symbol: "square.and.arrow.up",
            toolTip: L10n.tr("toolbar.export"),
            target: self,
            action: #selector(exportCurrentLectureAction)
        )

        engineButton = TitlebarIconButton(
            symbol: "cpu",
            toolTip: L10n.tr("settings.section.engines"),
            target: self,
            action: #selector(toggleEnginePopover)
        )

        let titlebarActions = NSStackView(views: [miniPillButton, summaryInspectorButton, exportButton, engineButton])
        titlebarActions.orientation = .horizontal
        titlebarActions.alignment = .centerY
        titlebarActions.spacing = 4
        titlebarActions.translatesAutoresizingMaskIntoConstraints = false
        titlebar.addSubview(titlebarActions)

        paneModeSwitch = PaneModeSwitch(mode: paneMode)
        paneModeSwitch.onChange = { [weak self] mode in
            self?.setPaneMode(mode)
        }
        titlebar.addSubview(paneModeSwitch)

        // Main horizontal body container: Spaces Sidebar + My notes + Live transcript + optional Summary inspector
        spacesSidebarView = SpacesSidebarView(actions: SpacesSidebarActions(
            onSelectFilter: { [weak self] filter in self?.selectSpaceFilter(filter) },
            onSearchChanged: { [weak self] query in self?.handleSidebarSearchChanged(query) },
            onNewLecture: { [weak self] in self?.newLectureAction() },
            onCreateSpace: { [weak self] in self?.presentCreateSpaceAlert(assignToCurrentLecture: false) },
            onRenameSpace: { [weak self] spaceID in self?.presentRenameSpaceAlert(spaceID: spaceID) },
            onChangeSpaceColor: { [weak self] spaceID, color in self?.changeSpaceColor(spaceID: spaceID, color: color) },
            onDeleteSpace: { [weak self] spaceID in self?.presentDeleteSpaceAlert(spaceID: spaceID) },
            onSelectLecture: { [weak self] lectureID, modifiers in self?.handleSidebarLectureClick(id: lectureID, modifiers: modifiers) },
            onSelectLiveLecture: { [weak self] in self?.jumpToLiveRecording() },
            onAssignLectureToSpace: { [weak self] lectureID, spaceID in self?.assignLecture(id: lectureID, toSpaceID: spaceID) },
            onAssignLecturesToSpace: { [weak self] lectureIDs, spaceID in self?.assignLectures(ids: lectureIDs, toSpaceID: spaceID) },
            onRenameLecture: { [weak self] lectureID in self?.presentRenameLectureAlert(lectureID: lectureID) },
            onRevealLectureAudio: { [weak self] lectureID in self?.revealLectureAudio(lectureID: lectureID) },
            onExportLecture: { [weak self] lectureID in self?.presentExportSheet(forLectureID: lectureID) },
            onTrashLecture: { [weak self] lectureID in self?.presentTrashLectureAlert(lectureID: lectureID) },
            onTrashLectures: { [weak self] lectureIDs in self?.presentTrashLecturesAlert(lectureIDs: lectureIDs) },
            onOpenSettings: { [weak self] in self?.openSettingsAction() }
        ))
        spacesSidebarView.isHidden = !isSidebarOpen
        rootView.addSubview(spacesSidebarView)

        canvasPane = SolidThemedView(color: MainWindowTheme.bgCanvas)
        canvasPane.translatesAutoresizingMaskIntoConstraints = false
        canvasPane.clipsToBounds = true
        rootView.addSubview(canvasPane)

        sidebarResizeHandle = DrawerResizeHandleView(deltaMultiplier: 1)
        sidebarResizeHandle.isHidden = !isSidebarOpen
        sidebarResizeHandle.onDragBegan = { [weak self] in
            guard let self else { return Self.defaultSidebarWidth }
            return self.sidebarWidthConstraint.constant
        }
        sidebarResizeHandle.onDragWidthChanged = { [weak self] proposed in
            self?.applySidebarWidth(proposed, persist: false)
        }
        sidebarResizeHandle.onDragEnded = { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(Double(self.currentSidebarWidth), forKey: Self.sidebarWidthDefaultsKey)
        }
        sidebarResizeHandle.onDoubleClickReset = { [weak self] in
            self?.applySidebarWidth(Self.defaultSidebarWidth, persist: true)
        }
        rootView.addSubview(sidebarResizeHandle)

        sidebarWidthConstraint = spacesSidebarView.widthAnchor.constraint(
            equalToConstant: isSidebarOpen ? currentSidebarWidth : 0
        )

        transcriptDrawerView = TranscriptDrawerView()
        transcriptDrawerView.translatesAutoresizingMaskIntoConstraints = false
        transcriptDrawerView.isHidden = false
        transcriptDrawerView.onSeekToTime = { [weak self] seconds in
            self?.seekAudio(to: seconds)
        }
        rootView.addSubview(transcriptDrawerView)

        drawerResizeHandle = DrawerResizeHandleView(deltaMultiplier: -1)
        drawerResizeHandle.isHidden = false
        drawerResizeHandle.onDragBegan = { [weak self] in
            guard let self else { return Self.defaultDrawerWidth }
            return self.drawerWidthConstraint.constant
        }
        drawerResizeHandle.onDragWidthChanged = { [weak self] proposed in
            self?.applyDrawerWidth(proposed, persist: false)
        }
        drawerResizeHandle.onDragEnded = { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(Double(self.currentDrawerWidth), forKey: Self.drawerWidthDefaultsKey)
        }
        drawerResizeHandle.onDoubleClickReset = { [weak self] in
            self?.applyDrawerWidth(Self.defaultDrawerWidth, persist: true)
        }
        rootView.addSubview(drawerResizeHandle)

        drawerWidthConstraint = transcriptDrawerView.widthAnchor.constraint(
            equalToConstant: currentDrawerWidth
        )
        canvasCollapsedWidthConstraint = canvasPane.widthAnchor.constraint(equalToConstant: 0)
        canvasCollapsedWidthConstraint.isActive = false
        transcriptLeadingToCanvasConstraint = transcriptDrawerView.leadingAnchor.constraint(equalTo: canvasPane.trailingAnchor)
        transcriptLeadingToSidebarConstraint = transcriptDrawerView.leadingAnchor.constraint(equalTo: spacesSidebarView.trailingAnchor)
        transcriptLeadingToSidebarConstraint.isActive = false

        summaryInspectorView = SummaryInspectorView()
        summaryInspectorView.translatesAutoresizingMaskIntoConstraints = false
        summaryInspectorView.isHidden = !isSummaryOpen
        summaryInspectorView.onClose = { [weak self] in
            self?.setSummaryInspectorOpen(false, animated: true)
        }
        summaryInspectorView.onCopyMarkdown = { [weak self] in self?.copySummaryMarkdown() }
        summaryInspectorView.onOpenNote = { [weak self] in self?.openLastNote() }
        summaryInspectorView.onExportPDF = { [weak self] in self?.exportCurrentLectureAsPDF() }
        summaryInspectorView.onExportWord = { [weak self] in self?.exportCurrentLectureAsWord() }
        summaryInspectorView.onOpenObsidian = { [weak self] in self?.openLastNoteInObsidian() }
        summaryInspectorView.onRevealFinder = { [weak self] in self?.revealLastNoteInFinder() }
        rootView.addSubview(summaryInspectorView)

        summaryResizeHandle = DrawerResizeHandleView(deltaMultiplier: -1)
        summaryResizeHandle.isHidden = !isSummaryOpen
        summaryResizeHandle.onDragBegan = { [weak self] in
            guard let self else { return Self.defaultSummaryWidth }
            return self.summaryWidthConstraint.constant
        }
        summaryResizeHandle.onDragWidthChanged = { [weak self] proposed in
            self?.applySummaryWidth(proposed, persist: false)
        }
        summaryResizeHandle.onDragEnded = { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(Double(self.currentSummaryWidth), forKey: Self.summaryWidthDefaultsKey)
        }
        summaryResizeHandle.onDoubleClickReset = { [weak self] in
            self?.applySummaryWidth(Self.defaultSummaryWidth, persist: true)
        }
        rootView.addSubview(summaryResizeHandle)

        summaryWidthConstraint = summaryInspectorView.widthAnchor.constraint(
            equalToConstant: isSummaryOpen ? currentSummaryWidth : 0
        )

        searchBoardView = LectureSearchBoardView()
        searchBoardView.onQueryChanged = { [weak self] query in
            self?.handleSidebarSearchChanged(query)
        }
        searchBoardView.onSelectLecture = { [weak self] lectureID in
            self?.selectLectureFromSearchBoard(lectureID)
        }
        searchBoardView.onDismiss = { [weak self] in
            self?.refreshTitlebarSearchHighlight()
        }
        rootView.addSubview(searchBoardView)

        // Document Header inside Canvas Pane
        noteTitleField = NSTextField(string: "")
        noteTitleField.placeholderString = L10n.tr("notes.untitled_lecture")
        noteTitleField.font = .systemFont(ofSize: 24, weight: .bold)
        noteTitleField.textColor = .labelColor
        noteTitleField.isBordered = false
        noteTitleField.drawsBackground = false
        noteTitleField.focusRingType = .none
        noteTitleField.isEditable = true
        noteTitleField.isSelectable = true
        noteTitleField.isEnabled = true
        noteTitleField.usesSingleLineMode = true
        noteTitleField.cell?.isScrollable = true
        noteTitleField.cell?.wraps = false
        noteTitleField.toolTip = L10n.tr("notes.title_tooltip")
        noteTitleField.delegate = self
        noteTitleField.setContentHuggingPriority(.required, for: .vertical)
        noteTitleField.setContentCompressionResistancePriority(.required, for: .vertical)
        noteTitleField.translatesAutoresizingMaskIntoConstraints = false
        canvasPane.addSubview(noteTitleField)

        // Metadata Row
        spacePopup = makeChipPopUp(toolTip: L10n.tr("notes.meta.space"), action: #selector(spacePopupChanged))

        languagePopup = makeChipPopUp(toolTip: L10n.tr("notes.meta.language"), action: #selector(languageChanged))
        languagePopup.removeAllItems()
        languagePopup.addItem(withTitle: "English")
        languagePopup.lastItem?.representedObject = defaultLocaleIdentifier
        languagePopup.selectItem(at: 0)

        modelPopup = makeChipPopUp(toolTip: L10n.tr("notes.meta.model"), action: #selector(modelChanged))

        templatePopup = makeChipPopUp(toolTip: L10n.tr("notes.meta.template_tooltip"), action: #selector(templateChanged))

        searchMatchBadge = NSTextField(labelWithString: "")
        searchMatchBadge.font = .systemFont(ofSize: 11, weight: .medium)
        searchMatchBadge.textColor = .labelColor
        searchMatchBadge.drawsBackground = true
        searchMatchBadge.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.35)
        searchMatchBadge.isBezeled = false
        searchMatchBadge.isHidden = true
        searchMatchBadge.setContentHuggingPriority(.required, for: .horizontal)
        searchMatchBadge.wantsLayer = true
        searchMatchBadge.layer?.cornerRadius = 6
        searchMatchBadge.layer?.masksToBounds = true

        transcriptDrawerView.installEngineControls(languagePopup: languagePopup, modelPopup: modelPopup)
        transcriptDrawerView.onConfirmRetranscribe = { [weak self] in
            self?.retranscribeCurrentLecture()
        }

        var metaLeftViews: [NSView] = []
        if MainWindowLayout.notesHeaderShowsSpacePopup {
            metaLeftViews.append(spacePopup)
        }
        if MainWindowLayout.notesHeaderShowsLanguagePopup {
            metaLeftViews.append(languagePopup)
        }
        if MainWindowLayout.notesHeaderShowsModelPopup {
            metaLeftViews.append(modelPopup)
        }
        if MainWindowLayout.notesHeaderShowsTemplatePopup {
            metaLeftViews.append(templatePopup)
        }
        metaLeftViews.append(searchMatchBadge)
        let metaLeft = NSStackView(views: metaLeftViews)
        metaLeft.orientation = .horizontal
        metaLeft.alignment = .centerY
        metaLeft.spacing = 8
        metaLeft.translatesAutoresizingMaskIntoConstraints = false

        notesSavedLabel = NSTextField(labelWithString: "")
        notesSavedLabel.font = .systemFont(ofSize: 11, weight: .medium)
        notesSavedLabel.textColor = .tertiaryLabelColor
        notesSavedLabel.setContentHuggingPriority(.required, for: .horizontal)
        notesSavedLabel.isHidden = true

        copyNotesMarkdownButton = MetadataChipButton(title: L10n.tr("summary.copy_md"), symbol: "doc.on.doc", target: self, action: #selector(copyNotesMarkdown))
        copyNotesMarkdownButton.toolTip = L10n.tr("notes.copy_markdown_tooltip")
        copyNotesMarkdownButton.isEnabled = false
        copyNotesMarkdownButton.isHidden = !MainWindowLayout.notesHeaderShowsCopyMarkdownChip

        toolbarModeButton = MetadataChipButton(title: L10n.tr("notes.toolbar"), symbol: "slider.horizontal.3", target: self, action: #selector(showToolbarModeMenuFromHeader(_:)))
        toolbarModeButton.toolTip = L10n.tr("notes.toolbar_tooltip")
        toolbarModeButton.isHidden = !MainWindowLayout.notesHeaderShowsToolbarChip

        notesModeToggleButton = NotesModeToggleButton(target: self, action: #selector(toggleNotesEditingMode))
        notesModeToggleButton.isHidden = !MainWindowLayout.notesHeaderShowsLiveSourceChip

        insertTimestampButton = MetadataChipButton(title: "⌘T", symbol: "clock", target: self, action: #selector(insertTimestamp))
        insertTimestampButton.toolTip = L10n.tr("notes.insert_timestamp_tooltip")
        insertTimestampButton.isEnabled = false
        insertTimestampButton.isHidden = true

        notesMetaRightStack = NSStackView(views: [notesSavedLabel, insertTimestampButton])
        notesMetaRightStack.orientation = .horizontal
        notesMetaRightStack.alignment = .centerY
        notesMetaRightStack.spacing = 8
        notesMetaRightStack.translatesAutoresizingMaskIntoConstraints = false

        summaryInspectorView.copyMarkdownButton.toolTip = L10n.tr("common.copy")
        summaryInspectorView.openNoteButton.toolTip = L10n.tr("summary.open_note")
        summaryInspectorView.exportPDFButton.toolTip = L10n.tr("export.format.pdf")
        summaryInspectorView.exportWordButton.toolTip = L10n.tr("export.format.word")
        summaryInspectorView.openObsidianButton.toolTip = "Obsidian"
        summaryInspectorView.revealFinderButton.toolTip = L10n.tr("common.finder")
        summaryInspectorView.closeButton.toolTip = L10n.tr("common.close")
        summaryInspectorView.setNoteActionsEnabled(false, obsidianInstalled: NoteQuickOpen.isObsidianInstalled)

        let metaRow = NSView()
        metaRow.translatesAutoresizingMaskIntoConstraints = false
        metaRow.addSubview(metaLeft)
        metaRow.addSubview(notesMetaRightStack)
        canvasPane.addSubview(metaRow)

        // Clipping wrapper avoids fighting LectureAudioPlayerBar's internal required 40pt height when collapsed.
        audioBarContainer = NSView()
        audioBarContainer.translatesAutoresizingMaskIntoConstraints = false
        audioBarContainer.wantsLayer = true
        audioBarContainer.layer?.masksToBounds = true
        audioBarContainer.isHidden = true
        canvasPane.addSubview(audioBarContainer)

        audioPlayerBar = LectureAudioPlayerBar()
        audioPlayerBar.translatesAutoresizingMaskIntoConstraints = false
        audioPlayerBar.onPlaybackError = { [weak self] message in
            guard let self else { return }
            self.appendLiveLog("audio playback error: \(message)")
            if self.recorder == nil && !self.busy {
                self.setStatus("Audio playback error.")
            }
        }
        audioPlayerBar.onPlaybackProgress = { [weak self] currentTime, duration, isPlaying in
            guard let self else { return }
            guard !(self.recorder != nil && self.isViewingActiveRecording) else { return }
            self.transcriptDrawerView.updatePlaybackPosition(
                currentTime: currentTime,
                duration: duration,
                isPlaying: isPlaying
            )
        }
        audioBarContainer.addSubview(audioPlayerBar)

        let docDivider = SolidThemedView(color: MainWindowTheme.borderSubtle)
        docDivider.translatesAutoresizingMaskIntoConstraints = false
        canvasPane.addSubview(docDivider)

        // Clipping wrapper keeps the 34pt editing toolbar collapsible when in Following or Hidden mode.
        editingToolbarContainer = NSView()
        editingToolbarContainer.translatesAutoresizingMaskIntoConstraints = false
        editingToolbarContainer.wantsLayer = true
        editingToolbarContainer.layer?.masksToBounds = true
        canvasPane.addSubview(editingToolbarContainer)

        editingToolbarView = MarkdownEditingToolbarView(actions: MarkdownEditingToolbarActions(
            onUndo: { [weak self] in self?.notesView.undoEdit() },
            onRedo: { [weak self] in self?.notesView.redoEdit() },
            onSetHeading: { [weak self] level in self?.notesView.setHeadingLevel(level) },
            onToggleBold: { [weak self] in self?.notesView.toggleBold() },
            onToggleItalic: { [weak self] in self?.notesView.toggleItalic() },
            onToggleStrikethrough: { [weak self] in self?.notesView.toggleStrikethrough() },
            onToggleInlineCode: { [weak self] in self?.notesView.toggleInlineCode() },
            onApplyHighlight: { [weak self] color in self?.notesView.applyHighlight(color) },
            onToggleBullet: { [weak self] in self?.notesView.toggleBulletList() },
            onToggleOrdered: { [weak self] in self?.notesView.toggleOrderedList() },
            onToggleChecklist: { [weak self] in self?.notesView.toggleChecklist() },
            onOutdent: { [weak self] in self?.notesView.outdentSelection() },
            onIndent: { [weak self] in self?.notesView.indentSelection() },
            onToggleBlockquote: { [weak self] in self?.notesView.toggleBlockquote() },
            onInsertCallout: { [weak self] type in self?.notesView.insertCallout(type: type) },
            onInsertLink: { [weak self] in self?.notesView.insertLinkAction() },
            onInsertSnippet: { [weak self] snippet in self?.notesView.insertBlockSnippetAction(snippet) },
            onInsertWikilink: { [weak self] in self?.notesView.insertWikilinkTrigger() },
            onInsertTimestamp: { [weak self] in self?.insertTimestamp() },
            onChangeToolbarMode: { [weak self] mode in self?.setEditingToolbarMode(mode) },
            onOpenToolbarSettings: { [weak self] in self?.openSettings(section: .editingToolbar) }
        ))
        editingToolbarContainer.addSubview(editingToolbarView)

        // Notes Editor ScrollView
        notesScroll = FocusForwardingScrollView()
        notesScroll.translatesAutoresizingMaskIntoConstraints = false
        notesScroll.hasVerticalScroller = true
        notesScroll.hasHorizontalScroller = false
        notesScroll.autohidesScrollers = true
        notesScroll.borderType = .noBorder
        notesScroll.drawsBackground = false

        notesView = ObsidianMarkdownNotesTextView()
        notesView.onTimestampSeek = { [weak self] seconds in
            self?.seekAudio(to: seconds)
        }
        notesView.onInsertTimestampRequested = { [weak self] in
            self?.insertTimestamp()
        }
        notesView.wikilinkSuggestionsProvider = { [weak self] in
            guard let self else { return [] }
            return self.libraryStore.lectures.map(\.displayTitle)
        }
        notesView.onOpenWikilink = { [weak self] target in
            guard let self else { return }
            let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
            let noteName = trimmedTarget
                .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            guard !noteName.isEmpty else { return }
            if let match = self.libraryStore.lectures.first(where: { lecture in
                let rawTitle = lecture.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let shownTitle = lecture.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                return rawTitle.compare(noteName, options: .caseInsensitive) == .orderedSame
                    || shownTitle.compare(noteName, options: .caseInsensitive) == .orderedSame
            }) {
                self.selectLecture(id: match.id)
                return
            }
            guard !noteName.hasPrefix("/"),
                  !noteName.split(separator: "/").contains("..") else {
                self.setStatus("Invalid wikilink target: [[\(noteName)]].")
                return
            }
            var components = URLComponents()
            components.scheme = "obsidian"
            components.host = "open"
            components.queryItems = [URLQueryItem(name: "file", value: noteName)]
            if NoteQuickOpen.isObsidianInstalled, let url = components.url {
                NSWorkspace.shared.open(url)
            } else {
                self.setStatus("No matching lecture for [[\(noteName)]].")
            }
        }
        notesView.onCopyNotesMarkdown = { [weak self] in
            self?.copyNotesMarkdown()
        }
        notesView.onSearchTag = { [weak self] tag in
            guard let self else { return }
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let query = trimmed.hasPrefix("#") ? trimmed : "#\(trimmed)"
            if !self.isSidebarOpen {
                self.setSpacesSidebarOpen(true, animated: false)
            }
            self.handleSidebarSearchChanged(query)
            self.presentSearchBoard()
        }
        notesView.onEditingModeChanged = { [weak self] mode in
            self?.updateNotesModeButton(mode)
        }
        notesView.onSelectionFormatStateChanged = { [weak self] state, canUndo, canRedo in
            self?.editingToolbarView?.updateActiveState(state, canUndo: canUndo, canRedo: canRedo)
        }
        notesView.onToolbarModeChangeRequested = { [weak self] mode in
            self?.setEditingToolbarMode(mode)
        }
        updateNotesModeButton(notesView.currentEditingMode)
        notesView.isEditable = true
        notesView.isSelectable = true
        notesView.isRichText = false
        notesView.isAutomaticQuoteSubstitutionEnabled = false
        notesView.isAutomaticDashSubstitutionEnabled = false
        notesView.drawsBackground = false
        notesView.font = .systemFont(ofSize: 14)
        notesView.textColor = .labelColor
        notesView.insertionPointColor = .controlAccentColor
        notesView.textContainerInset = NSSize(width: 0, height: 14)
        notesView.textContainer?.lineFragmentPadding = 0
        notesView.textContainer?.widthTracksTextView = true
        notesView.isVerticallyResizable = true
        notesView.isHorizontallyResizable = false
        notesView.autoresizingMask = [.width]
        let notesParagraph = NSMutableParagraphStyle()
        notesParagraph.lineHeightMultiple = 1.45
        notesView.defaultParagraphStyle = notesParagraph
        notesView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: notesParagraph,
        ]
        notesView.delegate = self
        notesScroll.documentView = notesView
        notesScroll.documentCursor = nil
        notesScroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 96, right: 0)
        canvasPane.addSubview(notesScroll)

        notesPlaceholderLabel = PassThroughLabel(
            wrappingLabelWithString: L10n.tr("notes.placeholder")
        )
        notesPlaceholderLabel.font = .systemFont(ofSize: 14)
        notesPlaceholderLabel.textColor = .tertiaryLabelColor
        notesPlaceholderLabel.isSelectable = false
        notesPlaceholderLabel.translatesAutoresizingMaskIntoConstraints = false
        canvasPane.addSubview(notesPlaceholderLabel)

        summaryView = summaryInspectorView.summaryTextView
        summaryView.delegate = self
        summaryView.linkTextAttributes = MarkdownSummaryRenderer.timestampLinkAttributes
        summaryEmptyLabel = summaryInspectorView.emptyLabel

        // Bottom Fade & Adaptive Liquid Glass Bottom Pill
        let bottomFade = BottomFadeGradientView(frame: .zero)
        bottomFade.translatesAutoresizingMaskIntoConstraints = false
        canvasPane.addSubview(bottomFade)

        bottomPillView = AdaptiveBottomPillView(actions: MainWindowPillActions(
            onStartRecording: { [weak self] in self?.startRecording() },
            onTogglePause: { [weak self] in self?.togglePause() },
            onStopRecording: { [weak self] in self?.stopRecording() },
            onMakeNote: { [weak self] in self?.makeNote() },
            onSelectTemplate: { [weak self] id in self?.selectTemplate(id: id) },
            onSelectTemplateAndRegenerate: { [weak self] id in self?.selectTemplateAndRegenerate(id: id) },
            onOpenTemplatesFolder: { [weak self] in self?.openTemplatesFolder() },
            onOpenNote: { [weak self] in self?.openLastNote() },
            onExportPDF: { [weak self] in self?.exportCurrentLectureAsPDF() },
            onExportWord: { [weak self] in self?.exportCurrentLectureAsWord() },
            onOpenInObsidian: { [weak self] in self?.openLastNoteInObsidian() },
            onRevealInFinder: { [weak self] in self?.revealLastNoteInFinder() }
        ))
        bottomPillView.onWillOpenTemplateMenu = { [weak self] in
            self?.reloadTemplates()
        }
        rootView.addSubview(bottomPillView)

        // Engine Popover
        enginePopoverController = EngineSettingsPopoverController(actions: EnginePopoverActions(
            onStopServers: { [weak self] in self?.stopServersClicked() },
            onStopOnQuitChanged: { [weak self] enabled in self?.setStopServersOnQuit(enabled) },
            onOpenSettings: { [weak self] in
                self?.enginePopover.performClose(nil)
                self?.openSettingsAction()
            }
        ))
        enginePopover = NSPopover()
        enginePopover.behavior = .transient
        enginePopover.contentViewController = enginePopoverController
        enginePopover.delegate = self

        // Constraints
        bottomPillCenterXConstraint = bottomPillView.centerXAnchor.constraint(equalTo: canvasPane.centerXAnchor)
        bottomPillCenterXConstraint.priority = .defaultHigh
        bottomPillLeadingConstraint = bottomPillView.leadingAnchor.constraint(greaterThanOrEqualTo: canvasPane.leadingAnchor, constant: 16)
        bottomPillTrailingConstraint = bottomPillView.trailingAnchor.constraint(lessThanOrEqualTo: canvasPane.trailingAnchor, constant: -16)

        notesMetaSpacingConstraint = notesMetaRightStack.leadingAnchor.constraint(greaterThanOrEqualTo: metaLeft.trailingAnchor, constant: 12)

        audioBarTopConstraint = audioBarContainer.topAnchor.constraint(equalTo: metaRow.bottomAnchor, constant: 0)
        audioBarHeightConstraint = audioBarContainer.heightAnchor.constraint(equalToConstant: 0)

        editingToolbarTopConstraint = editingToolbarContainer.topAnchor.constraint(equalTo: docDivider.bottomAnchor, constant: 0)
        editingToolbarHeightConstraint = editingToolbarContainer.heightAnchor.constraint(equalToConstant: 0)

        // Use priority 999 on canvas internal trailing constraints so collapsing canvasPane to 0pt in .transcript mode never conflicts.
        let canvasCollapseSafe = NSLayoutConstraint.Priority(999)
        let noteTitleTrailing = noteTitleField.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        noteTitleTrailing.priority = canvasCollapseSafe
        let metaRowTrailing = metaRow.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        metaRowTrailing.priority = canvasCollapseSafe
        let audioBarTrailing = audioBarContainer.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        audioBarTrailing.priority = canvasCollapseSafe
        let docDividerTrailing = docDivider.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        docDividerTrailing.priority = canvasCollapseSafe
        let editingToolbarTrailing = editingToolbarContainer.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        editingToolbarTrailing.priority = canvasCollapseSafe
        let notesScrollTrailing = notesScroll.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -32)
        notesScrollTrailing.priority = canvasCollapseSafe
        let notesPlaceholderTrailing = notesPlaceholderLabel.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor, constant: -48)
        notesPlaceholderTrailing.priority = canvasCollapseSafe
        let bottomFadeTrailing = bottomFade.trailingAnchor.constraint(equalTo: canvasPane.trailingAnchor)
        bottomFadeTrailing.priority = canvasCollapseSafe

        NSLayoutConstraint.activate([
            titlebar.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            titlebar.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            titlebar.topAnchor.constraint(equalTo: rootView.topAnchor),
            titlebar.heightAnchor.constraint(equalToConstant: 44),

            titlebarDivider.leadingAnchor.constraint(equalTo: titlebar.leadingAnchor),
            titlebarDivider.trailingAnchor.constraint(equalTo: titlebar.trailingAnchor),
            titlebarDivider.bottomAnchor.constraint(equalTo: titlebar.bottomAnchor),
            titlebarDivider.heightAnchor.constraint(equalToConstant: 1),

            sidebarToggleButton.leadingAnchor.constraint(equalTo: titlebar.leadingAnchor, constant: 78),
            sidebarToggleButton.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),

            titlebarSearchButton.leadingAnchor.constraint(equalTo: sidebarToggleButton.trailingAnchor, constant: 4),
            titlebarSearchButton.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),

            titlebarNewLectureButton.leadingAnchor.constraint(equalTo: titlebarSearchButton.trailingAnchor, constant: 6),
            titlebarNewLectureButton.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),

            titlebarActions.trailingAnchor.constraint(equalTo: titlebar.trailingAnchor, constant: -14),
            titlebarActions.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),

            paneModeSwitch.centerXAnchor.constraint(equalTo: titlebar.centerXAnchor),
            paneModeSwitch.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),

            spacesSidebarView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            spacesSidebarView.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            spacesSidebarView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            sidebarWidthConstraint,

            sidebarResizeHandle.centerXAnchor.constraint(equalTo: spacesSidebarView.trailingAnchor),
            sidebarResizeHandle.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            sidebarResizeHandle.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            canvasPane.leadingAnchor.constraint(equalTo: spacesSidebarView.trailingAnchor),
            canvasPane.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            canvasPane.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            transcriptLeadingToCanvasConstraint,
            transcriptDrawerView.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            transcriptDrawerView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            drawerWidthConstraint,

            drawerResizeHandle.centerXAnchor.constraint(equalTo: transcriptDrawerView.leadingAnchor),
            drawerResizeHandle.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            drawerResizeHandle.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            summaryInspectorView.leadingAnchor.constraint(equalTo: transcriptDrawerView.trailingAnchor),
            summaryInspectorView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            summaryInspectorView.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            summaryInspectorView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            summaryWidthConstraint,

            summaryResizeHandle.centerXAnchor.constraint(equalTo: summaryInspectorView.leadingAnchor),
            summaryResizeHandle.topAnchor.constraint(equalTo: titlebar.bottomAnchor),
            summaryResizeHandle.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            searchBoardView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            searchBoardView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            searchBoardView.topAnchor.constraint(equalTo: rootView.topAnchor),
            searchBoardView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            noteTitleField.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            noteTitleTrailing,
            noteTitleField.topAnchor.constraint(equalTo: canvasPane.topAnchor, constant: 28),
            noteTitleField.heightAnchor.constraint(equalToConstant: 34),

            metaRow.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            metaRowTrailing,
            metaRow.topAnchor.constraint(equalTo: noteTitleField.bottomAnchor, constant: 12),
            metaRow.heightAnchor.constraint(equalToConstant: 28),

            metaLeft.leadingAnchor.constraint(equalTo: metaRow.leadingAnchor),
            metaLeft.centerYAnchor.constraint(equalTo: metaRow.centerYAnchor),
            metaLeft.topAnchor.constraint(greaterThanOrEqualTo: metaRow.topAnchor),
            metaLeft.bottomAnchor.constraint(lessThanOrEqualTo: metaRow.bottomAnchor),

            notesMetaRightStack.trailingAnchor.constraint(equalTo: metaRow.trailingAnchor),
            notesMetaRightStack.centerYAnchor.constraint(equalTo: metaRow.centerYAnchor),

            audioBarTopConstraint,
            audioBarHeightConstraint,
            audioBarContainer.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            audioBarTrailing,

            audioPlayerBar.leadingAnchor.constraint(equalTo: audioBarContainer.leadingAnchor),
            audioPlayerBar.trailingAnchor.constraint(equalTo: audioBarContainer.trailingAnchor),
            audioPlayerBar.topAnchor.constraint(equalTo: audioBarContainer.topAnchor),

            docDivider.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            docDividerTrailing,
            docDivider.topAnchor.constraint(equalTo: audioBarContainer.bottomAnchor, constant: 14),
            docDivider.heightAnchor.constraint(equalToConstant: 1),

            editingToolbarTopConstraint,
            editingToolbarHeightConstraint,
            editingToolbarContainer.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            editingToolbarTrailing,

            editingToolbarView.leadingAnchor.constraint(equalTo: editingToolbarContainer.leadingAnchor),
            editingToolbarView.trailingAnchor.constraint(equalTo: editingToolbarContainer.trailingAnchor),
            editingToolbarView.topAnchor.constraint(equalTo: editingToolbarContainer.topAnchor),

            notesScroll.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor, constant: 48),
            notesScrollTrailing,
            notesScroll.topAnchor.constraint(equalTo: editingToolbarContainer.bottomAnchor, constant: 4),
            notesScroll.bottomAnchor.constraint(equalTo: canvasPane.bottomAnchor),

            notesPlaceholderLabel.leadingAnchor.constraint(equalTo: notesScroll.leadingAnchor),
            notesPlaceholderTrailing,
            notesPlaceholderLabel.topAnchor.constraint(equalTo: notesScroll.topAnchor, constant: 14),

            bottomFade.leadingAnchor.constraint(equalTo: canvasPane.leadingAnchor),
            bottomFadeTrailing,
            bottomFade.bottomAnchor.constraint(equalTo: canvasPane.bottomAnchor),
            bottomFade.heightAnchor.constraint(equalToConstant: 82),

            bottomPillCenterXConstraint,
            bottomPillView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor, constant: -20),
            bottomPillLeadingConstraint,
            bottomPillTrailingConstraint,
        ])

        applyPaneModeLayout()
        updateNotesCanvasChrome()
        updateNotesPlaceholderVisibility()
        refreshSpacePopup()
        updateSidebar()
        updateEnginePopoverState()
        installMenu()
        reloadTemplates()
        templatePopUpObserver = NotificationCenter.default.addObserver(
            forName: NSPopUpButton.willPopUpNotification,
            object: templatePopup,
            queue: .main
        ) { [weak self] _ in
            self?.reloadTemplates()
        }
        if let lectureApp = NSApp as? LectureApplication {
            lectureApp.shouldInterceptRecordingShortcuts = { [weak self] in
                guard let self, self.recorder != nil else { return false }
                if HotKeyRecorderControl.isAnyShortcutRecording(in: self.settingsWindowController?.window?.contentView) {
                    return false
                }
                return true
            }
            lectureApp.commandShiftS = { [weak self] in
                self?.stopRecording()
            }
            lectureApp.commandShiftP = { [weak self] in
                // Same action as the Pause / Resume button. While idle, togglePause does nothing.
                self?.togglePause()
            }
        }
        backgroundNotifier.onOpenNote = { [weak self] path in
            guard let self else { return }
            self.lastSavedNotePath = path
            self.setNoteActionButtonsEnabled(true)
            _ = NoteQuickOpen.openInDefaultApp(path: path)
            self.updateMenuBar()
        }
        backgroundNotifier.setup()
        floatingPill = FloatingPillController(actions: FloatingPillActions(
            onStartRecording: { [weak self] in self?.startRecording() },
            onTogglePause: { [weak self] in self?.togglePause() },
            onStopRecording: { [weak self] in self?.stopRecording() },
            onShowMainWindow: { [weak self] in self?.showMainWindow() },
            onHidePill: { [weak self] in self?.setFloatingPillVisible(false) },
            onNotesChanged: { [weak self] text in self?.handleFloatingScratchpadNotesChanged(text) },
            onInsertTimestamp: { [weak self] in self?.insertTimestampInFloatingScratchpad() },
            onModeChanged: { [weak self] _ in self?.updateMenuBar() }
        ))
        transcriptDrawerView.updateTranscript(lastTranscriptText, isLive: false)
        floatingPill?.updateTranscript(lastTranscriptText, isLive: false)
        floatingPill?.syncNotes(notesView.string, saved: hasSavedScratchpadNotes)
        if let floatingEditor = floatingPill?.notesMarkdownEditor {
            floatingEditor.wikilinkSuggestionsProvider = { [weak self] in
                guard let self else { return [] }
                return self.libraryStore.lectures.map(\.displayTitle)
            }
            floatingEditor.onOpenWikilink = { [weak self] target in
                self?.notesView.onOpenWikilink?(target)
            }
            floatingEditor.onTimestampSeek = { [weak self] seconds in
                self?.seekAudio(to: seconds)
            }
            floatingEditor.onSearchTag = { [weak self] tag in
                self?.notesView.onSearchTag?(tag)
            }
            floatingEditor.onCopyNotesMarkdown = { [weak self] in
                self?.notesView.onCopyNotesMarkdown?()
            }
            floatingEditor.onToolbarModeChangeRequested = { [weak self] mode in
                self?.setEditingToolbarMode(mode)
            }
            floatingEditor.defaultHighlightColor = ObsidianMarkdownEngine.HighlightColor(
                rawValue: settings.editingToolbarPreferences.defaultHighlightColorRaw
            ) ?? .defaultYellow
        }
        if settings.showFloatingPillOnLaunch {
            floatingPill?.show()
        }
        menuBarController = MenuBarController(actions: MenuBarActions(
            onToggleWindow: { [weak self] in self?.toggleMainWindow() },
            onStartRecording: { [weak self] in self?.startRecording() },
            onTogglePause: { [weak self] in self?.togglePause() },
            onStopRecording: { [weak self] in self?.stopRecording() },
            onMakeNote: { [weak self] in self?.makeNote() },
            onOpenLastNote: { [weak self] in self?.openLastNote() },
            onOpenLastNoteInObsidian: { [weak self] in self?.openLastNoteInObsidian() },
            onRevealLastNoteInFinder: { [weak self] in self?.revealLastNoteInFinder() },
            onStopServers: { [weak self] in self?.stopServersClicked() },
            onQuit: { NSApp.terminate(nil) },
            onToggleFloatingPill: { [weak self] in self?.toggleFloatingPill() },
            onToggleFloatingScratchpad: { [weak self] in self?.toggleScratchpadFromMenu() },
            onOpenSettings: { [weak self] in self?.openSettings() }
        ))
        registerConfiguredScratchpadHotKey()
        window.initialFirstResponder = noteTitleField
        window.makeKeyAndOrderFront(nil)
        clampMainWindowToVisibleScreen()
        window.makeFirstResponder(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateMenuBar()
        modelDownloader.onStateChange = { [weak self] modelID, progress in
            guard let self else { return }
            self.modelDownloadStates[modelID] = progress
            switch progress.phase {
            case .completed, .failed, .cancelled:
                self.populateModelPopup(for: self.selectedLocaleIdentifier())
            case .idle, .downloading, .verifying:
                break
            }
            self.updateSettingsWindowState()
        }
        populateLanguagePopup(supportedIds: [])
        loadLanguageOptions()
        if selectedLectureID == nil, let newest = libraryStore.lectures.first {
            selectLecture(id: newest.id)
        }
        startServerPollTimer()
        refreshServerStatus()
        #if !WONDERNOTES_RELEASE
        if ProcessInfo.processInfo.environment["LECTURE_NOTES_AUTOSTART"] == "1" {
            // Give the language picker time to load the saved choice first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.startRecording()
            }
        }
        schedulePauseTestIfRequested()
        scheduleShortcutTestIfRequested()
        scheduleSearchTestIfRequested()
        scheduleSummaryTestIfRequested()
        schedulePaneModeTestIfRequested()
        scheduleSelectLectureTestIfRequested()
        scheduleMakeNoteTestIfRequested()
        #endif
        let previousNotesFolder = settings.storedNotesFolderPath
        _ = settings.ensureNotesFolderExists()
        promptForNotesFolderIfNeeded()
        if settings.hasChosenNotesFolder {
            syncLectureNotesIntoDestination(from: previousNotesFolder)
        }
        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleAppLanguageDidChange()
        }
    }

    private func handleAppLanguageDidChange() {
        installMenu()
        sidebarToggleButton?.toolTip = L10n.tr("toolbar.sidebar")
        titlebarSearchButton?.toolTip = L10n.tr("toolbar.search")
        titlebarSearchButton?.setAccessibilityLabel(L10n.tr("search.accessibility"))
        titlebarNewLectureButton?.toolTip = L10n.tr("toolbar.new_lecture")
        titlebarNewLectureButton?.setAccessibilityLabel(L10n.tr("menu.file.new_lecture"))
        miniPillButton?.toolTip = L10n.tr("toolbar.mini_pill")
        summaryInspectorButton?.toolTip = L10n.tr("summary.title")
        summaryInspectorButton?.setAccessibilityLabel(L10n.tr("summary.title"))
        exportButton?.toolTip = L10n.tr("toolbar.export")
        engineButton?.toolTip = L10n.tr("settings.section.engines")
        paneModeSwitch?.refreshLocalization()

        noteTitleField?.placeholderString = L10n.tr("notes.untitled_lecture")
        noteTitleField?.toolTip = L10n.tr("notes.title_tooltip")
        spacePopup?.toolTip = L10n.tr("notes.meta.space")
        languagePopup?.toolTip = L10n.tr("notes.meta.language")
        modelPopup?.toolTip = L10n.tr("notes.meta.model")
        templatePopup?.toolTip = L10n.tr("notes.meta.template_tooltip")
        copyNotesMarkdownButton?.setChipTitle(L10n.tr("summary.copy_md"), symbol: "doc.on.doc")
        copyNotesMarkdownButton?.toolTip = L10n.tr("notes.copy_markdown_tooltip")
        toolbarModeButton?.setChipTitle(L10n.tr("notes.toolbar"), symbol: "slider.horizontal.3")
        toolbarModeButton?.toolTip = L10n.tr("notes.toolbar_tooltip")
        notesModeToggleButton?.toolTip = L10n.tr("notes.toggle_mode.tooltip")
        if let notesView {
            updateNotesModeButton(notesView.editingMode)
        }
        insertTimestampButton?.toolTip = L10n.tr("notes.insert_timestamp_tooltip")
        notesPlaceholderLabel?.stringValue = L10n.tr("notes.placeholder")
        updateNotesSavedLabel()

        refreshSpacePopup()
        populateLanguagePopup(supportedIds: appleSupportedLocales)
        reloadTemplates()
        updateSidebar()
        summaryInspectorView?.refreshLocalization()
        transcriptDrawerView?.refreshLocalization()
        audioPlayerBar?.refreshLocalization()
        bottomPillView?.refreshLocalization()
        spacesSidebarView?.refreshLocalization()
        searchBoardView?.refreshLocalization()
        enginePopoverController?.refreshLocalization()
        floatingPill?.refreshLocalization()
        setupGuideSheetController?.refreshLocalization()
        exportSheetController?.refreshLocalization()
        updateMenuBar()
        updateSettingsWindowState()
    }

    private func makeChipPopUp(toolTip: String, action: Selector) -> NSPopUpButton {
        let popup = CompactChipPopUpButton(frame: .zero, pullsDown: false)
        popup.controlSize = .small
        popup.font = .systemFont(ofSize: 11.5, weight: .medium)
        popup.autoenablesItems = false
        popup.menu?.autoenablesItems = false
        popup.target = self
        popup.action = action
        popup.toolTip = toolTip
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.setContentHuggingPriority(.required, for: .horizontal)
        popup.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
        return popup
    }

    #if !WONDERNOTES_RELEASE
    /// Test only: LECTURE_NOTES_TEST_SHORTCUT="time:key,time:key,..." (seconds after launch).
    /// key is "p" (Command-Shift-P), "s" (Command-Shift-S) or "plainp" (P with no modifiers).
    /// Each sends a key event through NSApp.sendEvent, the app's own event path. Not a real key press.
    private func scheduleShortcutTestIfRequested() {
        guard let spec = ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SHORTCUT"] else { return }
        appendLiveLog("test hook: shortcut schedule \(spec)")
        for item in spec.split(separator: ",") {
            let parts = item.split(separator: ":")
            guard parts.count == 2, let at = Double(parts[0]) else { continue }
            let key = String(parts[1])
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                guard let self else { return }
                let isPlain = key == "plainp"
                let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: isPlain ? [] : [.command, .shift],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: self.window.windowNumber,
                    context: nil, characters: key == "s" ? "S" : "P", charactersIgnoringModifiers: key == "s" ? "s" : "p",
                    isARepeat: false, keyCode: key == "s" ? 1 : 35
                )
                self.appendLiveLog("test hook: sending \(isPlain ? "plain P" : (key == "s" ? "Command-Shift-S" : "Command-Shift-P")) key event via NSApp.sendEvent; pause state: \(self.isPaused ? "paused" : "running"), status: \(self.currentStatusText), elapsed \(self.currentElapsedText), recorder running: \(self.recorder?.isRunning ?? false)")
                if let event { NSApp.sendEvent(event) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self else { return }
                    self.appendLiveLog("test hook: after key; pause state: \(self.isPaused ? "paused" : "running"), status: \(self.currentStatusText), elapsed \(self.currentElapsedText), recorder running: \(self.recorder?.isRunning ?? false)")
                }
            }
        }
    }

    /// Test only: LECTURE_NOTES_TEST_SELECT_LECTURE=<id> opens that lecture shortly after launch.
    private func scheduleSelectLectureTestIfRequested() {
        guard let lectureID = ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SELECT_LECTURE"],
              !lectureID.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.selectLecture(id: lectureID)
        }
    }

    /// Test only: LECTURE_NOTES_TEST_MAKE_NOTE=1 runs Make note shortly after launch.
    private func scheduleMakeNoteTestIfRequested() {
        guard ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_MAKE_NOTE"] == "1" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self else { return }
            self.appendLiveLog("test hook: calling makeNote; selected=\(self.selectedLectureID ?? "nil") busy=\(self.busy) recorder=\(self.recorder != nil)")
            self.makeNote()
        }
    }

    /// Test only: LECTURE_NOTES_TEST_PANE_MODE=notes|both|transcript switches the main panes after launch.
    private func schedulePaneModeTestIfRequested() {
        guard let raw = ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_PANE_MODE"],
              let mode = MainWindowLayout.PaneMode(rawValue: raw) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.paneMode = mode
            self.applyPaneModeLayout()
        }
    }

    /// Test only: LECTURE_NOTES_TEST_SUMMARY=1 opens the summary inspector shortly after launch.
    private func scheduleSummaryTestIfRequested() {
        guard ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SUMMARY"] == "1" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.setSummaryInspectorOpen(true, animated: false)
        }
    }

    /// Test only: LECTURE_NOTES_TEST_SEARCH=1 opens the search board shortly after launch.
    private func scheduleSearchTestIfRequested() {
        guard ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SEARCH"] == "1" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            self.findInSpacesAction()
            if let query = ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SEARCH_QUERY"], !query.isEmpty {
                self.searchBoardView.setQueryForTesting(query)
                self.handleSidebarSearchChanged(query)
                self.searchBoardView.update(
                    query: query,
                    results: self.libraryStore.searchHits(filter: self.activeFilter, query: query)
                )
            }
            if ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_SEARCH_OPEN"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    self?.searchBoardView.selectFirstResultForTesting()
                }
            }
        }
    }

    /// Test only: LECTURE_NOTES_TEST_PAUSE="pauseAt,resumeAt,stopAt" (seconds after launch)
    /// calls the same methods as the Pause/Resume button and the Stop button.
    /// "stop" may be replaced by "cmdshiftS" to send Command-Shift-S through the app's own event path.
    private func schedulePauseTestIfRequested() {
        guard let spec = ProcessInfo.processInfo.environment["LECTURE_NOTES_TEST_PAUSE"] else { return }
        let parts = spec.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3, let pauseAt = Double(parts[0]), let resumeAt = Double(parts[1]) else { return }
        let stopAt = Double(parts[2].replacingOccurrences(of: "cmdshiftS", with: "")) 
        appendLiveLog("test hook: pause at \(pauseAt)s, resume at \(resumeAt)s, stop at \(parts[2])s after launch")
        DispatchQueue.main.asyncAfter(deadline: .now() + pauseAt) { [weak self] in
            self?.appendLiveLog("test hook: calling togglePause (pause), paused before: \(self?.isPaused ?? false)")
            self?.togglePause()
        }
        if resumeAt > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + resumeAt) { [weak self] in
                self?.appendLiveLog("test hook: calling togglePause (resume), paused before: \(self?.isPaused ?? false)")
                self?.togglePause()
            }
        }
        if let stopAt, stopAt > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + stopAt) { [weak self] in
                guard let self else { return }
                if parts[2].contains("cmdshiftS") {
                    self.appendLiveLog("test hook: sending Command-Shift-S key event via NSApp.sendEvent")
                    if let event = NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: self.window.windowNumber,
                        context: nil, characters: "S", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1
                    ) {
                        NSApp.sendEvent(event)
                    }
                } else {
                    self.appendLiveLog("test hook: calling stopRecording")
                    self.stopRecording()
                }
            }
        }
    }
    #endif


    private func installMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: L10n.tr("menu.settings"), action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.tr("menu.app.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let fileItem = NSMenuItem()
        mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: L10n.tr("menu.file"))
        let newLectureItem = NSMenuItem(title: L10n.tr("menu.file.new_lecture"), action: #selector(newLectureAction), keyEquivalent: "n")
        newLectureItem.keyEquivalentModifierMask = [.command]
        newLectureItem.target = self
        fileMenu.addItem(newLectureItem)
        fileMenu.addItem(.separator())
        let exportItem = NSMenuItem(title: L10n.tr("menu.file.export"), action: #selector(exportCurrentLectureAction), keyEquivalent: "E")
        exportItem.keyEquivalentModifierMask = [.command, .shift]
        exportItem.target = self
        fileMenu.addItem(exportItem)
        fileItem.submenu = fileMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: L10n.tr("menu.edit"))
        editMenu.addItem(withTitle: L10n.tr("menu.edit.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: L10n.tr("menu.edit.redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.tr("menu.edit.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L10n.tr("menu.edit.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L10n.tr("menu.edit.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L10n.tr("menu.edit.select_all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let findItem = NSMenuItem(title: L10n.tr("menu.edit.find_in_spaces"), action: #selector(findInSpacesAction), keyEquivalent: "f")
        findItem.keyEquivalentModifierMask = [.command]
        findItem.target = self
        editMenu.addItem(findItem)
        editItem.submenu = editMenu

        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: L10n.tr("menu.view"))
        let toggleSidebarItem = NSMenuItem(title: L10n.tr("menu.view.toggle_sidebar"), action: #selector(toggleSpacesSidebar), keyEquivalent: "s")
        toggleSidebarItem.keyEquivalentModifierMask = [.command]
        toggleSidebarItem.target = self
        viewMenu.addItem(toggleSidebarItem)
        let toggleSummaryItem = NSMenuItem(title: L10n.tr("menu.view.toggle_summary"), action: #selector(toggleSummaryInspector), keyEquivalent: "t")
        toggleSummaryItem.keyEquivalentModifierMask = [.command, .option]
        toggleSummaryItem.target = self
        viewMenu.addItem(toggleSummaryItem)
        viewItem.submenu = viewMenu

        let recordingItem = NSMenuItem()
        mainMenu.addItem(recordingItem)
        let recordingMenu = NSMenu(title: L10n.tr("menu.recording"))
        recordingMenu.autoenablesItems = true
        let stopItem = NSMenuItem(title: L10n.tr("menu.recording.stop"), action: #selector(stopRecording), keyEquivalent: "S")
        stopItem.keyEquivalentModifierMask = [.command, .shift]
        stopItem.target = self
        recordingMenu.addItem(stopItem)
        let timestampItem = NSMenuItem(title: L10n.tr("menu.recording.insert_timestamp"), action: #selector(insertTimestamp), keyEquivalent: "t")
        timestampItem.keyEquivalentModifierMask = [.command]
        timestampItem.target = self
        recordingMenu.addItem(timestampItem)
        recordingItem.submenu = recordingMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: L10n.tr("menu.window"))
        windowMenu.addItem(withTitle: L10n.tr("menu.window.close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let showItem = NSMenuItem(title: L10n.tr("menu.window.show"), action: #selector(showMainWindowAction), keyEquivalent: "")
        showItem.target = self
        windowMenu.addItem(showItem)
        windowItem.submenu = windowMenu

        let helpItem = NSMenuItem()
        mainMenu.addItem(helpItem)
        let helpMenu = NSMenu(title: L10n.tr("menu.help"))
        let permissionGuideItem = NSMenuItem(
            title: L10n.tr("menu.help.audio_permission_setup"),
            action: #selector(openAudioPermissionGuideAction),
            keyEquivalent: ""
        )
        permissionGuideItem.target = self
        helpMenu.addItem(permissionGuideItem)
        helpItem.submenu = helpMenu
        NSApp.helpMenu = helpMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        updateMenuBar()
        return false
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(stopRecording) {
            return recorder?.isRunning == true && canStopRecording
        }
        if menuItem.action == #selector(insertTimestamp) {
            let recording = recorder?.isRunning == true
            return recording && (isViewingActiveRecording || floatingPill?.isKeyWindow == true)
        }
        return true
    }

    func windowDidChangeScreen(_ notification: Notification) {
        clampMainWindowToVisibleScreen()
    }

    func windowDidResize(_ notification: Notification) {
        guard let window, sidebarWidthConstraint != nil, drawerWidthConstraint != nil, summaryWidthConstraint != nil else { return }
        let windowWidth = window.contentView?.bounds.width ?? window.frame.width
        // Keep currentSidebarWidth/currentDrawerWidth/currentSummaryWidth intact so re-widening restores preferred widths.
        let reservedSummaryWidth = isSummaryOpen ? Self.minSummaryWidth : 0
        let reservedTranscriptWidth = MainWindowLayout.showsTranscript(in: paneMode) ? Self.minDrawerWidth : 0
        let effectiveSidebarWidth: CGFloat
        if isSidebarOpen {
            effectiveSidebarWidth = WindowFrameHelper.clampedPaneWidth(
                proposed: currentSidebarWidth,
                windowWidth: windowWidth,
                otherOpenPaneWidth: reservedTranscriptWidth + reservedSummaryWidth,
                minCanvasWidth: occupiedCanvasMinWidth,
                minPaneWidth: Self.minSidebarWidth,
                maxPaneWidth: Self.maxSidebarWidth
            )
            sidebarWidthConstraint.constant = effectiveSidebarWidth
        } else {
            effectiveSidebarWidth = 0
        }
        if paneMode == .both {
            drawerWidthConstraint.constant = WindowFrameHelper.clampedPaneWidth(
                proposed: currentDrawerWidth,
                windowWidth: windowWidth,
                otherOpenPaneWidth: effectiveSidebarWidth + reservedSummaryWidth,
                minCanvasWidth: Self.minCanvasWidth,
                minPaneWidth: Self.minDrawerWidth,
                maxPaneWidth: Self.maxDrawerWidth
            )
        } else if paneMode == .notes {
            drawerWidthConstraint.constant = 0
        }
        if isSummaryOpen {
            summaryWidthConstraint.constant = WindowFrameHelper.clampedPaneWidth(
                proposed: currentSummaryWidth,
                windowWidth: windowWidth,
                otherOpenPaneWidth: effectiveSidebarWidth + occupiedTranscriptWidth,
                minCanvasWidth: occupiedCanvasMinWidth,
                minPaneWidth: Self.minSummaryWidth,
                maxPaneWidth: Self.maxSummaryWidth
            )
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        NoteQuickOpen.refreshObsidianInstalledCache()
        if let lecture = currentDisplayedLecture() {
            let summaryText = libraryStore.readSummary(for: lecture)
            let path = resolveObsidianNotePath(for: lecture, summaryText: summaryText)
            setNoteActionButtonsEnabled(path != nil)
        } else if let path = lastSavedNotePath,
                  isPathInsideConfiguredNotesFolders(path) {
            setNoteActionButtonsEnabled(true)
        } else {
            setNoteActionButtonsEnabled(false)
        }
        updateMenuBar()
    }

    func applicationDidResignActive(_ notification: Notification) {
        updateMenuBar()
    }

    private func showMainWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateMenuBar()
    }

    private func toggleMainWindow() {
        if window.isVisible && NSApp.isActive {
            window.orderOut(nil)
            updateMenuBar()
        } else {
            showMainWindow()
        }
    }

    @objc private func showMainWindowAction() {
        showMainWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        cancelWordAlignment()
        flushDisplayedEdits()
        saveLiveNotesIfNeeded()
        audioPlayerBar?.pause()
        copyResetWorkItem?.cancel()
        copyNotesResetWorkItem?.cancel()
        notesSaveWorkItem?.cancel()
        liveNotesSaveWorkItem?.cancel()
        titleSaveWorkItem?.cancel()
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        liveTimer?.invalidate()
        liveTimer = nil
        if let templatePopUpObserver {
            NotificationCenter.default.removeObserver(templatePopUpObserver)
            self.templatePopUpObserver = nil
        }
        if let languageChangeObserver {
            NotificationCenter.default.removeObserver(languageChangeObserver)
            self.languageChangeObserver = nil
        }
        globalHotKeys.unregisterAll()
        liveSpeechSession?.requestStop()
        if let liveRealtimeProcess, liveRealtimeProcess.isRunning {
            liveRealtimeProcess.terminate()
        }
        if let recorder, recorder.isRunning {
            recorder.interrupt()
            recorder.waitUntilExit()
        }
        let runningHelpers: [Process] = subprocessLock.withLock {
            Array(activeSubprocesses.values)
        }
        for helper in runningHelpers where helper.isRunning {
            helper.terminate()
        }
        removeLivePCMFile()
        serverPollTimer?.invalidate()
        serverPollTimer = nil
        if shouldStopServersOnQuit(), let serversScript = resolvedManageServersPath() {
            _ = run(serversScript, ["stop", "all"])
        }
    }

    static func isDraftPreservableForNewRecording(
        selectedLectureID: String?,
        autoPersistedDraftLectureID: String?,
        notesBelongToCompletedSession: Bool
    ) -> Bool {
        if notesBelongToCompletedSession {
            return false
        }
        return selectedLectureID == nil || selectedLectureID == autoPersistedDraftLectureID
    }

    @objc private func startRecording() {
        guard recorder == nil, !busy else { return }
        if !SetupGuideLogic.shouldSuppressFirstRun(environment: ProcessInfo.processInfo.environment)
            && !ScreenRecordingPermissionEnvironment.live.isGranted() {
            presentRecordingPermissionSheet(startRecordingAfterGrant: true)
            return
        }
        flushDisplayedEdits()
        let isPreservableDraft = Self.isDraftPreservableForNewRecording(
            selectedLectureID: selectedLectureID,
            autoPersistedDraftLectureID: autoPersistedDraftLectureID,
            notesBelongToCompletedSession: notesBelongToCompletedSession
        )
        let priorLectureSpaceID = currentDisplayedLecture()?.spaceID
        let shouldClearDraft = !isPreservableDraft
        let preservedDraftID = isPreservableDraft ? autoPersistedDraftLectureID : nil

        if let editor = noteTitleField.currentEditor(), window.firstResponder === editor {
            window.makeFirstResponder(nil)
        }
        if shouldClearDraft {
            let nextSpaceID = activeSpaceIDFromFilter() ?? priorLectureSpaceID
            selectedLectureID = nil
            autoPersistedDraftLectureID = nil
            lectureSelection = LectureSidebarSelection()
            draftSpaceID = nextSpaceID
            isSyncingTitle = true
            noteTitleField.stringValue = ""
            isSyncingTitle = false
            isSyncingNotes = true
            notesView.string = ""
            isSyncingNotes = false
            clearSummaryDisplay()
            hideAudioPlayerBar()
            updateNotesCanvasChrome()
            refreshSpacePopup()
        } else if preservedDraftID != nil {
            draftSpaceID = currentDisplayedLecture()?.spaceID ?? draftSpaceID
            selectedLectureID = nil
            autoPersistedDraftLectureID = nil
        }

        // Capture isolated live recording state before starting the process.
        pendingReplacedDraftID = preservedDraftID
        activeRecordingID = nil
        activeRecordingURL = nil
        userNavigatedAwayFromPendingRecording = false
        liveSpaceID = draftSpaceID
        liveTitle = noteTitleField.stringValue
        liveNotesBuffer = notesView.string
        liveHasSavedNotes = false
        liveNotesSaveWorkItem?.cancel()
        liveNotesSaveWorkItem = nil
        notesSaveWorkItem?.cancel()
        notesSaveWorkItem = nil
        recordingURL = nil
        recorderOutput = ""
        recorderLineBuffer = ""
        smoothedAudioLevel = 0
        lastAudibleAudioAt = Date()
        silenceWarningActive = false
        liveShowing = false
        lastServerActivityAt = Date()
        bottomPillView.updateAudioLevel(0)
        updateEnginePopoverState()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: recorderPath)
        process.environment = sanitizedChildEnvironment()
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        let outputGroup = DispatchGroup()
        outputGroup.enter()
        let lineReader = PipeLineReader(
            onLine: { [weak self] line in
                DispatchQueue.main.async {
                    self?.handleRecorderOutputLine(line)
                }
            },
            onEOF: {
                outputGroup.leave()
            }
        )
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                lineReader.finish()
            } else {
                lineReader.append(data)
            }
        }
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.global(qos: .utility).async {
                _ = outputGroup.wait(timeout: .now() + 2.0)
                DispatchQueue.main.async {
                    output.fileHandleForReading.readabilityHandler = nil
                    try? output.fileHandleForReading.close()
                    try? input.fileHandleForWriting.close()
                    self?.recorderFinished(proc)
                }
            }
        }
        do {
            try process.run()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            lineReader.finish()
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? input.fileHandleForReading.close()
            try? input.fileHandleForWriting.close()
            pendingReplacedDraftID = nil
            lastAudibleAudioAt = nil
            updateEnginePopoverState()
            setStatus("Could not start the recorder.")
            setLiveTranscript(error.localizedDescription, isLive: false)
            return
        }
        recorder = process
        recorderInput = input
        isStoppingRecording = false
        registerConfiguredRecordingHotKeys()
        beginLiveTranscript()
        syncFloatingScratchpadNotes()
        notesBelongToCompletedSession = false
        hasSavedScratchpadNotes = false
        updateNotesSavedLabel()
        updateNotesPlaceholderVisibility()
        floatingPill?.setNotesSaved(false)
        insertTimestampButton.isEnabled = isViewingActiveRecording
        insertTimestampButton.isHidden = !MainWindowLayout.notesHeaderShowsTimestampChip(isViewingActiveRecording: isViewingActiveRecording)
        updateTranscriptEngineHeader()
        isPaused = false
        canPauseRecording = true
        canStopRecording = true
        setStatus(liveAwaitingModel ? L10n.tr("status.model_loading") : "Recording Mac playback audio…")
        if !liveShowing {
            setLiveTranscript("Recording. Press Stop recording or Command-Shift-S when the lecture ends.", isLive: true)
        }
        startElapsedTimer()
        updateSidebar()
        updateMenuBar()
    }

    private func handleRecorderOutputLine(_ line: String) {
        if line.hasPrefix("AUDIO_LEVEL ") {
            let rawString = line.dropFirst("AUDIO_LEVEL ".count).trimmingCharacters(in: .whitespaces)
            if let level = Double(rawString) {
                updateAudioLevel(level)
            }
            return
        }
        if line.hasPrefix("Live PCM: ") {
            noteLivePCMLine(line)
            return
        }
        recorderOutput += line + "\n"
        noteLiveAudioPath(from: line)
        if !liveShowing {
            setLiveTranscript(recorderOutput, isLive: recorder != nil)
        }
    }

    private func flushRecorderLineBuffer() {
        guard !recorderLineBuffer.isEmpty else { return }
        var tail = recorderLineBuffer
        recorderLineBuffer = ""
        if tail.hasSuffix("\r") { tail.removeLast() }
        handleRecorderOutputLine(tail)
    }

    private func updateAudioLevel(_ rawLevel: Double) {
        guard rawLevel.isFinite, rawLevel >= 0 else { return }
        let displayLevel: CGFloat
        if rawLevel <= 0.0001 {
            displayLevel = 0
        } else {
            let normalized = (20.0 * log10(rawLevel) + 55.0) / 50.0
            displayLevel = CGFloat(max(0.0, min(1.0, normalized)))
        }
        if displayLevel > smoothedAudioLevel {
            smoothedAudioLevel = displayLevel
        } else {
            smoothedAudioLevel = smoothedAudioLevel * 0.7 + displayLevel * 0.3
        }
        if smoothedAudioLevel < 0.01 && displayLevel == 0 {
            smoothedAudioLevel = 0
        }
        bottomPillView.updateAudioLevel(isPaused ? 0 : smoothedAudioLevel)

        if recorder != nil && !isPaused && rawLevel >= audibleLevelThreshold {
            lastAudibleAudioAt = Date()
            if silenceWarningActive {
                silenceWarningActive = false
                setStatus(recordingCaptureStatus())
            }
        }
    }

    @objc private func togglePause() {
        guard let recorder, recorder.isRunning, canPauseRecording else { return }
        if isPaused {
            sendRecorderCommand("resume")
            isPaused = false
            lastAudibleAudioAt = Date()
            silenceWarningActive = false
            resumeElapsedCounting()
            setStatus(recordingCaptureStatus())
            appendLiveLog("resume requested, elapsed \(currentElapsedText)")
        } else {
            sendRecorderCommand("pause")
            isPaused = true
            silenceWarningActive = false
            smoothedAudioLevel = 0
            bottomPillView.updateAudioLevel(0)
            pauseElapsedCounting()
            setStatus("Paused.")
            appendLiveLog("pause requested, elapsed \(currentElapsedText)")
        }
        updateMenuBar()
    }

    private static let ignoreSigpipeOnce: Void = {
        _ = Darwin.signal(SIGPIPE, SIG_IGN)
    }()

    func sendRecorderCommand(_ command: String) {
        _ = Self.ignoreSigpipeOnce
        if let handle = recorderInput?.fileHandleForWriting {
            try? handle.write(contentsOf: Data((command + "\n").utf8))
        }
    }

    @objc private func stopRecording() {
        guard let recorder, recorder.isRunning else { return }
        if isStoppingRecording {
            recorder.terminate()
            setStatus("Force-stopping recording…")
            updateMenuBar()
            return
        }
        isStoppingRecording = true
        canPauseRecording = false
        insertTimestampButton.isEnabled = false
        insertTimestampButton.isHidden = true
        silenceWarningActive = false
        lastAudibleAudioAt = nil
        bottomPillView.updateAudioLevel(0)
        flushRecorderLineBuffer()
        setStatus("Stopping recording…")
        stopElapsedTimer()
        _ = Self.ignoreSigpipeOnce
        if let handle = recorderInput?.fileHandleForWriting {
            try? handle.write(contentsOf: Data("\n".utf8))
        }
        let stoppingProcess = recorder
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.recorder === stoppingProcess, stoppingProcess.isRunning else { return }
            stoppingProcess.terminate()
            self.setStatus("Force-stopping recording…")
            self.updateMenuBar()
        }
        updateMenuBar()
    }

    private func recorderFinished(_ process: Process) {
        globalHotKeys.unregisterRecordingHotKeys()
        flushRecorderLineBuffer()
        silenceWarningActive = false
        lastAudibleAudioAt = nil
        bottomPillView.updateAudioLevel(0)
        stopElapsedTimer()
        let recordedDuration = currentElapsedSeconds()
        let wasLive = liveRecording
        let wasViewingLive = isViewingActiveRecording
        let capturedActiveID = activeRecordingID
        recorder = nil
        recorderInput = nil
        isPaused = false
        isStoppingRecording = false
        canPauseRecording = false
        canStopRecording = false
        lastServerActivityAt = Date()
        insertTimestampButton.isEnabled = false
        insertTimestampButton.isHidden = true
        let text = recorderOutput

        if wasViewingLive {
            liveNotesBuffer = notesView.string
            flushDisplayedEdits()
        }
        let savedLiveNotesURL = saveLiveNotesIfNeeded()

        if let saved = savedRecordingPath(in: text), FileManager.default.fileExists(atPath: saved) {
            let savedURL = URL(fileURLWithPath: saved)
            activeRecordingURL = savedURL
            let stem = RecordingsStorageHelper.stem(for: savedURL)
            let finalID = capturedActiveID ?? stem
            let existing = libraryStore.lecture(id: finalID)
            let record = LectureRecord(
                id: finalID,
                title: (existing?.title.isEmpty == false ? existing!.title : liveTitle).trimmingCharacters(in: .whitespacesAndNewlines),
                spaceID: existing?.spaceID ?? liveSpaceID,
                createdAt: existing?.createdAt ?? Date(),
                updatedAt: Date(),
                durationSeconds: max(existing?.durationSeconds ?? 0, recordedDuration),
                audioFileName: savedURL.lastPathComponent,
                notesFileName: savedLiveNotesURL?.lastPathComponent ?? existing?.notesFileName,
                transcriptFileName: existing?.transcriptFileName,
                summaryFileName: existing?.summaryFileName,
                obsidianNotePath: existing?.obsidianNotePath,
                localeIdentifier: existing?.localeIdentifier ?? selectedLocaleIdentifier(),
                modelID: existing?.modelID ?? settings.selectedModelID(for: selectedLocaleIdentifier()),
                templateID: existing?.templateID ?? currentSelectedTemplateID()
            )
            libraryStore.upsertLecture(record)
            activeRecordingID = record.id

            let streamStillOpen = liveUsesNativeStream && !liveStreamFellBack && (liveSpeechSession != nil || liveRealtimeProcess != nil)
            if wasViewingLive {
                selectedLectureID = record.id
                lectureSelection.replace(primaryID: record.id, selectedIDs: [record.id], anchorID: record.id)
                recordingURL = savedURL
                notesBelongToCompletedSession = true
                updateAudioPlayerBar(for: record)
                applyLiveSegmentsAfterRecording(liveTimedSegments)
                let liveText = liveCaption.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
                let piecesText = livePieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                let alignText = liveText.isEmpty ? piecesText : liveText
                if !streamStillOpen && !alignText.isEmpty {
                    startWordAlignment(
                        forLectureID: record.id,
                        transcript: alignText,
                        audioURL: savedURL,
                        durationHint: record.durationSeconds,
                        localeHint: record.localeIdentifier,
                        cacheURL: TranscriptWordAligner.liveWordsSidecarURL(forAudioURL: savedURL)
                    )
                }
                setStatus("Recording saved.")
            } else {
                setStatus("Recording saved.")
            }

            if wasLive {
                finishLiveTranscript(updateMainDrawer: wasViewingLive)
            } else {
                setLiveTranscript(text.trimmingCharacters(in: .whitespacesAndNewlines), isLive: false, updateMainDrawer: wasViewingLive)
            }
        } else {
            activeRecordingURL = nil
            pendingReplacedDraftID = nil
            cleanupFailedRecordingLiveState()
            if wasViewingLive {
                recordingURL = nil
                notesBelongToCompletedSession = true
                setStatus("Recording did not save.")
            }
            let message = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "The recorder exited with status \(process.terminationStatus)."
                : text
            setLiveTranscript(message, isLive: false, updateMainDrawer: wasViewingLive)
        }
        updateSidebar()
        refreshSpacePopup()
        updateMenuBar()
        refreshServerStatus()
        updateTranscriptEngineHeader()
    }

    private func savedRecordingPath(in text: String) -> String? {
        for line in text.split(separator: "\n") {
            let prefix = "Saved recording: "
            if line.hasPrefix(prefix) {
                let rest = String(line.dropFirst(prefix.count))
                if let range = rest.range(of: " (") {
                    return String(rest[..<range.lowerBound])
                }
                return rest.trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private func isPathInsideConfiguredNotesFolders(_ path: String) -> Bool {
        let candidateURL = URL(fileURLWithPath: path).standardizedFileURL
        guard NoteQuickOpen.isSafeNoteFile(at: candidateURL) else { return false }
        let resolvedPath = candidateURL.resolvingSymlinksInPath().standardizedFileURL.path
        let allowedRoots = [settings.notesFolderPath, settings.chosenObsidianVaultPath]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for root in allowedRoots {
            let resolvedRoot = URL(fileURLWithPath: root, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            let prefix = resolvedRoot.hasSuffix("/") ? resolvedRoot : resolvedRoot + "/"
            if resolvedPath.hasPrefix(prefix) {
                return true
            }
        }
        return false
    }

    func applyLiveSegmentsAfterRecording(_ segments: [TranscriptTimedSegment]) {
        transcriptDrawerView.clearPlaybackHighlight()
        transcriptDrawerView.setTimedSegments(segments.isEmpty ? nil : segments)
    }

    func cleanupFailedRecordingLiveState() {
        liveTimer?.invalidate()
        liveTimer = nil
        liveRecording = false
        liveAwaitingModel = false
        stopLiveWarmupProcess()
        stopNativeLiveStream()
        removeLivePCMFile()
    }

    func resolveObsidianNotePath(for lecture: LectureRecord?, summaryText: String) -> String? {
        if let stored = lecture?.obsidianNotePath, !stored.isEmpty, isPathInsideConfiguredNotesFolders(stored) {
            return stored
        }
        if let extracted = MarkdownSummaryRenderer.extractSummary(from: summaryText).vaultPath,
           !extracted.isEmpty,
           isPathInsideConfiguredNotesFolders(extracted) {
            return extracted
        }
        if lecture == nil,
           let saved = lastSavedNotePath,
           !saved.isEmpty,
           isPathInsideConfiguredNotesFolders(saved) {
            return saved
        }
        return nil
    }

    func materializeObsidianNoteIfNeeded(for lecture: LectureRecord?, summaryText: String) -> String? {
        let cleanedSummary = MarkdownSummaryRenderer.extractSummary(from: summaryText).markdown
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let notesText = notesView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedSummary.isEmpty || !notesText.isEmpty else { return nil }

        let vaultDir = URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: vaultDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        let titleRaw = noteTitleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = LectureDocumentExporter.sanitizeFileName(
            titleRaw.isEmpty ? (lecture?.displayTitle ?? "Lecture Note") : titleRaw,
            fallback: "Lecture Note"
        )
        var targetURL = vaultDir.appendingPathComponent("\(baseName).md")
        var suffix = 2
        while fm.fileExists(atPath: targetURL.path)
            || ((try? fm.attributesOfItem(atPath: targetURL.path)) != nil) {
            targetURL = vaultDir.appendingPathComponent("\(baseName) \(suffix).md")
            suffix += 1
        }

        var parts: [String] = []
        if !cleanedSummary.isEmpty {
            parts.append(cleanedSummary)
        }
        if !notesText.isEmpty {
            parts.append(cleanedSummary.isEmpty ? notesText : "## My Notes\n\n\(notesText)")
        }
        let body = parts.joined(separator: "\n\n") + "\n"
        do {
            try body.write(to: targetURL, atomically: true, encoding: .utf8)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
        } catch {
            return nil
        }

        if var rec = lecture {
            rec.obsidianNotePath = targetURL.path
            libraryStore.upsertLecture(rec)
        }
        lastSavedNotePath = targetURL.path
        setNoteActionButtonsEnabled(true)
        return targetURL.path
    }

    @objc private func openLastNote() {
        let lecture = selectedLectureID.flatMap { libraryStore.lecture(id: $0) }
        let summaryText = lastSummaryMarkdown.isEmpty ? (lecture.map { libraryStore.readSummary(for: $0) } ?? "") : lastSummaryMarkdown

        guard let path = resolveObsidianNotePath(for: lecture, summaryText: summaryText)
            ?? materializeObsidianNoteIfNeeded(for: lecture, summaryText: summaryText) else {
            setStatus("No saved note available to open.")
            return
        }

        lastSavedNotePath = path
        setNoteActionButtonsEnabled(true)

        if !NoteQuickOpen.openInDefaultApp(path: path) {
            _ = NoteQuickOpen.revealInFinder(path: path)
            setStatus("Could not open the note — revealed it in Finder.")
        }
    }

    @objc private func openLastNoteInObsidian() {
        let lecture = selectedLectureID.flatMap { libraryStore.lecture(id: $0) }
        let summaryText = lastSummaryMarkdown.isEmpty ? (lecture.map { libraryStore.readSummary(for: $0) } ?? "") : lastSummaryMarkdown

        guard let path = resolveObsidianNotePath(for: lecture, summaryText: summaryText)
            ?? materializeObsidianNoteIfNeeded(for: lecture, summaryText: summaryText) else {
            setStatus("No saved note available to open in Obsidian.")
            return
        }

        lastSavedNotePath = path
        setNoteActionButtonsEnabled(true)

        if !NoteQuickOpen.openInObsidian(path: path) {
            _ = NoteQuickOpen.openInDefaultApp(path: path)
            setStatus("Could not open Obsidian — opened the note in the default app.")
        }
    }

    @objc private func revealLastNoteInFinder() {
        if let path = lastSavedNotePath, isPathInsideConfiguredNotesFolders(path) {
            _ = NoteQuickOpen.revealInFinder(path: path)
            return
        }
        if let lecture = selectedLectureID.flatMap({ libraryStore.lecture(id: $0) }) {
            let summaryText = lastSummaryMarkdown.isEmpty ? libraryStore.readSummary(for: lecture) : lastSummaryMarkdown
            if let resolved = resolveObsidianNotePath(for: lecture, summaryText: summaryText) {
                lastSavedNotePath = resolved
                _ = NoteQuickOpen.revealInFinder(path: resolved)
                return
            }
            for candidate in [lecture.summaryFileName, lecture.notesFileName] {
                if let url = libraryStore.url(forFileName: candidate),
                   NoteQuickOpen.isSafeNoteFile(at: url) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                    return
                }
            }
        }
    }

    private func setNoteActionButtonsEnabled(_ enabled: Bool) {
        summaryInspectorView?.setNoteActionsEnabled(enabled, obsidianInstalled: NoteQuickOpen.isObsidianInstalled)
    }

    @objc private func openAudioPermissionGuideAction() {
        presentRecordingPermissionSheet(startRecordingAfterGrant: false)
    }

    private func presentSetupGuideWindow(_ controller: SetupGuideSheetController) {
        guard let setupWindow = controller.window else { return }
        setupGuideSheetController = controller
        setupWindow.center()
        setupWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func presentRecordingPermissionSheet(startRecordingAfterGrant: Bool) {
        if let existing = setupGuideSheetController?.window, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let controller = SetupGuideSheetController(
            mode: .recordingPermissionRequired(startRecordingAfterGrant: startRecordingAfterGrant)
        ) { [weak self] result in
            guard let self else { return }
            self.setupGuideSheetController = nil
            if case .permissionGranted(let shouldStart) = result, shouldStart {
                DispatchQueue.main.async {
                    self.startRecording()
                }
            }
        }
        presentSetupGuideWindow(controller)
    }

    private func promptForNotesFolderIfNeeded() {
        if SetupGuideLogic.shouldSuppressFirstRun(environment: ProcessInfo.processInfo.environment) {
            settings.hasChosenNotesFolder = true
            _ = settings.ensureNotesFolderExists()
            return
        }
        guard !settings.hasChosenNotesFolder else {
            _ = settings.ensureNotesFolderExists()
            return
        }

        let controller = SetupGuideSheetController(
            mode: .firstRunWelcome,
            defaultNotesFolderPath: AppSettings.defaultVaultPath
        ) { [weak self] result in
            guard let self else { return }
            self.setupGuideSheetController = nil
            switch result {
            case .completedFirstRun(let path):
                self.applyNotesFolder(path)
            case .chooseCustomNotesFolder:
                DispatchQueue.main.async {
                    self.chooseNotesFolderFromFirstRun()
                }
            case .permissionGranted, .dismissed:
                break
            }
        }
        presentSetupGuideWindow(controller)
    }

    private func chooseNotesFolderFromFirstRun() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = L10n.tr("common.select_folder")
        panel.directoryURL = NotesDestination.defaultFolderURL
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            if response == .OK, let url = panel.url {
                self.applyNotesFolder(url.path)
            } else {
                self.applyNotesFolder(AppSettings.defaultVaultPath)
            }
        }
    }

    private func applyNotesFolder(_ path: String) {
        let previous = settings.notesFolderPath
        settings.notesFolderPath = path
        settings.hasChosenNotesFolder = true
        _ = settings.ensureNotesFolderExists()
        syncLectureNotesIntoDestination(from: previous)
        updateSettingsWindowState()
        setStatus("Notes folder: \(settings.notesFolderPath)")
    }

    private func syncLectureNotesIntoDestination(from previousPath: String?) {
        let destination = URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)
        _ = settings.ensureNotesFolderExists()

        if let previousPath {
            let resolvedPrevious = NotesDestination.resolvedExistingPath(previousPath)
            if !resolvedPrevious.isEmpty, resolvedPrevious != destination.path {
                _ = NotesDestination.copyMarkdownNotes(
                    from: URL(fileURLWithPath: resolvedPrevious, isDirectory: true),
                    to: destination
                )
            }
            if previousPath != resolvedPrevious, previousPath != destination.path {
                _ = NotesDestination.copyMarkdownNotes(
                    from: URL(fileURLWithPath: previousPath, isDirectory: true),
                    to: destination
                )
            }
        }

        _ = NotesDestination.writeLectureNotes(lectureNoteExports(), to: destination)
        updateStoredNotePaths(in: destination)
    }

    private func lectureNoteExports() -> [NotesDestination.LectureNoteExport] {
        return libraryStore.lectures.compactMap { lecture in
            var contents = ""
            if let summaryURL = libraryStore.url(forFileName: lecture.summaryFileName),
               summaryURL.pathExtension.lowercased() == "md",
               let summaryFile = try? String(contentsOf: summaryURL, encoding: .utf8) {
                contents = summaryFile
            }
            if contents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let stored = lecture.obsidianNotePath,
               !stored.isEmpty,
               URL(fileURLWithPath: stored).deletingPathExtension().lastPathComponent == lecture.id,
               NoteQuickOpen.isSafeNoteFile(at: URL(fileURLWithPath: stored)),
               let existing = try? String(contentsOfFile: stored, encoding: .utf8) {
                contents = existing
            }
            if contents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                contents = NotesDestination.lectureNoteMarkdown(
                    summary: libraryStore.readSummary(for: lecture),
                    notes: libraryStore.readNotes(for: lecture),
                    transcript: libraryStore.readTranscript(for: lecture)
                )
            }
            let trimmed = contents.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }

            let fileName = NotesDestination.exportFileName(
                lectureID: lecture.id,
                title: LectureDocumentExporter.sanitizeFileName(lecture.displayTitle, fallback: lecture.id),
                storedPath: lecture.obsidianNotePath
            )
            return NotesDestination.LectureNoteExport(fileName: fileName, contents: trimmed)
        }
    }

    private func updateStoredNotePaths(in destination: URL) {
        for lecture in libraryStore.lectures {
            let fileName = NotesDestination.exportFileName(
                lectureID: lecture.id,
                title: LectureDocumentExporter.sanitizeFileName(lecture.displayTitle, fallback: lecture.id),
                storedPath: lecture.obsidianNotePath
            )
            let target = destination.appendingPathComponent(fileName)
            guard NoteQuickOpen.isSafeNoteFile(at: target) else { continue }
            if lecture.obsidianNotePath != target.path {
                var updated = lecture
                updated.obsidianNotePath = target.path
                libraryStore.upsertLecture(updated)
            }
        }
    }

    @objc private func exportCurrentLectureAction() {
        presentExportSheet(forLectureID: nil)
    }

    @objc private func exportCurrentLectureAsPDF() {
        exportCurrentLecture(format: .pdf)
    }

    @objc private func exportCurrentLectureAsWord() {
        exportCurrentLecture(format: .docx)
    }

    private func exportCurrentLecture(format: LectureExportFormat) {
        let payload = buildExportPayload(forLectureID: nil)
        var options = LectureExportOptions.defaultOptions(for: payload)
        options.format = format
        runSavePanelAndExport(payload: payload, options: options)
    }

    private func buildExportPayload(forLectureID targetLectureID: String?) -> LectureExportPayload {
        if let targetID = targetLectureID,
           targetID != selectedLectureID,
           let lecture = libraryStore.lecture(id: targetID) {
            let spaceName = lecture.spaceID.flatMap { id in
                libraryStore.spaces.first(where: { $0.id == id })?.name
            }
            return LectureExportPayload(
                title: lecture.displayTitle,
                spaceName: spaceName,
                date: lecture.createdAt,
                durationSeconds: lecture.durationSeconds > 0 ? lecture.durationSeconds : nil,
                notesMarkdown: libraryStore.readNotes(for: lecture),
                summaryMarkdown: libraryStore.readSummary(for: lecture),
                transcriptText: libraryStore.readTranscript(for: lecture),
                timedTranscriptSegments: loadPlaybackSegments(for: lecture)
            )
        }

        let currentLecture = selectedLectureID.flatMap { libraryStore.lecture(id: $0) }
        let spaceID = currentLecture?.spaceID ?? draftSpaceID
        let spaceName = spaceID.flatMap { id in
            libraryStore.spaces.first(where: { $0.id == id })?.name
        }
        let titleText = noteTitleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = titleText.isEmpty ? (currentLecture?.displayTitle ?? "Untitled lecture") : titleText
        let summaryText = lastSummaryMarkdown.isEmpty ? summaryView.string : lastSummaryMarkdown
        let segments = currentLecture.flatMap { loadPlaybackSegments(for: $0) }

        return LectureExportPayload(
            title: displayTitle,
            spaceName: spaceName,
            date: currentLecture?.createdAt ?? Date(),
            durationSeconds: (currentLecture?.durationSeconds ?? 0) > 0 ? currentLecture?.durationSeconds : nil,
            notesMarkdown: notesView.string,
            summaryMarkdown: summaryText,
            transcriptText: transcriptDrawerView.currentTranscript,
            timedTranscriptSegments: segments
        )
    }

    private func presentExportSheet(forLectureID targetLectureID: String?) {
        flushDisplayedEdits()
        if !window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        let payload = buildExportPayload(forLectureID: targetLectureID)
        let controller = LectureExportSheetController(payload: payload) { [weak self] options in
            self?.runSavePanelAndExport(payload: payload, options: options)
        }
        self.exportSheetController = controller
        let sheetWindow = controller.ensureWindowLoaded()
        window.beginSheet(sheetWindow) { [weak self] _ in
            self?.exportSheetController = nil
        }
    }

    private func runSavePanelAndExport(payload: LectureExportPayload, options: LectureExportOptions) {
        let selected = options.selectedAvailableSections(for: payload)
        guard !selected.isEmpty else {
            presentExportErrorAlert(LectureExportError.noSectionsSelected)
            return
        }

        let isSingleFile = options.combineIntoSingleDocument || selected.count == 1
        if isSingleFile {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [options.format.utType]
            panel.nameFieldStringValue = LectureDocumentExporter.suggestedFileName(
                payload: payload,
                options: options,
                singleSection: selected.count == 1 ? selected[0] : nil
            )
            panel.title = L10n.tr("export.save_panel.title", options.format.displayTitle)
            panel.canCreateDirectories = true
            panel.beginSheetModal(for: window) { [weak self] response in
                guard response == .OK, let destination = panel.url else { return }
                self?.performExportWrite(payload: payload, options: options, destination: destination)
            }
        } else {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = L10n.tr("export.open_panel.prompt")
            panel.title = L10n.tr("export.open_panel.title")
            panel.beginSheetModal(for: window) { [weak self] response in
                guard response == .OK, let folderURL = panel.url else { return }
                self?.performExportWrite(payload: payload, options: options, destination: folderURL)
            }
        }
    }

    private func performExportWrite(
        payload: LectureExportPayload,
        options: LectureExportOptions,
        destination: URL
    ) {
        do {
            let artifacts = try LectureDocumentExporter.exportDocuments(payload: payload, options: options)
            let writtenURLs = try LectureDocumentExporter.write(artifacts: artifacts, to: destination)
            if !writtenURLs.isEmpty {
                NSWorkspace.shared.activateFileViewerSelecting(writtenURLs)
            }
            if writtenURLs.count == 1 {
                setStatus("Exported \(writtenURLs[0].lastPathComponent).")
            } else {
                setStatus("Exported \(writtenURLs.count) files.")
            }
        } catch {
            presentExportErrorAlert(error)
        }
    }

    private func presentExportErrorAlert(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("alert.export_failed.title")
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: L10n.tr("common.ok"))
        alert.beginSheetModal(for: window)
    }

    @objc private func makeNote() {
        flushDisplayedEdits()
        if let editor = noteTitleField.currentEditor(), window.firstResponder === editor {
            window.makeFirstResponder(nil)
        }
        let targetLectureID = selectedLectureID
        let targetLecture = targetLectureID.flatMap { libraryStore.lecture(id: $0) }
        let targetRecordingURL = targetLecture.flatMap { libraryStore.url(forFileName: $0.audioFileName) } ?? recordingURL
        let hasRecordingFile = targetRecordingURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        guard let targetRecordingURL,
              hasRecordingFile,
              !busy,
              recorder == nil else {
            appendLiveLog("makeNote skipped: recording=\(targetRecordingURL?.path ?? "nil") exists=\(hasRecordingFile) busy=\(busy) recorder=\(recorder != nil) selected=\(selectedLectureID ?? "nil")")
            if let skipStatus = MainWindowLayout.makeNoteSkipStatus(
                hasRecordingFile: hasRecordingFile,
                isBusy: busy,
                isRecording: recorder != nil
            ) {
                setStatus(skipStatus)
            }
            return
        }
        let noteTitle = noteTitleField.stringValue
        let localeId = selectedLocaleIdentifier()
        let finalModel = ASRModelCatalog.shared.resolveEffectiveFinalModel(
            for: localeId,
            settings: settings,
            appleSupportedLocales: appleSupportedLocales
        )
        let template = selectedTemplate()
        let notesURL = saveScratchpadNotesIfNeeded()
        let transcriptPlan = resolveTranscriptURL(for: targetRecordingURL, localeId: localeId, model: finalModel)
        let hasExistingTranscript = transcriptPlan.reuseURL != nil
        let targetRecordID = targetLectureID ?? RecordingsStorageHelper.stem(for: targetRecordingURL)
        liveShowing = false
        busy = true
        activePipelineLectureID = targetRecordID
        lastServerActivityAt = Date()
        setStatus(hasExistingTranscript ? "Reusing transcript…" : "Transcribing (\(finalModel.shortName))…")
        updateMenuBar()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = self.runPipeline(
                recording: targetRecordingURL,
                title: noteTitle,
                localeId: localeId,
                model: finalModel,
                template: template,
                notesFileURL: notesURL
            )
            DispatchQueue.main.async {
                self.busy = false
                self.activePipelineLectureID = nil
                self.lastServerActivityAt = Date()
                let fm = FileManager.default
                if var record = self.libraryStore.lecture(id: targetRecordID) {
                    if let tURL = result.transcriptURL, fm.fileExists(atPath: tURL.path) {
                        record.transcriptFileName = tURL.lastPathComponent
                    }
                    if result.status == "Note saved." {
                        if let sURL = result.summaryURL, fm.fileExists(atPath: sURL.path) {
                            record.summaryFileName = sURL.lastPathComponent
                        }
                        if let notePath = result.notePath {
                            record.obsidianNotePath = notePath
                        }
                        record.localeIdentifier = localeId
                        record.modelID = finalModel.id
                        record.templateID = template.id
                        let trimmedTitle = noteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        let existingTitle = record.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        // Preserve any sidebar rename performed while summarization was running.
                        if existingTitle.isEmpty && !trimmedTitle.isEmpty {
                            record.title = trimmedTitle
                        }
                        record.updatedAt = Date()
                    }
                    self.libraryStore.upsertLecture(record)
                    self.libraryStore.invalidateSearchCache(forLectureID: record.id)
                }

                let stillSelected = (self.selectedLectureID == targetRecordID)
                    || (self.selectedLectureID == nil && targetLectureID == nil)
                if stillSelected {
                    if let notePath = result.notePath {
                        self.lastSavedNotePath = notePath
                        self.setNoteActionButtonsEnabled(true)
                        if result.status == "Note saved." {
                            self.showSummary(detail: result.detail, notePath: notePath)
                            if MainWindowLayout.shouldOpenSummaryAfterMakeNote(status: result.status, notePath: notePath) {
                                self.setSummaryInspectorOpen(true, animated: true)
                            }
                        }
                    } else {
                        self.showSummary(detail: result.detail, notePath: nil)
                        if MainWindowLayout.shouldOpenSummaryAfterMakeNote(status: result.status, notePath: nil) {
                            self.setSummaryInspectorOpen(true, animated: true)
                        }
                    }
                    if let tURL = result.transcriptURL,
                       let transcriptText = try? String(contentsOf: tURL, encoding: .utf8),
                       !transcriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let sidecar = TranscriptPlaybackSync.segmentsSidecarURL(forTranscriptURL: tURL)
                        let loadedSegments = TranscriptPlaybackSync.loadSegments(from: sidecar)
                        self.transcriptDrawerView.clearPlaybackHighlight()
                        self.setTranscript(transcriptText, isLive: false)
                        self.transcriptDrawerView.setTimedSegments(loadedSegments)
                        self.startWordAlignment(
                            forLectureID: targetRecordID,
                            transcript: transcriptText,
                            audioURL: targetRecordingURL,
                            durationHint: self.libraryStore.lecture(id: targetRecordID)?.durationSeconds ?? 0,
                            localeHint: localeId,
                            cacheURL: TranscriptWordAligner.wordsSidecarURL(forTranscriptURL: tURL)
                        )
                    }
                }
                if let notePath = result.notePath {
                    self.backgroundNotifier.notifyNoteSavedIfInBackground(
                        notePath: notePath,
                        isWindowVisible: self.window.isVisible && !self.window.isMiniaturized
                    )
                }
                self.updateSidebar()
                self.setStatus(result.status)
                self.updateMenuBar()
                self.refreshServerStatus()
                self.updateTranscriptEngineHeader()
            }
        }
    }

    private func uniqueSummaryURL(for recording: URL, templateID: String) -> URL {
        let base = recording.deletingPathExtension().path
        let first = URL(fileURLWithPath: "\(base).\(templateID).md")
        if !FileManager.default.fileExists(atPath: first.path) {
            return first
        }
        var index = 2
        while true {
            let candidate = URL(fileURLWithPath: "\(base).\(templateID)-\(index).md")
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }

    private func resolveTranscriptURL(for recording: URL, localeId: String, model: ASRModelSpec) -> (target: URL, reuseURL: URL?) {
        let base = recording.deletingPathExtension().path
        let catalog = ASRModelCatalog.shared
        let normalizedLocale = catalog.normalizedLanguageID(localeId)
        let sanitizedLocale = catalog.sanitizedFileComponent(normalizedLocale)
        let sanitizedModel = catalog.sanitizedFileComponent(model.id)
        let keyedURL = URL(fileURLWithPath: "\(base).\(sanitizedLocale).\(sanitizedModel).txt")
        let fm = FileManager.default
        if fm.fileExists(atPath: keyedURL.path) {
            return (keyedURL, keyedURL)
        }
        let legacyURL = URL(fileURLWithPath: "\(base).txt")
        let isDefaultModel = catalog.language(id: normalizedLocale)?.defaultModelId == model.id
        if isDefaultModel && fm.fileExists(atPath: legacyURL.path) {
            return (keyedURL, legacyURL)
        }
        return (keyedURL, nil)
    }

    private func cloudEnvironment(for model: ASRModelSpec) -> [String: String]? {
        guard model.isCloud, let provider = model.cloudProvider else { return nil }
        var env: [String: String] = [:]
        if let key = KeychainHelper.apiKey(for: provider), !key.isEmpty {
            env["LECTURE_NOTES_ASR_API_KEY"] = key
        }
        if provider == .customOpenAI {
            let baseURL = settings.customOpenAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let customModel = settings.customOpenAIModelID.trimmingCharacters(in: .whitespacesAndNewlines)
            if let validated = KeychainHelper.validateCustomOpenAIBaseURL(baseURL) {
                env["LECTURE_NOTES_CUSTOM_BASE_URL"] = validated.absoluteString
            }
            if !customModel.isEmpty {
                env["LECTURE_NOTES_CUSTOM_MODEL"] = customModel
            }
        }
        return env.isEmpty ? nil : env
    }

    private func runPipeline(
        recording: URL,
        title: String,
        localeId: String,
        model: ASRModelSpec,
        template: NoteTemplate,
        notesFileURL: URL?
    ) -> (status: String, detail: String, notePath: String?, summaryURL: URL?, transcriptURL: URL?) {
        let plan = resolveTranscriptURL(for: recording, localeId: localeId, model: model)
        let transcript = plan.reuseURL ?? plan.target
        let summary = uniqueSummaryURL(for: recording, templateID: template.id)

        if plan.reuseURL != nil {
            DispatchQueue.main.async { self.setStatus("Reusing transcript…") }
        } else {
            let env = cloudEnvironment(for: model)
            let transcribed = run(
                transcribePath,
                [recording.path, transcript.path, localeId, "--model", model.id],
                environment: env
            )
            if transcribed.code != 0 {
                return ("Transcription failed.", Self.redactSecret(transcribed.output, environment: env), nil, nil, nil)
            }
        }

        DispatchQueue.main.async { self.setStatus("Summarizing…") }
        var summarizeArgs = [transcript.path, summary.path, "--template", template.fileURL.path]
        if let notesFileURL {
            summarizeArgs.append(contentsOf: ["--notes", notesFileURL.path])
        }
        let summarized = run(summarizePath, summarizeArgs) { [weak self] line in
            if line.hasPrefix("Progress: ") {
                let message = String(line.dropFirst("Progress: ".count)).trimmingCharacters(in: .whitespaces)
                if !message.isEmpty {
                    DispatchQueue.main.async { self?.setStatus(message) }
                }
            }
        }
        if summarized.code != 0 {
            return ("Summary failed.", summarized.output + "\nTranscript:\n\(transcript.path)", nil, nil, transcript)
        }

        DispatchQueue.main.async { self.setStatus("Saving note…") }
        _ = settings.ensureNotesFolderExists()
        let vaultPath = settings.notesFolderPath
        var saveArgs = ["--vault", vaultPath, "--title", title]
        if let notesFileURL {
            saveArgs.append(contentsOf: ["--notes", notesFileURL.path])
        }
        saveArgs.append(contentsOf: ["--", summary.path, transcript.path])
        let saved = run(savePath, saveArgs)
        if saved.code != 0 {
            return ("Save failed.", saved.output, nil, summary, transcript)
        }
        let normalizedVaultPrefix = vaultPath.hasSuffix("/") ? vaultPath : vaultPath + "/"
        let notePath = saved.output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { $0.hasPrefix(normalizedVaultPrefix) && $0.hasSuffix(".md") }
        guard let notePath, let contents = try? String(contentsOfFile: notePath, encoding: .utf8) else {
            return ("Saved, but the note path was unclear.", saved.output, nil, summary, transcript)
        }
        return ("Note saved.", "\(notePath)\n\n\(contents)", notePath, summary, transcript)
    }

    static func redactSecret(_ text: String, environment: [String: String]?) -> String {
        guard !text.isEmpty,
              let secret = environment?["LECTURE_NOTES_ASR_API_KEY"],
              !secret.isEmpty else {
            return text
        }
        var output = text.replacingOccurrences(of: secret, with: "[redacted]")
        if secret.count >= 4 {
            let rfc3986Unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            var seen = Set<String>([secret])
            for allowed in [rfc3986Unreserved, CharacterSet.urlQueryAllowed, CharacterSet.alphanumerics] {
                if let encoded = secret.addingPercentEncoding(withAllowedCharacters: allowed),
                   encoded.count >= 4,
                   seen.insert(encoded).inserted {
                    output = output.replacingOccurrences(of: encoded, with: "[redacted]")
                }
            }
        }
        return output
    }

    final class PipeLineReader: @unchecked Sendable {
        private let queue = DispatchQueue(label: "com.tony.lecturenotes.pipe-line-reader")
        private var buffer = Data()
        private var finished = false
        private let onLine: (String) -> Void
        private let onEOF: (() -> Void)?

        init(onLine: @escaping (String) -> Void, onEOF: (() -> Void)? = nil) {
            self.onLine = onLine
            self.onEOF = onEOF
        }

        func append(_ data: Data) {
            let lines: [String] = queue.sync {
                guard !finished else { return [] }
                buffer.append(data)
                var extracted: [String] = []
                while let newlineIndex = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = buffer.subdata(in: 0..<newlineIndex)
                    buffer.removeSubrange(0...newlineIndex)
                    var line = String(decoding: lineData, as: UTF8.self)
                    if line.hasSuffix("\r") { line.removeLast() }
                    extracted.append(line)
                }
                return extracted
            }
            for line in lines {
                onLine(line)
            }
        }

        func finish() {
            let (remaining, shouldNotify): (String?, Bool) = queue.sync {
                guard !finished else { return (nil, false) }
                finished = true
                let tail: String?
                if !buffer.isEmpty {
                    var line = String(decoding: buffer, as: UTF8.self)
                    if line.hasSuffix("\r") { line.removeLast() }
                    buffer.removeAll(keepingCapacity: false)
                    tail = line
                } else {
                    tail = nil
                }
                return (tail, true)
            }
            guard shouldNotify else { return }
            if let remaining, !remaining.isEmpty {
                onLine(remaining)
            }
            onEOF?()
        }
    }

    private final class LineCollector: @unchecked Sendable {
        private let queue = DispatchQueue(label: "com.tony.lecturenotes.process-io")
        private var allData = Data()
        private var lineBuffer = Data()
        private let onLine: (String) -> Void

        init(onLine: @escaping (String) -> Void) {
            self.onLine = onLine
        }

        func append(_ data: Data) {
            let lines: [String] = queue.sync {
                allData.append(data)
                lineBuffer.append(data)
                var extracted: [String] = []
                while let newlineIndex = lineBuffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = lineBuffer.subdata(in: 0..<newlineIndex)
                    lineBuffer.removeSubrange(0...newlineIndex)
                    var line = String(decoding: lineData, as: UTF8.self)
                    if line.hasSuffix("\r") { line.removeLast() }
                    extracted.append(line)
                }
                return extracted
            }
            for line in lines {
                onLine(line)
            }
        }

        func finish() -> String {
            let (remaining, fullOutput): (String?, String) = queue.sync {
                let tail: String?
                if !lineBuffer.isEmpty {
                    var line = String(decoding: lineBuffer, as: UTF8.self)
                    if line.hasSuffix("\r") { line.removeLast() }
                    lineBuffer.removeAll(keepingCapacity: false)
                    tail = line
                } else {
                    tail = nil
                }
                return (tail, String(decoding: allData, as: UTF8.self))
            }
            if let remaining, !remaining.isEmpty {
                onLine(remaining)
            }
            return fullOutput
        }
    }

    private func sanitizedChildEnvironment(overrides: [String: String]? = nil) -> [String: String] {
        let current = ProcessInfo.processInfo.environment
        var clean: [String: String] = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin",
            "PYTHONNOUSERSITE": "1",
        ]
        for key in ["HOME", "TMPDIR", "USER", "LOGNAME", "LANG", "LC_ALL", "LC_CTYPE", "TERM"] {
            if let value = current[key] {
                clean[key] = value
            }
        }
        #if !WONDERNOTES_RELEASE
        clean[LectureNotesPaths.rootEnvironmentKey] = LectureNotesPaths.projectRootURL.path
        #endif
        if let overrides, !overrides.isEmpty {
            for (key, value) in overrides {
                clean[key] = value
            }
        }
        return clean
    }

    func run(
        _ launchPath: String,
        _ arguments: [String],
        environment: [String: String]? = nil,
        onLine: ((String) -> Void)? = nil
    ) -> (code: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.environment = sanitizedChildEnvironment(overrides: environment)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let procID = ObjectIdentifier(process)

        guard let onLine else {
            subprocessLock.withLock { activeSubprocesses[procID] = process }
            defer {
                _ = subprocessLock.withLock { activeSubprocesses.removeValue(forKey: procID) }
                try? pipe.fileHandleForReading.close()
                try? pipe.fileHandleForWriting.close()
            }
            do {
                try process.run()
            } catch {
                return (1, error.localizedDescription)
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(decoding: data, as: UTF8.self)
            return (process.terminationStatus, output)
        }

        let readHandle = pipe.fileHandleForReading
        let collector = LineCollector(onLine: onLine)
        let eofSemaphore = DispatchSemaphore(value: 0)
        readHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                eofSemaphore.signal()
            } else {
                collector.append(data)
            }
        }
        subprocessLock.withLock { activeSubprocesses[procID] = process }
        defer {
            _ = subprocessLock.withLock { activeSubprocesses.removeValue(forKey: procID) }
            readHandle.readabilityHandler = nil
            try? readHandle.close()
            try? pipe.fileHandleForWriting.close()
        }
        do {
            try process.run()
        } catch {
            return (1, error.localizedDescription)
        }
        process.waitUntilExit()
        _ = eofSemaphore.wait(timeout: .now() + 2.0)
        let output = collector.finish()
        return (process.terminationStatus, output)
    }

    private func loadLanguageOptions() {
        Task { @MainActor [weak self] in
            let supportedIds = Set((await SpeechTranscriber.supportedLocales).map { $0.identifier })
            self?.appleSupportedLocales = supportedIds
            self?.populateLanguagePopup(supportedIds: supportedIds)
        }
    }

    private func populateLanguagePopup(supportedIds: Set<String>) {
        if !supportedIds.isEmpty {
            appleSupportedLocales = supportedIds
        }
        let catalog = ASRModelCatalog.shared
        let saved = catalog.normalizedLanguageID(settings.defaultLocaleIdentifier)
        let pinnedIDs = settings.pinnedLanguageIDs
        var options: [SettingsLanguageChoice] = []

        for rawID in pinnedIDs {
            let norm = catalog.normalizedLanguageID(rawID)
            if let lang = catalog.language(id: norm),
               !options.contains(where: { $0.localeIdentifier == lang.id }) {
                options.append(SettingsLanguageChoice(title: lang.title, localeIdentifier: lang.id))
            }
        }
        if options.isEmpty {
            for lang in catalog.languages where lang.pinnedByDefault {
                options.append(SettingsLanguageChoice(title: lang.title, localeIdentifier: lang.id))
            }
        }
        if options.isEmpty {
            options = [SettingsLanguageChoice(title: "English", localeIdentifier: defaultLocaleIdentifier)]
        }

        availableLanguageChoices = options

        languagePopup.removeAllItems()
        for option in options {
            let item = NSMenuItem(title: option.title, action: nil, keyEquivalent: "")
            item.representedObject = option.localeIdentifier
            languagePopup.menu?.addItem(item)
        }
        languagePopup.menu?.addItem(.separator())
        let manageItem = NSMenuItem(title: L10n.tr("settings.engines.manage_languages"), action: nil, keyEquivalent: "")
        manageItem.representedObject = manageLanguagesSentinel
        languagePopup.menu?.addItem(manageItem)

        if let idx = options.firstIndex(where: { $0.localeIdentifier == saved }) {
            languagePopup.selectItem(at: idx)
        } else if let idx = options.firstIndex(where: { $0.localeIdentifier == defaultLocaleIdentifier }) {
            languagePopup.selectItem(at: idx)
        } else {
            languagePopup.selectItem(at: 0)
        }
        persistSelectedLanguage()
        languagePopup.invalidateIntrinsicContentSize()
        populateModelPopup(for: selectedLocaleIdentifier())
        updateSettingsWindowState()
    }

    private func populateModelPopup(for languageID: String) {
        let catalog = ASRModelCatalog.shared
        let normalizedLang = catalog.normalizedLanguageID(languageID)
        let configuredProviders = KeychainHelper.configuredProviders()
        let compatible = catalog.models(compatibleWith: normalizedLang, appleSupportedLocales: appleSupportedLocales)
        let readyLocalModels = compatible.filter { model in
            model.isLocal && catalog.isModelInstalled(
                model,
                appleSupportedLocales: appleSupportedLocales,
                localeID: normalizedLang
            )
        }
        let readyCloudModels = compatible.filter { model in
            guard model.isCloud, let provider = model.cloudProvider else { return false }
            return isCloudProviderReady(provider, configuredProviders: configuredProviders)
        }

        modelPopup.autoenablesItems = false
        modelPopup.menu?.autoenablesItems = false
        modelPopup.removeAllItems()

        func addItem(for model: ASRModelSpec) {
            let item = NSMenuItem(title: model.shortName, action: nil, keyEquivalent: "")
            item.representedObject = model.id
            modelPopup.menu?.addItem(item)
        }

        for model in readyLocalModels {
            addItem(for: model)
        }
        if !readyLocalModels.isEmpty && !readyCloudModels.isEmpty {
            modelPopup.menu?.addItem(.separator())
        }
        for model in readyCloudModels {
            addItem(for: model)
        }

        let hasReadyModel = !readyLocalModels.isEmpty || !readyCloudModels.isEmpty
        if !hasReadyModel {
            let placeholder = NSMenuItem(title: L10n.tr("models.none_ready"), action: nil, keyEquivalent: "")
            placeholder.isEnabled = false
            modelPopup.menu?.addItem(placeholder)
        }

        modelPopup.menu?.addItem(.separator())
        let manageItem = NSMenuItem(title: L10n.tr("models.manage"), action: nil, keyEquivalent: "")
        manageItem.representedObject = manageModelsSentinel
        modelPopup.menu?.addItem(manageItem)

        let effective = catalog.resolveEffectiveFinalModel(
            for: normalizedLang,
            settings: settings,
            appleSupportedLocales: appleSupportedLocales
        )
        let savedID = settings.selectedModelID(for: normalizedLang)
        let modelItems = (modelPopup.menu?.items ?? []).filter { item in
            guard item.isEnabled, let id = item.representedObject as? String else { return false }
            return id != manageModelsSentinel
        }
        if let savedID, let match = modelItems.first(where: { ($0.representedObject as? String) == savedID }) {
            modelPopup.select(match)
        } else if let fallbackMatch = modelItems.first(where: { ($0.representedObject as? String) == effective.id }) {
            modelPopup.select(fallbackMatch)
        } else if let firstReady = modelItems.first {
            modelPopup.select(firstReady)
        } else if let placeholder = modelPopup.menu?.items.first {
            modelPopup.select(placeholder)
        }
        modelPopup.invalidateIntrinsicContentSize()
    }

    private func isCloudProviderReady(_ provider: CloudASRProvider, configuredProviders: Set<CloudASRProvider>) -> Bool {
        guard configuredProviders.contains(provider) else { return false }
        if provider == .customOpenAI {
            let hasBase = !settings.customOpenAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasModel = !settings.customOpenAIModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasBase && hasModel
        }
        return true
    }

    @objc private func modelChanged() {
        let localeId = selectedLocaleIdentifier()
        let catalog = ASRModelCatalog.shared
        guard let modelID = modelPopup.selectedItem?.representedObject as? String else {
            return
        }
        if modelID == manageModelsSentinel {
            populateModelPopup(for: localeId)
            openSettings(section: .engines)
            return
        }
        guard let model = catalog.model(id: modelID) else {
            return
        }

        settings.setSelectedModelID(model.id, for: localeId)
        populateModelPopup(for: localeId)
        updateSettingsWindowState()
    }

    @objc private func languageChanged() {
        if let selected = languagePopup.selectedItem?.representedObject as? String,
           selected == manageLanguagesSentinel {
            selectLanguage(localeIdentifier: settings.defaultLocaleIdentifier)
            openSettings(section: .engines)
            settingsWindowController?.openManageLanguagesSheet()
            return
        }
        persistSelectedLanguage()
        populateModelPopup(for: selectedLocaleIdentifier())
        updateSettingsWindowState()
    }

    private func selectedLocaleIdentifier() -> String {
        if let id = languagePopup.selectedItem?.representedObject as? String,
           id != manageLanguagesSentinel,
           !id.isEmpty {
            return ASRModelCatalog.shared.normalizedLanguageID(id)
        }
        return ASRModelCatalog.shared.normalizedLanguageID(settings.defaultLocaleIdentifier)
    }

    private func persistSelectedLanguage() {
        settings.defaultLocaleIdentifier = selectedLocaleIdentifier()
    }

    private func selectLanguage(localeIdentifier: String) {
        let normalized = ASRModelCatalog.shared.normalizedLanguageID(localeIdentifier)
        for idx in 0..<languagePopup.numberOfItems {
            if let id = languagePopup.item(at: idx)?.representedObject as? String,
               id != manageLanguagesSentinel,
               ASRModelCatalog.shared.normalizedLanguageID(id) == normalized {
                languagePopup.selectItem(at: idx)
                break
            }
        }
        settings.defaultLocaleIdentifier = normalized
        populateModelPopup(for: normalized)
    }

    // MARK: - Templates

    private func reloadTemplates() {
        TemplateStore.ensureBuiltInTemplates()
        templates = TemplateStore.loadTemplates()
        let desiredID = settings.defaultTemplateID

        templatePopup.removeAllItems()
        for template in templates {
            let item = NSMenuItem(title: template.name, action: nil, keyEquivalent: "")
            item.representedObject = template.id
            templatePopup.menu?.addItem(item)
        }
        templatePopup.menu?.addItem(.separator())
        let openItem = NSMenuItem(title: L10n.tr("common.open_templates_folder"), action: nil, keyEquivalent: "")
        openItem.representedObject = openTemplatesFolderSentinel
        templatePopup.menu?.addItem(openItem)

        restoreSelectedTemplateInPopup(preferredID: desiredID)
        persistSelectedTemplate()
        templatePopup.invalidateIntrinsicContentSize()
        bottomPillView?.updateTemplates(templates, selectedID: currentSelectedTemplateID())
        updateSettingsWindowState()
    }

    private func currentSelectedTemplateID() -> String {
        if let id = templatePopup.selectedItem?.representedObject as? String,
           id != openTemplatesFolderSentinel,
           !id.isEmpty {
            return id
        }
        return settings.defaultTemplateID
    }

    private func openTemplatesFolder() {
        TemplateStore.ensureBuiltInTemplates()
        NSWorkspace.shared.open(TemplateStore.defaultDirectory)
        restoreSelectedTemplateInPopup()
    }

    private func selectTemplate(id: String) {
        if let idx = templates.firstIndex(where: { $0.id == id }) {
            templatePopup.selectItem(at: idx)
        }
        settings.defaultTemplateID = id
        bottomPillView?.updateTemplates(templates, selectedID: id)
        updateSettingsWindowState()
    }

    private func selectTemplateAndRegenerate(id: String) {
        selectTemplate(id: id)
        makeNote()
    }

    private func restoreSelectedTemplateInPopup(preferredID: String? = nil) {
        let desiredID = preferredID ?? settings.defaultTemplateID
        if let idx = templates.firstIndex(where: { $0.id == desiredID }) {
            templatePopup.selectItem(at: idx)
        } else if let idx = templates.firstIndex(where: { $0.id == TemplateStore.defaultTemplateID }) {
            templatePopup.selectItem(at: idx)
        } else if !templates.isEmpty {
            templatePopup.selectItem(at: 0)
        }
    }

    @objc private func templateChanged() {
        if let selected = templatePopup.selectedItem?.representedObject as? String,
           selected == openTemplatesFolderSentinel {
            openTemplatesFolder()
            return
        }
        persistSelectedTemplate()
        bottomPillView?.updateTemplates(templates, selectedID: currentSelectedTemplateID())
        updateSettingsWindowState()
    }

    private func persistSelectedTemplate() {
        if let id = templatePopup.selectedItem?.representedObject as? String,
           id != openTemplatesFolderSentinel,
           !id.isEmpty {
            settings.defaultTemplateID = id
        }
    }

    private func selectedTemplate() -> NoteTemplate {
        TemplateStore.ensureBuiltInTemplates()
        let latest = TemplateStore.loadTemplates()
        if !latest.isEmpty {
            templates = latest
        }
        let selectedID = templatePopup.selectedItem?.representedObject as? String
        let desiredID = (selectedID != nil && selectedID != openTemplatesFolderSentinel ? selectedID : nil)
            ?? settings.defaultTemplateID
        if let match = templates.first(where: { $0.id == desiredID }) {
            return match
        }
        if let fallback = templates.first(where: { $0.id == TemplateStore.defaultTemplateID }) {
            return fallback
        }
        if let first = templates.first {
            return first
        }
        return NoteTemplate(
            id: TemplateStore.defaultTemplateID,
            name: "Concise Summary",
            fileURL: TemplateStore.defaultDirectory.appendingPathComponent("\(TemplateStore.defaultTemplateID).md"),
            body: "# Summary\n\n# Main points"
        )
    }

    // MARK: - Notes Canvas, Transcript Pane, Summary Inspector, Engine Popover & Scratchpad Notes

    private func updateNotesCanvasChrome() {
        notesScroll.isHidden = false
        notesMetaRightStack.isHidden = false
        notesMetaSpacingConstraint?.isActive = true
        updateNotesPlaceholderVisibility()
        summaryInspectorView?.setSummaryMarkdownEmpty(lastSummaryMarkdown.isEmpty)
        applyEditingToolbarMode()
    }

    private func setEditingToolbarMode(_ mode: EditingToolbarMode) {
        settings.editingToolbarMode = mode
        applyEditingToolbarMode()
        settingsWindowController?.refreshEditingToolbarPreferences()
    }

    private func applyEditingToolbarPreferences(_ prefs: EditingToolbarPreferences) {
        settings.editingToolbarPreferences = prefs
        applyEditingToolbarMode()
    }

    private func applyEditingToolbarMode() {
        let prefs = settings.editingToolbarPreferences
        let showTop = prefs.mode == .top
        let enableFloating = prefs.mode == .following || (prefs.mode == .top && prefs.alsoShowFloatingOnSelection)
        editingToolbarContainer?.isHidden = !showTop
        editingToolbarTopConstraint?.constant = showTop ? 10 : 0
        editingToolbarHeightConstraint?.constant = showTop ? MarkdownEditingToolbarView.barHeight : 0
        editingToolbarView?.applyPreferences(prefs)
        notesView?.floatingSelectionToolbarEnabled = enableFloating
        notesView?.defaultHighlightColor = ObsidianMarkdownEngine.HighlightColor(rawValue: prefs.defaultHighlightColorRaw) ?? .defaultYellow
        if showTop, let notesView {
            editingToolbarView?.updateActiveState(
                notesView.currentActiveFormatState(),
                canUndo: notesView.undoManager?.canUndo ?? false,
                canRedo: notesView.undoManager?.canRedo ?? false
            )
        }
    }

    @objc private func showToolbarModeMenuFromHeader(_ sender: NSButton) {
        let menu = NSMenu()
        let currentMode = settings.editingToolbarMode
        for mode in EditingToolbarMode.allCases {
            let item = NSMenuItem(
                title: mode.displayTitle,
                action: #selector(selectToolbarModeFromHeaderMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == currentMode) ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let prefsItem = NSMenuItem(
            title: L10n.tr("notes.toolbar_preferences"),
            action: #selector(openEditingToolbarSettingsAction),
            keyEquivalent: ""
        )
        prefsItem.target = self
        menu.addItem(prefsItem)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func selectToolbarModeFromHeaderMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = EditingToolbarMode(rawValue: raw) else { return }
        setEditingToolbarMode(mode)
    }

    @objc private func openEditingToolbarSettingsAction() {
        openSettings(section: .editingToolbar)
    }

    private func updateNotesPlaceholderVisibility() {
        let isEmpty = notesView.string.isEmpty
        notesPlaceholderLabel.isHidden = !isEmpty
        copyNotesMarkdownButton?.isEnabled = !isEmpty
    }

    private func updateNotesSavedLabel() {
        let showAutoSaved = MainWindowLayout.notesHeaderShowsAutoSavedLabel(hasSavedNotes: hasSavedScratchpadNotes)
        notesSavedLabel.isHidden = !showAutoSaved
        if showAutoSaved {
            notesSavedLabel.stringValue = L10n.tr("notes.auto_saved")
            notesSavedLabel.textColor = .secondaryLabelColor
        } else if MainWindowLayout.notesHeaderShowsReadyLabel {
            notesSavedLabel.stringValue = L10n.tr("status.ready_short")
            notesSavedLabel.textColor = .tertiaryLabelColor
            notesSavedLabel.isHidden = false
        } else {
            notesSavedLabel.stringValue = ""
        }
    }

    @objc private func toggleNotesEditingMode() {
        notesView?.toggleEditingMode()
    }

    private func updateNotesModeButton(_ mode: ObsidianMarkdownNotesTextView.EditingMode) {
        notesModeToggleButton?.setModeTitle(mode == .livePreview ? L10n.tr("notes.mode.live") : L10n.tr("notes.mode.source"))
    }

    private func applySidebarWidth(_ proposed: CGFloat, persist: Bool) {
        let windowWidth = window.contentView?.bounds.width ?? window.frame.width
        let otherWidth = occupiedTranscriptWidth + (isSummaryOpen ? summaryWidthConstraint.constant : 0)
        let clamped = WindowFrameHelper.clampedPaneWidth(
            proposed: proposed,
            windowWidth: windowWidth,
            otherOpenPaneWidth: otherWidth,
            minCanvasWidth: occupiedCanvasMinWidth,
            minPaneWidth: Self.minSidebarWidth,
            maxPaneWidth: Self.maxSidebarWidth
        )
        currentSidebarWidth = clamped
        if isSidebarOpen {
            sidebarWidthConstraint.constant = clamped
        }
        if persist {
            UserDefaults.standard.set(Double(clamped), forKey: Self.sidebarWidthDefaultsKey)
        }
    }

    @objc private func toggleSpacesSidebar() {
        setSpacesSidebarOpen(!isSidebarOpen, animated: true)
    }

    private func setSpacesSidebarOpen(_ opening: Bool, animated: Bool) {
        guard opening != isSidebarOpen else { return }
        isSidebarOpen = opening
        UserDefaults.standard.set(opening, forKey: Self.showSidebarDefaultsKey)

        let otherOpenWidth = occupiedTranscriptWidth + (isSummaryOpen ? summaryWidthConstraint.constant : 0)
        let toggleWidth = opening ? currentSidebarWidth : sidebarWidthConstraint.constant
        let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let nextFrame = WindowFrameHelper.clampedFrameForSideToggle(
            currentFrame: window.frame,
            opening: opening,
            paneWidth: toggleWidth,
            otherOpenPaneWidth: otherOpenWidth,
            minCanvasWidth: occupiedCanvasMinWidth,
            visibleFrame: visibleFrame,
            anchorRightEdge: true
        )
        window.minSize = NSSize(
            width: MainWindowLayout.minWindowWidth(
                sidebarOpen: opening,
                minSidebarWidth: Self.minSidebarWidth,
                summaryOpen: isSummaryOpen,
                paneMode: paneMode
            ),
            height: Self.minWindowHeight
        )
        spacesSidebarView.isHidden = !opening
        sidebarResizeHandle.isHidden = !opening
        sidebarWidthConstraint.constant = opening
            ? WindowFrameHelper.clampedPaneWidth(
                proposed: currentSidebarWidth,
                windowWidth: nextFrame.width,
                otherOpenPaneWidth: otherOpenWidth,
                minCanvasWidth: occupiedCanvasMinWidth,
                minPaneWidth: Self.minSidebarWidth,
                maxPaneWidth: Self.maxSidebarWidth
            )
            : 0
        sidebarToggleButton.isActiveHighlight = opening
        window.setFrame(nextFrame, display: true, animate: animated)
    }

    @objc private func findInSpacesAction() {
        if settingsWindowController?.window?.isKeyWindow == true {
            settingsWindowController?.focusSearchField()
            return
        }
        flushDisplayedEdits()
        if !isSidebarOpen {
            setSpacesSidebarOpen(true, animated: false)
        }
        presentSearchBoard()
    }

    private var occupiedTranscriptWidth: CGFloat {
        guard MainWindowLayout.showsTranscript(in: paneMode) else { return 0 }
        if MainWindowLayout.showsNotes(in: paneMode) {
            return drawerWidthConstraint.isActive ? drawerWidthConstraint.constant : currentDrawerWidth
        }
        return max(transcriptDrawerView.bounds.width, Self.minDrawerWidth)
    }

    private var occupiedCanvasMinWidth: CGFloat {
        if MainWindowLayout.showsNotes(in: paneMode) {
            return Self.minCanvasWidth
        }
        if MainWindowLayout.showsTranscript(in: paneMode) {
            return Self.minDrawerWidth
        }
        return Self.minCanvasWidth
    }

    private func applyPaneModeLayout() {
        let showNotes = MainWindowLayout.showsNotes(in: paneMode)
        let showTranscript = MainWindowLayout.showsTranscript(in: paneMode)
        canvasPane.isHidden = !showNotes
        transcriptDrawerView.isHidden = !showTranscript
        canvasCollapsedWidthConstraint.isActive = !showNotes
        let pinTranscriptToSidebar = MainWindowLayout.transcriptAttachesToSidebar(in: paneMode)
        transcriptLeadingToCanvasConstraint.isActive = !pinTranscriptToSidebar
        transcriptLeadingToSidebarConstraint.isActive = pinTranscriptToSidebar
        isDrawerOpen = showTranscript

        if showNotes && showTranscript {
            drawerWidthConstraint.constant = currentDrawerWidth
            drawerWidthConstraint.isActive = true
            drawerResizeHandle.isHidden = false
        } else if showTranscript {
            drawerWidthConstraint.isActive = false
            drawerResizeHandle.isHidden = true
        } else {
            drawerWidthConstraint.constant = 0
            drawerWidthConstraint.isActive = true
            drawerResizeHandle.isHidden = true
        }

        bottomPillCenterXConstraint.isActive = false
        bottomPillLeadingConstraint.isActive = false
        bottomPillTrailingConstraint.isActive = false
        let pillHost: NSView = showNotes ? canvasPane : transcriptDrawerView
        bottomPillCenterXConstraint = bottomPillView.centerXAnchor.constraint(equalTo: pillHost.centerXAnchor)
        bottomPillCenterXConstraint.priority = .defaultHigh
        bottomPillLeadingConstraint = bottomPillView.leadingAnchor.constraint(greaterThanOrEqualTo: pillHost.leadingAnchor, constant: 16)
        bottomPillTrailingConstraint = bottomPillView.trailingAnchor.constraint(lessThanOrEqualTo: pillHost.trailingAnchor, constant: -16)
        NSLayoutConstraint.activate([
            bottomPillCenterXConstraint,
            bottomPillLeadingConstraint,
            bottomPillTrailingConstraint,
        ])

        paneModeSwitch.select(paneMode)
        window.minSize = NSSize(
            width: MainWindowLayout.minWindowWidth(
                sidebarOpen: isSidebarOpen,
                minSidebarWidth: Self.minSidebarWidth,
                summaryOpen: isSummaryOpen,
                paneMode: paneMode
            ),
            height: Self.minWindowHeight
        )
    }

    private func setPaneMode(_ mode: MainWindowLayout.PaneMode) {
        paneMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.paneModeDefaultsKey)
        applyPaneModeLayout()
    }

    private func applyDrawerWidth(_ proposed: CGFloat, persist: Bool) {
        guard paneMode == .both else { return }
        let windowWidth = window.contentView?.bounds.width ?? window.frame.width
        let otherWidth = (isSidebarOpen ? sidebarWidthConstraint.constant : 0)
            + (isSummaryOpen ? summaryWidthConstraint.constant : 0)
        let clamped = WindowFrameHelper.clampedPaneWidth(
            proposed: proposed,
            windowWidth: windowWidth,
            otherOpenPaneWidth: otherWidth,
            minCanvasWidth: Self.minCanvasWidth,
            minPaneWidth: Self.minDrawerWidth,
            maxPaneWidth: Self.maxDrawerWidth
        )
        currentDrawerWidth = clamped
        drawerWidthConstraint.constant = clamped
        if persist {
            UserDefaults.standard.set(Double(clamped), forKey: Self.drawerWidthDefaultsKey)
        }
    }

    private func applySummaryWidth(_ proposed: CGFloat, persist: Bool) {
        let windowWidth = window.contentView?.bounds.width ?? window.frame.width
        let otherWidth = (isSidebarOpen ? sidebarWidthConstraint.constant : 0) + occupiedTranscriptWidth
        let clamped = WindowFrameHelper.clampedPaneWidth(
            proposed: proposed,
            windowWidth: windowWidth,
            otherOpenPaneWidth: otherWidth,
            minCanvasWidth: occupiedCanvasMinWidth,
            minPaneWidth: Self.minSummaryWidth,
            maxPaneWidth: Self.maxSummaryWidth
        )
        currentSummaryWidth = clamped
        if isSummaryOpen {
            summaryWidthConstraint.constant = clamped
        }
        if persist {
            UserDefaults.standard.set(Double(clamped), forKey: Self.summaryWidthDefaultsKey)
        }
    }

    @objc private func toggleSummaryInspector() {
        setSummaryInspectorOpen(!isSummaryOpen, animated: true)
    }

    private func clampMainWindowToVisibleScreen() {
        guard let window else { return }
        let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        window.maxSize = NSSize(width: visibleFrame.width, height: visibleFrame.height)
        var frame = window.frame
        var changed = false
        if frame.width > visibleFrame.width {
            frame.size.width = visibleFrame.width
            changed = true
        }
        if frame.height > visibleFrame.height {
            frame.size.height = visibleFrame.height
            changed = true
        }
        if frame.maxX > visibleFrame.maxX {
            frame.origin.x = visibleFrame.maxX - frame.width
            changed = true
        }
        if frame.minX < visibleFrame.minX {
            frame.origin.x = visibleFrame.minX
            changed = true
        }
        if frame.maxY > visibleFrame.maxY {
            frame.origin.y = visibleFrame.maxY - frame.height
            changed = true
        }
        if frame.minY < visibleFrame.minY {
            frame.origin.y = visibleFrame.minY
            changed = true
        }
        if changed {
            window.setFrame(frame, display: true)
        }
    }

    private func setSummaryInspectorOpen(_ opening: Bool, animated: Bool) {
        guard opening != isSummaryOpen else { return }
        if opening {
            windowWidthBeforeSummaryOpen = window.frame.width
            windowOriginBeforeSummaryOpen = window.frame.origin
        }
        isSummaryOpen = opening

        let otherOpenWidth = (isSidebarOpen ? sidebarWidthConstraint.constant : 0) + occupiedTranscriptWidth
        let toggleSummaryWidth = opening ? currentSummaryWidth : summaryWidthConstraint.constant
        let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var nextFrame = WindowFrameHelper.clampedFrameForSideToggle(
            currentFrame: window.frame,
            opening: opening,
            paneWidth: toggleSummaryWidth,
            otherOpenPaneWidth: otherOpenWidth,
            minCanvasWidth: occupiedCanvasMinWidth,
            visibleFrame: visibleFrame,
            anchorRightEdge: false
        )
        if !opening, let previousWidth = windowWidthBeforeSummaryOpen {
            nextFrame.size.width = min(previousWidth, visibleFrame.width)
            if let previousOrigin = windowOriginBeforeSummaryOpen {
                nextFrame.origin.x = previousOrigin.x
            }
            if nextFrame.maxX > visibleFrame.maxX {
                nextFrame.origin.x = visibleFrame.maxX - nextFrame.width
            }
            if nextFrame.minX < visibleFrame.minX {
                nextFrame.origin.x = visibleFrame.minX
            }
            windowWidthBeforeSummaryOpen = nil
            windowOriginBeforeSummaryOpen = nil
        }
        window.minSize = NSSize(
            width: MainWindowLayout.minWindowWidth(
                sidebarOpen: isSidebarOpen,
                minSidebarWidth: Self.minSidebarWidth,
                summaryOpen: opening,
                paneMode: paneMode
            ),
            height: Self.minWindowHeight
        )
        summaryInspectorView.isHidden = !opening
        summaryResizeHandle.isHidden = !opening
        summaryWidthConstraint.constant = opening
            ? WindowFrameHelper.clampedPaneWidth(
                proposed: currentSummaryWidth,
                windowWidth: nextFrame.width,
                otherOpenPaneWidth: otherOpenWidth,
                minCanvasWidth: occupiedCanvasMinWidth,
                minPaneWidth: Self.minSummaryWidth,
                maxPaneWidth: Self.maxSummaryWidth
            )
            : 0
        summaryInspectorButton.isActiveHighlight = opening
        window.maxSize = NSSize(width: visibleFrame.width, height: visibleFrame.height)
        window.setFrame(nextFrame, display: true, animate: animated)
        clampMainWindowToVisibleScreen()
        windowDidResize(Notification(name: NSWindow.didResizeNotification, object: window))
    }

    @objc private func toggleEnginePopover() {
        if enginePopover.isShown {
            enginePopover.performClose(nil)
            engineButton.isActiveHighlight = false
        } else {
            updateEnginePopoverState()
            engineButton.isActiveHighlight = true
            enginePopover.show(relativeTo: engineButton.bounds, of: engineButton, preferredEdge: .maxY)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        engineButton.isActiveHighlight = false
    }

    @objc private func copyNotesMarkdown() {
        let text = notesView.string
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)

        copyNotesResetWorkItem?.cancel()
        if MainWindowLayout.notesHeaderShowsCopyMarkdownChip {
            copyNotesMarkdownButton.setChipTitle(L10n.tr("common.copied"), symbol: "checkmark", tint: MainWindowTheme.stateSaved)
            let work = DispatchWorkItem { [weak self] in
                self?.copyNotesMarkdownButton.setChipTitle(L10n.tr("summary.copy_md"), symbol: "doc.on.doc")
            }
            copyNotesResetWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
        }
        setStatus(L10n.tr("status.copied_notes_md"))
    }

    @objc private func copySummaryMarkdown() {
        let text = lastSummaryMarkdown.isEmpty ? summaryView.string : lastSummaryMarkdown
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)

        copyResetWorkItem?.cancel()
        summaryInspectorView.setCopyMarkdownTitle(L10n.tr("common.copied"))
        let work = DispatchWorkItem { [weak self] in
            self?.summaryInspectorView.setCopyMarkdownTitle(L10n.tr("summary.copy_md"))
        }
        copyResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func showSummary(detail: String, notePath: String?) {
        let extracted = MarkdownSummaryRenderer.extractSummary(from: detail)
        let resolvedPath = notePath ?? extracted.vaultPath
        lastSummaryMarkdown = extracted.markdown
        if let resolvedPath, FileManager.default.fileExists(atPath: resolvedPath) {
            lastSavedNotePath = resolvedPath
            setNoteActionButtonsEnabled(true)
        }
        let rendered = MarkdownSummaryRenderer.render(markdown: extracted.markdown, vaultPath: resolvedPath)
        summaryView.textStorage?.setAttributedString(rendered)
        summaryView.scrollToBeginningOfDocument(nil)
        summaryInspectorView.setCopyMarkdownEnabled(!extracted.markdown.isEmpty)
        summaryInspectorView.setSummaryMarkdownEmpty(extracted.markdown.isEmpty)
        summaryInspectorView.setSavedPath(resolvedPath)
    }

    private func clearSummaryDisplay() {
        lastSavedNotePath = nil
        lastSummaryMarkdown = ""
        summaryView.textStorage?.setAttributedString(NSAttributedString(string: ""))
        summaryInspectorView.setCopyMarkdownEnabled(false)
        setNoteActionButtonsEnabled(false)
        summaryInspectorView.setSummaryMarkdownEmpty(true)
        summaryInspectorView.setSavedPath(nil)
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard textView === summaryView else { return false }
        let url: URL?
        if let linkURL = link as? URL {
            url = linkURL
        } else if let linkString = link as? String {
            url = URL(string: linkString)
        } else {
            url = nil
        }
        if let url, let seconds = MarkdownSummaryRenderer.seconds(fromSeekURL: url) {
            seekAudio(to: seconds)
            return true
        }
        return false
    }

    private func seekAudio(to seconds: TimeInterval) {
        if audioPlayerBar.currentAudioURL != nil {
            audioPlayerBar.seek(to: seconds, autoPlay: true)
            return
        }
        if let lecture = currentDisplayedLecture(),
           let audioURL = libraryStore.url(forFileName: lecture.audioFileName),
           FileManager.default.fileExists(atPath: audioURL.path) {
            audioPlayerBar.load(audioURL: audioURL, durationHint: lecture.durationSeconds)
            showAudioPlayerBar()
            audioPlayerBar.seek(to: seconds, autoPlay: true)
        }
    }

    private func showAudioPlayerBar() {
        audioBarTopConstraint.constant = 10
        audioBarHeightConstraint.constant = LectureAudioPlayerBar.barHeight
        audioBarContainer.isHidden = false
    }

    private func hideAudioPlayerBar() {
        audioPlayerBar?.stopAndClear()
        audioBarTopConstraint.constant = 0
        audioBarHeightConstraint.constant = 0
        audioBarContainer.isHidden = true
    }

    private func cancelWordAlignment() {
        wordAlignmentGeneration += 1
        wordAlignmentTask?.cancel()
        wordAlignmentTask = nil
        transcriptDrawerView?.setAligningAudio(false)
    }

    private func startWordAlignment(
        forLectureID lectureID: String,
        transcript: String,
        audioURL: URL,
        durationHint: TimeInterval,
        localeHint: String?,
        cacheURL: URL?
    ) {
        cancelWordAlignment()
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !MainWindowLayout.isPlaceholderTranscript(transcript),
              !TranscriptDrawerView.isLocalizedPlaceholderTranscript(transcript),
              FileManager.default.fileExists(atPath: audioURL.path) else {
            return
        }
        // Fast path: reuse cached forced alignment synchronously (< 1 ms).
        if let cacheURL,
           let cached = TranscriptWordAligner.loadImmediateCachedAlignment(
               from: cacheURL,
               transcript: transcript,
               audioURL: audioURL
           ) {
            transcriptDrawerView.setAlignedWordTokens(cached)
            return
        }

        let generation = wordAlignmentGeneration
        transcriptDrawerView.setAligningAudio(true)
        wordAlignmentTask = Task.detached(priority: .userInitiated) { [weak self] in
            let aligned = await TranscriptWordAligner.alignAsync(
                transcript: transcript,
                audioURL: audioURL,
                duration: durationHint,
                localeHint: localeHint,
                cacheURL: cacheURL
            )
            await MainActor.run { [weak self] in
                guard let self,
                      self.wordAlignmentGeneration == generation,
                      !Task.isCancelled else {
                    return
                }
                self.wordAlignmentTask = nil
                self.transcriptDrawerView.setAligningAudio(false)
                if self.selectedLectureID == lectureID && !aligned.isEmpty {
                    self.transcriptDrawerView.setAlignedWordTokens(aligned)
                }
            }
        }
    }

    private func loadPlaybackSegments(for lecture: LectureRecord) -> [TranscriptTimedSegment]? {
        TranscriptPlaybackSync.loadPlaybackSegments(
            transcriptURL: libraryStore.url(forFileName: lecture.transcriptFileName),
            audioURL: libraryStore.url(forFileName: lecture.audioFileName)
        )
    }

    private func updateAudioPlayerBar(for lecture: LectureRecord?) {
        guard let lecture,
              let audioURL = libraryStore.url(forFileName: lecture.audioFileName),
              FileManager.default.fileExists(atPath: audioURL.path) else {
            hideAudioPlayerBar()
            return
        }
        audioPlayerBar.load(audioURL: audioURL, durationHint: lecture.durationSeconds)
        showAudioPlayerBar()
    }

    // MARK: - Spaces, Library & Session Isolation

    private var isViewingActiveRecording: Bool {
        guard recorder != nil else { return false }
        if let activeRecordingID {
            return selectedLectureID == activeRecordingID
        }
        return selectedLectureID == nil && !userNavigatedAwayFromPendingRecording
    }

    private var isViewingActivePipeline: Bool {
        guard busy else { return false }
        guard let activePipelineLectureID else { return true }
        if let selectedLectureID {
            return selectedLectureID == activePipelineLectureID
        }
        if let recordingURL {
            return RecordingsStorageHelper.stem(for: recordingURL) == activePipelineLectureID
        }
        return false
    }

    private func currentDisplayedLecture() -> LectureRecord? {
        guard let selectedLectureID else { return nil }
        return libraryStore.lecture(id: selectedLectureID)
    }

    private func activeSpaceIDFromFilter() -> String? {
        if case let .space(id) = activeFilter {
            return id
        }
        return nil
    }

    private func spaceDotImage(color: NSColor, diameter: CGFloat = 8) -> NSImage {
        let size = NSSize(width: diameter, height: diameter)
        let image = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private func refreshSpacePopup() {
        guard let spacePopup else { return }
        let selectedSpaceID = currentDisplayedLecture()?.spaceID ?? draftSpaceID

        spacePopup.removeAllItems()
        let uncategorizedItem = NSMenuItem(title: L10n.tr("sidebar.uncategorized"), action: nil, keyEquivalent: "")
        uncategorizedItem.representedObject = uncategorizedSpaceSentinel
        spacePopup.menu?.addItem(uncategorizedItem)

        if !libraryStore.spaces.isEmpty {
            spacePopup.menu?.addItem(.separator())
            for space in libraryStore.spaces {
                let item = NSMenuItem(title: space.name, action: nil, keyEquivalent: "")
                item.representedObject = space.id
                item.image = spaceDotImage(color: space.color.nsColor)
                spacePopup.menu?.addItem(item)
            }
        }

        spacePopup.menu?.addItem(.separator())
        let newSpaceItem = NSMenuItem(title: L10n.tr("space.new_ellipsis"), action: nil, keyEquivalent: "")
        newSpaceItem.representedObject = newSpaceSentinel
        spacePopup.menu?.addItem(newSpaceItem)

        if let selectedSpaceID,
           let match = (spacePopup.menu?.items ?? []).first(where: { ($0.representedObject as? String) == selectedSpaceID }) {
            spacePopup.select(match)
        } else {
            spacePopup.selectItem(at: 0)
        }
        spacePopup.invalidateIntrinsicContentSize()
    }

    @objc private func spacePopupChanged() {
        guard let raw = spacePopup.selectedItem?.representedObject as? String else { return }
        if raw == newSpaceSentinel {
            refreshSpacePopup()
            presentCreateSpaceAlert(assignToCurrentLecture: true)
            return
        }
        let targetSpaceID: String? = (raw == uncategorizedSpaceSentinel) ? nil : raw
        if let lectureID = selectedLectureID {
            libraryStore.assignLecture(id: lectureID, toSpaceID: targetSpaceID)
            if activeRecordingID == lectureID {
                liveSpaceID = targetSpaceID
            }
            updateSidebar()
        } else {
            draftSpaceID = targetSpaceID
            if recorder != nil && activeRecordingID == nil {
                liveSpaceID = targetSpaceID
            }
        }
        spacePopup.invalidateIntrinsicContentSize()
    }

    private func buildSidebarState() -> SpacesSidebarViewState {
        var counts: [String: Int] = [:]
        for space in libraryStore.spaces {
            counts[space.id] = libraryStore.lectureCount(for: .space(space.id))
        }
        let liveBanner: LiveRecordingSidebarBanner?
        if recorder != nil && !isViewingActiveRecording {
            liveBanner = LiveRecordingSidebarBanner(
                lectureID: activeRecordingID ?? "",
                title: liveTitle,
                elapsedText: currentElapsedText,
                isPaused: isPaused
            )
        } else {
            liveBanner = nil
        }
        return SpacesSidebarViewState(
            spaces: libraryStore.spaces,
            spaceCounts: counts,
            allLecturesCount: libraryStore.lectureCount(for: .all),
            activeFilter: activeFilter,
            searchQuery: sidebarSearchQuery,
            groupedLectures: libraryStore.groupedLectures(filter: activeFilter, query: sidebarSearchQuery),
            selectedLectureID: selectedLectureID,
            selectedLectureIDs: lectureSelection.selectedIDs,
            liveBanner: liveBanner
        )
    }

    private func updateSidebar() {
        let visibleIDs = libraryStore.groupedLectures(filter: activeFilter, query: sidebarSearchQuery)
            .flatMap { $0.lectures.map(\.id) }
        lectureSelection.prune(visibleIDs: visibleIDs)
        if let selectedLectureID, lectureSelection.selectedIDs.isEmpty {
            lectureSelection.replace(primaryID: selectedLectureID, selectedIDs: [selectedLectureID], anchorID: selectedLectureID)
        }
        spacesSidebarView?.update(state: buildSidebarState())
    }

    private func selectSpaceFilter(_ filter: SpaceFilter) {
        activeFilter = filter
        updateSidebar()
    }

    private func handleSidebarSearchChanged(_ query: String) {
        flushDisplayedEdits()
        sidebarSearchQuery = query
        updateSidebar()
        refreshSearchBoard()
        refreshTitlebarSearchHighlight()
    }

    private func presentSearchBoard() {
        searchBoardView.present(
            query: sidebarSearchQuery,
            results: libraryStore.searchHits(filter: activeFilter, query: sidebarSearchQuery)
        )
        refreshTitlebarSearchHighlight()
        window.makeFirstResponder(searchBoardView)
        searchBoardView.focusSearchField()
    }

    private func refreshSearchBoard() {
        guard searchBoardView.isPresented else { return }
        searchBoardView.update(
            query: sidebarSearchQuery,
            results: libraryStore.searchHits(filter: activeFilter, query: sidebarSearchQuery)
        )
    }

    private func refreshTitlebarSearchHighlight() {
        titlebarSearchButton.isActiveHighlight = searchBoardView.isPresented
            || !sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func selectLectureFromSearchBoard(_ lectureID: String) {
        let query = sidebarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let hit = libraryStore.searchHits(filter: activeFilter, query: query).first { $0.lecture.id == lectureID }
        searchBoardView.dismiss()
        handleSidebarSearchChanged("")
        lectureSelection.replace(primaryID: lectureID, selectedIDs: [lectureID], anchorID: lectureID)
        if selectedLectureID != lectureID {
            selectLecture(id: lectureID)
        } else {
            updateSidebar()
        }
        revealSearchMatch(hit: hit, query: query)
    }

    private func revealSearchMatch(hit: LectureSearchHit?, query: String) {
        clearSearchMatchHighlights()
        guard let hit, !query.isEmpty, let source = hit.source, source != .title else { return }
        activeSearchMatchQuery = query
        let reveal = MainWindowLayout.searchReveal(forSource: source.rawValue, paneMode: paneMode)
        let nextMode = MainWindowLayout.paneModeAfterSearchReveal(reveal, current: paneMode)
        if nextMode != paneMode {
            setPaneMode(nextMode)
        }
        switch reveal {
        case .highlightNotes:
            LectureSearchMatch.highlight(query: query, in: notesView)
        case .openSummaryInspector:
            setSummaryInspectorOpen(true, animated: true)
            LectureSearchMatch.highlight(query: query, in: summaryView)
        case .highlightTranscript:
            LectureSearchMatch.highlight(query: query, in: transcriptDrawerView.textView)
        case .none:
            break
        }
        searchMatchBadge.stringValue = "  \(LectureSearchMatch.badgeText(source: source, matchCount: max(hit.matchCount, 1)))  "
        searchMatchBadge.isHidden = false
    }

    private func clearSearchMatchHighlights() {
        activeSearchMatchQuery = ""
        LectureSearchMatch.clearHighlights(in: notesView)
        LectureSearchMatch.clearHighlights(in: summaryView)
        LectureSearchMatch.clearHighlights(in: transcriptDrawerView.textView)
        searchMatchBadge.isHidden = true
        searchMatchBadge.stringValue = ""
    }

    @objc func newLectureAction() {
        flushDisplayedEdits()
        if recorder != nil && activeRecordingID == nil {
            userNavigatedAwayFromPendingRecording = true
        }
        clearDisplayedToDraft(keepFilterSpace: true)
        window.makeFirstResponder(noteTitleField)
    }

    private func clearDisplayedToDraft(keepFilterSpace: Bool) {
        audioPlayerBar?.pause()
        selectedLectureID = nil
        autoPersistedDraftLectureID = nil
        lectureSelection = LectureSidebarSelection()
        draftSpaceID = keepFilterSpace ? activeSpaceIDFromFilter() : nil
        recordingURL = nil
        notesBelongToCompletedSession = false
        lastSavedNotePath = nil

        isSyncingTitle = true
        noteTitleField.stringValue = ""
        isSyncingTitle = false

        isSyncingNotes = true
        notesView.string = ""
        isSyncingNotes = false

        hasSavedScratchpadNotes = false
        updateNotesSavedLabel()
        clearSummaryDisplay()
        clearSearchMatchHighlights()
        hideAudioPlayerBar()
        refreshSpacePopup()
        restoreSelectedTemplateInPopup()
        templatePopup?.invalidateIntrinsicContentSize()
        bottomPillView?.updateTemplates(templates, selectedID: currentSelectedTemplateID())

        cancelWordAlignment()
        transcriptDrawerView.setTimedSegments(nil)
        transcriptDrawerView.clearPlaybackHighlight()
        let draftTranscript = recorder != nil
            ? L10n.tr("transcript.placeholder.recording_in_progress")
            : L10n.tr("transcript.placeholder.idle")
        setTranscript(draftTranscript, isLive: false)
        syncFloatingScratchpadNotes()
        insertTimestampButton.isEnabled = (recorder?.isRunning == true && isViewingActiveRecording)
        insertTimestampButton.isHidden = !MainWindowLayout.notesHeaderShowsTimestampChip(
            isViewingActiveRecording: recorder?.isRunning == true && isViewingActiveRecording
        )
        updateTranscriptEngineHeader()
        updateNotesCanvasChrome()
        updateSidebar()
        updateMenuBar()
    }

    private func jumpToLiveRecording() {
        guard recorder != nil else { return }
        flushDisplayedEdits()
        userNavigatedAwayFromPendingRecording = false
        if let activeRecordingID, libraryStore.lecture(id: activeRecordingID) != nil {
            selectLecture(id: activeRecordingID)
            syncFloatingScratchpadNotes()
        } else {
            // Live recording hasn't emitted Output file: yet; return to the live draft.
            selectedLectureID = nil
            lectureSelection = LectureSidebarSelection()
            draftSpaceID = liveSpaceID
            isSyncingTitle = true
            noteTitleField.stringValue = liveTitle
            isSyncingTitle = false
            isSyncingNotes = true
            notesView.string = liveNotesBuffer
            isSyncingNotes = false
            hasSavedScratchpadNotes = liveHasSavedNotes
            updateNotesSavedLabel()
            clearSummaryDisplay()
            hideAudioPlayerBar()
            refreshSpacePopup()
            cancelWordAlignment()
            transcriptDrawerView.setTimedSegments(nil)
            transcriptDrawerView.clearPlaybackHighlight()
            setTranscript(liveTranscriptText, isLive: liveRecording)
            insertTimestampButton.isEnabled = (recorder?.isRunning == true)
            insertTimestampButton.isHidden = !MainWindowLayout.notesHeaderShowsTimestampChip(
                isViewingActiveRecording: recorder?.isRunning == true
            )
            updateTranscriptEngineHeader()
            updateNotesCanvasChrome()
            updateSidebar()
            updateMenuBar()
            syncFloatingScratchpadNotes()
        }
    }

    private func handleSidebarLectureClick(id: String, modifiers: NSEvent.ModifierFlags) {
        let visibleIDs = libraryStore.groupedLectures(filter: activeFilter, query: sidebarSearchQuery)
            .flatMap { $0.lectures.map(\.id) }
        lectureSelection.click(id, modifiers: modifiers, visibleIDs: visibleIDs)
        guard let primaryID = lectureSelection.primaryID else {
            updateSidebar()
            return
        }
        preservingSidebarMultiSelection = true
        if primaryID != selectedLectureID {
            selectLecture(id: primaryID)
        } else {
            updateSidebar()
        }
        preservingSidebarMultiSelection = false
    }

    func selectLecture(id: String) {
        if !preservingSidebarMultiSelection {
            lectureSelection.replace(primaryID: id, selectedIDs: [id], anchorID: id)
        }
        guard id != selectedLectureID else {
            updateSidebar()
            return
        }
        flushDisplayedEdits()
        clearSearchMatchHighlights()
        guard let lecture = libraryStore.lecture(id: id) else { return }

        if recorder != nil && activeRecordingID == nil {
            userNavigatedAwayFromPendingRecording = true
        }
        audioPlayerBar?.pause()
        selectedLectureID = lecture.id
        if autoPersistedDraftLectureID != lecture.id {
            autoPersistedDraftLectureID = nil
        }
        notesBelongToCompletedSession = false
        lastSavedNotePath = nil

        isSyncingTitle = true
        noteTitleField.stringValue = lecture.title
        isSyncingTitle = false

        refreshSpacePopup()
        applyLectureEngineSelectionToPopups(lecture)

        let isLiveTarget = (recorder != nil && activeRecordingID == lecture.id)
        let notesText = isLiveTarget ? liveNotesBuffer : libraryStore.readNotes(for: lecture)
        isSyncingNotes = true
        notesView.string = notesText
        isSyncingNotes = false
        hasSavedScratchpadNotes = isLiveTarget
            ? liveHasSavedNotes
            : !notesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        updateNotesSavedLabel()

        let summaryText = libraryStore.readSummary(for: lecture)
        let resolvedVaultPath = resolveObsidianNotePath(for: lecture, summaryText: summaryText)
        if let resolvedVaultPath, lecture.obsidianNotePath != resolvedVaultPath {
            var updated = lecture
            updated.obsidianNotePath = resolvedVaultPath
            libraryStore.upsertLecture(updated)
        }
        lastSavedNotePath = resolvedVaultPath
        setNoteActionButtonsEnabled(resolvedVaultPath != nil)
        if !summaryText.isEmpty {
            showSummary(detail: summaryText, notePath: resolvedVaultPath)
        } else {
            clearSummaryDisplay()
        }

        let audioURL = libraryStore.url(forFileName: lecture.audioFileName)
        let hasValidAudio = audioURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        if isLiveTarget {
            cancelWordAlignment()
            applyLiveSegmentsAfterRecording(liveTimedSegments)
            setTranscript(liveTranscriptText, isLive: liveRecording)
        } else {
            cancelWordAlignment()
            transcriptDrawerView.clearPlaybackHighlight()
            let transcriptText = libraryStore.readTranscript(for: lecture)
            if !transcriptText.isEmpty {
                setTranscript(transcriptText, isLive: false)
                transcriptDrawerView.setTimedSegments(loadPlaybackSegments(for: lecture))
                if hasValidAudio, let audioURL {
                    let cacheURL: URL
                    if let tURL = libraryStore.url(forFileName: lecture.transcriptFileName) {
                        cacheURL = TranscriptWordAligner.wordsSidecarURL(forTranscriptURL: tURL)
                    } else {
                        cacheURL = TranscriptWordAligner.liveWordsSidecarURL(forAudioURL: audioURL)
                    }
                    startWordAlignment(
                        forLectureID: lecture.id,
                        transcript: transcriptText,
                        audioURL: audioURL,
                        durationHint: lecture.durationSeconds,
                        localeHint: lecture.localeIdentifier,
                        cacheURL: cacheURL
                    )
                }
            } else {
                transcriptDrawerView.setTimedSegments(nil)
                transcriptDrawerView.clearPlaybackHighlight()
                let fallback = lecture.hasAudio
                    ? L10n.tr("transcript.placeholder.no_saved")
                    : L10n.tr("transcript.placeholder.unavailable")
                setTranscript(fallback, isLive: false)
            }
        }

        if hasValidAudio, let audioURL {
            recordingURL = audioURL
        } else {
            recordingURL = nil
        }
        updateAudioPlayerBar(for: isLiveTarget ? nil : lecture)

        insertTimestampButton.isEnabled = (recorder?.isRunning == true && isLiveTarget)
        insertTimestampButton.isHidden = !MainWindowLayout.notesHeaderShowsTimestampChip(
            isViewingActiveRecording: recorder?.isRunning == true && isLiveTarget
        )
        updateTranscriptEngineHeader()

        if !isLiveTarget && !summaryText.isEmpty && notesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            setSummaryInspectorOpen(true, animated: false)
        }
        updateNotesCanvasChrome()
        updateSidebar()
        updateMenuBar()
        syncFloatingScratchpadNotes()
    }

    private func applyLectureEngineSelectionToPopups(_ lecture: LectureRecord) {
        if let locale = lecture.localeIdentifier, !locale.isEmpty {
            let normalized = ASRModelCatalog.shared.normalizedLanguageID(locale)
            for idx in 0..<languagePopup.numberOfItems {
                if let id = languagePopup.item(at: idx)?.representedObject as? String,
                   id != manageLanguagesSentinel,
                   ASRModelCatalog.shared.normalizedLanguageID(id) == normalized {
                    languagePopup.selectItem(at: idx)
                    languagePopup.invalidateIntrinsicContentSize()
                    populateModelPopup(for: normalized)
                    break
                }
            }
        }
        if let modelID = lecture.modelID, !modelID.isEmpty,
           let match = (modelPopup.menu?.items ?? []).first(where: { ($0.representedObject as? String) == modelID && $0.isEnabled }) {
            modelPopup.select(match)
            modelPopup.invalidateIntrinsicContentSize()
        }
        if let templateID = lecture.templateID, !templateID.isEmpty,
           let idx = templates.firstIndex(where: { $0.id == templateID }) {
            templatePopup.selectItem(at: idx)
            templatePopup.invalidateIntrinsicContentSize()
            bottomPillView?.updateTemplates(templates, selectedID: templateID)
        } else {
            restoreSelectedTemplateInPopup()
            templatePopup.invalidateIntrinsicContentSize()
            bottomPillView?.updateTemplates(templates, selectedID: currentSelectedTemplateID())
        }
    }

    private func assignLecture(id: String, toSpaceID spaceID: String?) {
        assignLectures(ids: [id], toSpaceID: spaceID)
    }

    private func assignLectures(ids: [String], toSpaceID spaceID: String?) {
        for id in ids {
            libraryStore.assignLecture(id: id, toSpaceID: spaceID)
            if activeRecordingID == id {
                liveSpaceID = spaceID
            }
        }
        if let selectedLectureID, ids.contains(selectedLectureID) {
            refreshSpacePopup()
        }
        updateSidebar()
    }

    private func changeSpaceColor(spaceID: String, color: SpaceColor) {
        libraryStore.updateSpaceColor(id: spaceID, color: color)
        refreshSpacePopup()
        updateSidebar()
    }

    private func presentCreateSpaceAlert(assignToCurrentLecture: Bool) {
        let alert = NSAlert()
        alert.messageText = L10n.tr("alert.new_space.title")
        alert.informativeText = L10n.tr("alert.new_space.body")
        alert.addButton(withTitle: L10n.tr("common.create"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let nameField = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        nameField.placeholderString = L10n.tr("alert.new_space.placeholder")

        let colorPopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 24), pullsDown: false)
        for color in SpaceColor.allCases {
            let colorTitle: String
            switch color {
            case .blue: colorTitle = L10n.tr("space.color.blue")
            case .green: colorTitle = L10n.tr("space.color.green")
            case .purple: colorTitle = L10n.tr("space.color.purple")
            case .orange: colorTitle = L10n.tr("space.color.orange")
            case .pink: colorTitle = L10n.tr("space.color.pink")
            case .gray: colorTitle = L10n.tr("space.color.gray")
            }
            let item = NSMenuItem(title: colorTitle, action: nil, keyEquivalent: "")
            item.representedObject = color
            item.image = spaceDotImage(color: color.nsColor, diameter: 10)
            colorPopup.menu?.addItem(item)
        }

        let stack = NSStackView(views: [nameField, colorPopup])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.frame = NSRect(x: 0, y: 0, width: 240, height: 56)
        alert.accessoryView = stack
        alert.window.initialFirstResponder = nameField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let color = (colorPopup.selectedItem?.representedObject as? SpaceColor) ?? .blue
        let created = libraryStore.createSpace(name: name, color: color)

        if assignToCurrentLecture {
            if let lectureID = selectedLectureID {
                libraryStore.assignLecture(id: lectureID, toSpaceID: created.id)
                if activeRecordingID == lectureID {
                    liveSpaceID = created.id
                }
            } else {
                draftSpaceID = created.id
                if recorder != nil && activeRecordingID == nil {
                    liveSpaceID = created.id
                }
            }
        }
        refreshSpacePopup()
        updateSidebar()
    }

    private func presentRenameSpaceAlert(spaceID: String) {
        guard let space = libraryStore.spaces.first(where: { $0.id == spaceID }) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.tr("alert.rename_space.title")
        alert.addButton(withTitle: L10n.tr("common.rename"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let nameField = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        nameField.stringValue = space.name
        alert.accessoryView = nameField
        alert.window.initialFirstResponder = nameField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let trimmed = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        libraryStore.renameSpace(id: spaceID, name: trimmed)
        refreshSpacePopup()
        updateSidebar()
    }

    private func presentDeleteSpaceAlert(spaceID: String) {
        guard let space = libraryStore.spaces.first(where: { $0.id == spaceID }) else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("alert.delete_space.title", space.name)
        alert.informativeText = L10n.tr("alert.delete_space.body")
        alert.addButton(withTitle: L10n.tr("common.delete"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        libraryStore.deleteSpace(id: spaceID)
        if activeFilter == .space(spaceID) {
            activeFilter = .all
        }
        if draftSpaceID == spaceID {
            draftSpaceID = nil
        }
        if liveSpaceID == spaceID {
            liveSpaceID = nil
        }
        refreshSpacePopup()
        updateSidebar()
    }

    private func presentRenameLectureAlert(lectureID: String) {
        guard let lecture = libraryStore.lecture(id: lectureID) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.tr("alert.rename_lecture.title")
        alert.addButton(withTitle: L10n.tr("common.rename"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let nameField = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        nameField.stringValue = lecture.title
        nameField.placeholderString = lecture.displayTitle
        alert.accessoryView = nameField
        alert.window.initialFirstResponder = nameField

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let trimmed = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        libraryStore.updateLectureTitle(id: lectureID, title: trimmed)
        if selectedLectureID == lectureID {
            isSyncingTitle = true
            noteTitleField.stringValue = trimmed
            isSyncingTitle = false
        }
        if activeRecordingID == lectureID {
            liveTitle = trimmed
        }
        updateSidebar()
    }

    private func revealLectureAudio(lectureID: String) {
        guard let lecture = libraryStore.lecture(id: lectureID),
              let url = libraryStore.url(forFileName: lecture.audioFileName),
              FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func presentTrashLecturesAlert(lectureIDs: [String]) {
        let uniqueIDs = lectureIDs.filter { libraryStore.lecture(id: $0) != nil }
        guard !uniqueIDs.isEmpty else { return }
        if uniqueIDs.count == 1, let only = uniqueIDs.first {
            presentTrashLectureAlert(lectureID: only)
            return
        }
        if recorder != nil, let activeRecordingID, uniqueIDs.contains(activeRecordingID) {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("alert.recording_in_progress.title")
            alert.informativeText = L10n.tr("alert.recording_in_progress.trash_body")
            alert.runModal()
            return
        }
        if busy, let activePipelineLectureID, uniqueIDs.contains(activePipelineLectureID) {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("alert.summary_in_progress.title")
            alert.informativeText = L10n.tr("alert.summary_in_progress.trash_many_body")
            alert.runModal()
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("alert.trash_many.title", uniqueIDs.count)
        alert.informativeText = L10n.tr("alert.trash_many.body")
        alert.addButton(withTitle: L10n.tr("common.move_to_trash"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var trashedPrimary = false
        for lectureID in uniqueIDs {
            do {
                try libraryStore.trashLecture(id: lectureID)
                if selectedLectureID == lectureID {
                    trashedPrimary = true
                }
                if activeRecordingID == lectureID {
                    activeRecordingID = nil
                    activeRecordingURL = nil
                }
                lectureSelection.selectedIDs.remove(lectureID)
            } catch {
                let errAlert = NSAlert()
                errAlert.alertStyle = .warning
                errAlert.messageText = L10n.tr("alert.trash_error.title")
                errAlert.informativeText = error.localizedDescription
                errAlert.runModal()
            }
        }
        if trashedPrimary {
            if let nextID = lectureSelection.selectedIDs.first {
                lectureSelection.replace(primaryID: nextID, selectedIDs: lectureSelection.selectedIDs, anchorID: nextID)
                selectedLectureID = nil
                selectLecture(id: nextID)
            } else {
                clearDisplayedToDraft(keepFilterSpace: true)
            }
        }
        refreshSpacePopup()
        updateSidebar()
        updateMenuBar()
        updateSettingsWindowState()
    }

    private func presentTrashLectureAlert(lectureID: String) {
        if recorder != nil && lectureID == activeRecordingID {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("alert.recording_in_progress.title")
            alert.informativeText = L10n.tr("alert.recording_in_progress.trash_body")
            alert.runModal()
            return
        }
        if busy && activePipelineLectureID == lectureID {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("alert.summary_in_progress.title")
            alert.informativeText = L10n.tr("alert.summary_in_progress.trash_one_body")
            alert.runModal()
            return
        }
        guard let lecture = libraryStore.lecture(id: lectureID) else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.tr("alert.trash_one.title", lecture.displayTitle)
        alert.informativeText = L10n.tr("alert.trash_one.body")
        alert.addButton(withTitle: L10n.tr("common.move_to_trash"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try libraryStore.trashLecture(id: lectureID)
            lectureSelection.selectedIDs.remove(lectureID)
            if selectedLectureID == lectureID {
                clearDisplayedToDraft(keepFilterSpace: true)
            }
            if activeRecordingID == lectureID {
                activeRecordingID = nil
                activeRecordingURL = nil
            }
            refreshSpacePopup()
            updateSidebar()
            updateMenuBar()
            updateSettingsWindowState()
        } catch {
            let errAlert = NSAlert()
            errAlert.alertStyle = .warning
            errAlert.messageText = L10n.tr("alert.trash_error.title")
            errAlert.informativeText = error.localizedDescription
            errAlert.runModal()
        }
    }

    // MARK: - Title & Notes Auto-Save

    func controlTextDidChange(_ obj: Notification) {
        guard !isSyncingTitle,
              let field = obj.object as? NSTextField,
              field === noteTitleField else {
            return
        }
        if isViewingActiveRecording {
            liveTitle = field.stringValue
        }
        scheduleTitleAutoSave()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard !isSyncingTitle,
              let field = obj.object as? NSTextField,
              field === noteTitleField else {
            return
        }
        saveTitleIfNeeded()
    }

    private func scheduleTitleAutoSave() {
        titleSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveTitleIfNeeded()
        }
        titleSaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func saveTitleIfNeeded() {
        titleSaveWorkItem?.cancel()
        titleSaveWorkItem = nil
        let title = noteTitleField.stringValue
        if isViewingActiveRecording {
            liveTitle = title
        }
        persistDraftLectureIfNeeded()
        guard let lectureID = selectedLectureID else { return }
        libraryStore.updateLectureTitle(id: lectureID, title: title)
        updateSidebar()
    }

    @discardableResult
    private func persistDraftLectureIfNeeded() -> String? {
        if let selectedLectureID {
            return selectedLectureID
        }
        if recorder != nil && isViewingActiveRecording {
            return nil
        }
        let title = noteTitleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = notesView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty || !notes.isEmpty else { return nil }

        let now = Date()
        let id = libraryStore.makeUniqueLectureStampID(now: now)
        let record = LectureRecord(
            id: id,
            title: title,
            spaceID: draftSpaceID,
            createdAt: now,
            updatedAt: now,
            durationSeconds: 0,
            audioFileName: nil,
            notesFileName: nil,
            transcriptFileName: nil,
            summaryFileName: nil,
            obsidianNotePath: nil,
            localeIdentifier: selectedLocaleIdentifier(),
            modelID: modelPopup?.selectedItem?.representedObject as? String,
            templateID: nil
        )
        libraryStore.upsertLecture(record)
        selectedLectureID = id
        autoPersistedDraftLectureID = id
        lectureSelection.replace(primaryID: id, selectedIDs: [id], anchorID: id)
        updateSidebar()
        return id
    }

    private func flushDisplayedEdits() {
        if let editor = noteTitleField.currentEditor() {
            noteTitleField.stringValue = editor.string
        }
        saveTitleIfNeeded()
        saveScratchpadNotesIfNeeded()
        if recorder != nil {
            saveLiveNotesIfNeeded()
        }
    }

    private func syncFloatingScratchpadNotes() {
        let text = FloatingScratchpadNotesPolicy.notesText(
            isRecording: recorder != nil,
            displayedNotes: notesView.string,
            liveNotes: liveNotesBuffer
        )
        let saved = recorder != nil ? liveHasSavedNotes : hasSavedScratchpadNotes
        floatingPill?.syncNotes(text, saved: saved)
    }

    private func currentNotesFileURL() -> URL? {
        if let lecture = currentDisplayedLecture() {
            if let notesName = lecture.notesFileName, let url = libraryStore.url(forFileName: notesName) {
                return url
            }
            if let audioName = lecture.audioFileName, let url = libraryStore.url(forFileName: audioName) {
                return url.deletingPathExtension().appendingPathExtension("notes.txt")
            }
            return libraryStore.recordingsDirectory.appendingPathComponent("\(lecture.id).notes.txt")
        }
        if isViewingActiveRecording, let liveAudioPath, !liveAudioPath.isEmpty {
            return URL(fileURLWithPath: liveAudioPath).deletingPathExtension().appendingPathExtension("notes.txt")
        }
        if let recordingURL {
            return recordingURL.deletingPathExtension().appendingPathExtension("notes.txt")
        }
        return nil
    }

    private func liveNotesFileURL() -> URL? {
        if let liveAudioPath, !liveAudioPath.isEmpty {
            return URL(fileURLWithPath: liveAudioPath).deletingPathExtension().appendingPathExtension("notes.txt")
        }
        if let activeRecordingURL {
            return activeRecordingURL.deletingPathExtension().appendingPathExtension("notes.txt")
        }
        if let activeRecordingID, let lecture = libraryStore.lecture(id: activeRecordingID) {
            if let notesName = lecture.notesFileName, let url = libraryStore.url(forFileName: notesName) {
                return url
            }
            if let audioName = lecture.audioFileName, let url = libraryStore.url(forFileName: audioName) {
                return url.deletingPathExtension().appendingPathExtension("notes.txt")
            }
        }
        return nil
    }

    private func scheduleScratchpadNotesAutoSave() {
        notesSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.saveScratchpadNotesIfNeeded()
        }
        notesSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: workItem)
    }

    private func scheduleLiveNotesAutoSave() {
        liveNotesSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.saveLiveNotesIfNeeded()
        }
        liveNotesSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: workItem)
    }

    func textDidChange(_ notification: Notification) {
        guard (notification.object as? NSTextView) === notesView, !isSyncingNotes else { return }
        updateNotesPlaceholderVisibility()
        if isViewingActiveRecording {
            liveNotesBuffer = notesView.string
        }
        if recorder == nil || isViewingActiveRecording {
            syncFloatingScratchpadNotes()
        }
        scheduleScratchpadNotesAutoSave()
    }

    private func handleFloatingScratchpadNotesChanged(_ text: String) {
        guard !isSyncingNotes else { return }
        liveNotesBuffer = text
        if recorder != nil && !isViewingActiveRecording {
            // Browsing a past lecture mid-recording: isolate scratchpad edits to the active recording only.
            scheduleLiveNotesAutoSave()
            return
        }
        isSyncingNotes = true
        if notesView.string != text {
            notesView.string = text
        }
        isSyncingNotes = false
        updateNotesPlaceholderVisibility()
        scheduleScratchpadNotesAutoSave()
    }

    @discardableResult
    private func saveScratchpadNotesIfNeeded() -> URL? {
        notesSaveWorkItem?.cancel()
        notesSaveWorkItem = nil

        let trimmed = notesView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        persistDraftLectureIfNeeded()
        let targetLectureID = selectedLectureID
        guard let url = currentNotesFileURL() else {
            hasSavedScratchpadNotes = false
            updateNotesSavedLabel()
            if isViewingActiveRecording {
                liveHasSavedNotes = false
            }
            floatingPill?.setNotesSaved(false)
            return nil
        }
        if trimmed.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
            hasSavedScratchpadNotes = false
            updateNotesSavedLabel()
            if let targetLectureID, var record = libraryStore.lecture(id: targetLectureID) {
                record.notesFileName = nil
                record.updatedAt = Date()
                libraryStore.upsertLecture(record)
                libraryStore.invalidateSearchCache(forLectureID: targetLectureID)
            }
            if isViewingActiveRecording {
                liveHasSavedNotes = false
            }
            floatingPill?.setNotesSaved(false)
            return nil
        }
        do {
            try trimmed.write(to: url, atomically: true, encoding: .utf8)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            hasSavedScratchpadNotes = true
            updateNotesSavedLabel()
            if let targetLectureID, var record = libraryStore.lecture(id: targetLectureID) {
                record.notesFileName = url.lastPathComponent
                record.updatedAt = Date()
                libraryStore.upsertLecture(record)
                libraryStore.invalidateSearchCache(forLectureID: targetLectureID)
            }
            if isViewingActiveRecording {
                liveHasSavedNotes = true
            }
            floatingPill?.setNotesSaved(true)
            return url
        } catch {
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }

    @discardableResult
    private func saveLiveNotesIfNeeded() -> URL? {
        liveNotesSaveWorkItem?.cancel()
        liveNotesSaveWorkItem = nil

        let trimmed = liveNotesBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = liveNotesFileURL() else {
            liveHasSavedNotes = false
            floatingPill?.setNotesSaved(false)
            return nil
        }
        if trimmed.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
            liveHasSavedNotes = false
            floatingPill?.setNotesSaved(false)
            if let id = activeRecordingID, var record = libraryStore.lecture(id: id) {
                record.notesFileName = nil
                record.updatedAt = Date()
                libraryStore.upsertLecture(record)
                libraryStore.invalidateSearchCache(forLectureID: id)
            }
            return nil
        }
        do {
            try trimmed.write(to: url, atomically: true, encoding: .utf8)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            liveHasSavedNotes = true
            floatingPill?.setNotesSaved(true)
            if let id = activeRecordingID, var record = libraryStore.lecture(id: id) {
                record.notesFileName = url.lastPathComponent
                record.updatedAt = Date()
                libraryStore.upsertLecture(record)
                libraryStore.invalidateSearchCache(forLectureID: id)
            }
            return url
        } catch {
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }

    private func insertTimestampInFloatingScratchpad() {
        guard let recorder, recorder.isRunning else { return }
        if let updated = floatingPill?.insertTimestampText(currentElapsedText) {
            liveNotesBuffer = updated
            if isViewingActiveRecording {
                isSyncingNotes = true
                notesView.string = updated
                isSyncingNotes = false
                updateNotesPlaceholderVisibility()
                scheduleScratchpadNotesAutoSave()
            } else {
                scheduleLiveNotesAutoSave()
            }
        }
    }

    @objc private func insertTimestamp() {
        if floatingPill?.isKeyWindow == true {
            insertTimestampInFloatingScratchpad()
            return
        }
        guard let recorder, recorder.isRunning, isViewingActiveRecording else { return }
        window.makeFirstResponder(notesView)

        let nsText = notesView.string as NSString
        let rawRange = notesView.selectedRange()
        let location = min(max(0, rawRange.location), nsText.length)
        let length = min(max(0, rawRange.length), nsText.length - location)
        let safeRange = NSRange(location: location, length: length)
        let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
        let lineContent = nsText.substring(with: lineRange).trimmingCharacters(in: .newlines)
        let needsNewline = !lineContent.isEmpty && location > lineRange.location
        let stamp = (needsNewline ? "\n" : "") + "[\(currentElapsedText)] "

        if notesView.shouldChangeText(in: safeRange, replacementString: stamp) {
            notesView.replaceCharacters(in: safeRange, with: stamp)
            notesView.didChangeText()
            notesView.scrollRangeToVisible(notesView.selectedRange())
        }
        updateNotesPlaceholderVisibility()
        liveNotesBuffer = notesView.string
        floatingPill?.syncNotes(notesView.string, saved: hasSavedScratchpadNotes)
    }

    // MARK: - Floating Mini-Pill

    @objc private func toggleFloatingPill() {
        let nextVisible = !(floatingPill?.isVisible ?? false)
        setFloatingPillVisible(nextVisible)
    }

    private func toggleScratchpadFromHotKey() {
        guard let floatingPill else { return }
        if !floatingPill.isVisible {
            setFloatingPillVisible(true)
            floatingPill.setMode(.scratchpad, animated: true)
            floatingPill.focusNotesEditor(ensureVisible: true)
        } else if floatingPill.mode != .scratchpad {
            floatingPill.setMode(.scratchpad, animated: true)
            floatingPill.focusNotesEditor(ensureVisible: true)
        } else if floatingPill.isKeyWindow {
            floatingPill.setMode(.pill, animated: true)
        } else {
            floatingPill.focusNotesEditor(ensureVisible: true)
        }
        updateMenuBar()
    }

    private func toggleScratchpadFromMenu() {
        guard let floatingPill else { return }
        if floatingPill.isVisible && floatingPill.isScratchpadExpanded {
            floatingPill.setMode(.pill, animated: true)
        } else {
            if !floatingPill.isVisible {
                setFloatingPillVisible(true)
            }
            floatingPill.setMode(.scratchpad, animated: true)
            floatingPill.focusNotesEditor(ensureVisible: true)
        }
        updateMenuBar()
    }

    private func setFloatingPillVisible(_ visible: Bool) {
        if visible {
            floatingPill?.show()
        } else {
            floatingPill?.hide()
        }
        updateMenuBar()
        updateSettingsWindowState()
    }

    private func recordingCaptureStatus() -> String {
        liveAwaitingModel ? L10n.tr("status.model_loading") : "Recording Mac playback audio…"
    }

    func setStatus(_ text: String) {
        currentStatusText = text
        updateMenuBar()
    }

    func updateMenuBar() {
        let statusText = currentStatusText
        let phase: MenuBarState.Phase
        if recorder != nil {
            if isPaused {
                phase = .paused
            } else if silenceWarningActive {
                phase = .silenceDetected
            } else {
                phase = .recording
            }
        } else if busy {
            phase = .makingNote(statusText)
        } else {
            switch statusText {
            case "Recording saved.", L10n.tr("status.recording_saved"):
                phase = .recordingSaved
            case "Note saved.", L10n.tr("status.note_saved"):
                phase = .noteSaved
            default:
                if statusText.hasSuffix("failed.")
                    || statusText.hasPrefix("Could not")
                    || statusText == "Recording did not save."
                    || statusText == L10n.tr("status.recording_did_not_save")
                    || statusText == L10n.tr("status.transcription_failed") {
                    phase = .problem
                } else {
                    phase = .idle
                }
            }
        }

        let canPause = recorder != nil && canPauseRecording
        let canStop = recorder != nil && canStopRecording
        let canStart = recorder == nil && !busy
        let displayedLecture = currentDisplayedLecture()
        let displayedHasAudio: Bool
        if let displayedLecture {
            displayedHasAudio = libraryStore.url(forFileName: displayedLecture.audioFileName)
                .map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        } else {
            displayedHasAudio = recordingURL
                .map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }
        let displayedHasSummary: Bool
        if let displayedLecture {
            displayedHasSummary = displayedLecture.hasSummary
                || (displayedLecture.obsidianNotePath.map { FileManager.default.fileExists(atPath: $0) } ?? false)
        } else {
            displayedHasSummary = lastSavedNotePath
                .map { FileManager.default.fileExists(atPath: $0) } ?? false
        }
        let canMakeNote = displayedHasAudio && !busy && recorder == nil
        let pillVisible = floatingPill?.isVisible ?? false

        let pillPhase = AdaptiveBottomPillView.resolvedPhase(
            isRecording: recorder != nil,
            isViewingActiveRecording: isViewingActiveRecording,
            isPaused: isPaused,
            silenceWarningActive: silenceWarningActive,
            isBusy: busy,
            isViewingActivePipeline: isViewingActivePipeline,
            busyStatusText: statusText,
            displayedHasAudio: displayedHasAudio,
            displayedHasSummary: displayedHasSummary
        )
        bottomPillView?.update(state: MainWindowPillState(
            phase: pillPhase,
            elapsedText: currentElapsedText,
            canStart: canStart,
            canPause: recorder != nil && isViewingActiveRecording && canPause,
            canStop: recorder != nil && isViewingActiveRecording && canStop,
            canMakeNote: canMakeNote
        ))

        floatingPill?.update(FloatingPillState(
            phase: phase,
            elapsedText: currentElapsedText,
            isPaused: isPaused,
            canStart: canStart,
            canPause: canPause,
            canStop: canStop,
            statusText: statusText,
            canInsertTimestamp: recorder?.isRunning == true
        ))
        miniPillButton?.isActiveHighlight = pillVisible
        updateEnginePopoverState()

        guard let menuBarController else { return }
        let state = MenuBarState(
            phase: phase,
            elapsedText: currentElapsedText,
            statusDetail: statusText,
            isWindowVisible: window.isVisible && NSApp.isActive,
            canStart: canStart,
            canPause: canPause,
            isPaused: isPaused,
            canStop: canStop,
            canMakeNote: canMakeNote,
            lastNotePath: lastSavedNotePath,
            canStopServers: anyServerRunning && !busy && recorder == nil && !serverStopInFlight,
            isFloatingPillVisible: pillVisible,
            isFloatingScratchpadExpanded: floatingPill?.isScratchpadExpanded ?? false,
            scratchpadShortcutLabel: settings.scratchpadHotKey.enabled ? settings.scratchpadHotKey.displayString : "",
            pauseShortcutLabel: settings.pauseHotKey.enabled ? settings.pauseHotKey.displayString : "",
            stopShortcutLabel: settings.stopHotKey.enabled ? settings.stopHotKey.displayString : ""
        )
        menuBarController.update(state)
    }

    // MARK: - Settings Window & Dynamic Hotkeys

    @objc private func openSettingsAction() {
        openSettings()
    }

    private func openSettings(section: SettingsSection? = nil) {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                settings: settings,
                actions: SettingsActions(
                    onAppearanceChanged: { appearance in
                        NSApp.appearance = appearance.nsAppearance
                    },
                    onFloatingPillDefaultChanged: { [weak self] visible in
                        if visible {
                            self?.setFloatingPillVisible(true)
                        } else {
                            self?.updateSettingsWindowState()
                        }
                    },
                    onLanguageChanged: { [weak self] localeID in
                        self?.selectLanguage(localeIdentifier: localeID)
                    },
                    onModelChangedForLanguage: { [weak self] langID, modelID in
                        guard let self else { return }
                        self.settings.setSelectedModelID(modelID, for: langID)
                        if ASRModelCatalog.shared.normalizedLanguageID(langID) == self.selectedLocaleIdentifier() {
                            self.populateModelPopup(for: langID)
                        }
                        self.updateSettingsWindowState()
                    },
                    onPinnedLanguagesChanged: { [weak self] _ in
                        guard let self else { return }
                        self.populateLanguagePopup(supportedIds: self.appleSupportedLocales)
                    },
                    onStartModelDownload: { [weak self] modelID in
                        guard let self, let model = ASRModelCatalog.shared.model(id: modelID) else { return }
                        self.modelDownloader.download(model: model)
                    },
                    onCancelModelDownload: { [weak self] modelID in
                        self?.modelDownloader.cancel(modelID: modelID)
                    },
                    onDeleteModel: { [weak self] modelID in
                        guard let self, let model = ASRModelCatalog.shared.model(id: modelID) else { return }
                        let stopHook: ((@escaping () -> Void) -> Void)?
                        if let serverKey = model.serverKey, let script = self.resolvedManageServersPath() {
                            stopHook = { done in
                                DispatchQueue.global(qos: .userInitiated).async {
                                    _ = self.run(script, ["stop", serverKey])
                                    DispatchQueue.main.async {
                                        self.refreshServerStatus()
                                        done()
                                    }
                                }
                            }
                        } else {
                            stopHook = nil
                        }
                        self.modelDownloader.deleteModelFiles(model: model, stopServerBeforeDelete: stopHook) { [weak self] result in
                            guard let self else { return }
                            if case .success = result, ASRModelCatalog.shared.isCustomModel(id: modelID) {
                                try? ASRModelCatalog.shared.removeCustomModel(id: modelID)
                                for (langID, chosenID) in self.settings.modelIDByLanguage where chosenID == modelID {
                                    self.settings.setSelectedModelID(nil, for: langID)
                                }
                            }
                            self.populateModelPopup(for: self.selectedLocaleIdentifier())
                            self.refreshServerStatus()
                            self.updateSettingsWindowState()
                        }
                    },
                    onAddCustomModel: { [weak self] spec in
                        guard let self else { return }
                        do {
                            try ASRModelCatalog.shared.addCustomModel(spec)
                            self.modelDownloader.download(model: spec)
                            self.populateModelPopup(for: self.selectedLocaleIdentifier())
                            self.updateSettingsWindowState()
                        } catch {
                            let alert = NSAlert()
                            alert.alertStyle = .warning
                            alert.messageText = L10n.tr("alert.add_custom_model_error.title")
                            alert.informativeText = error.localizedDescription
                            alert.runModal()
                        }
                    },
                    onSaveCloudKey: { [weak self] provider, key in
                        let saved = KeychainHelper.setAPIKey(key, for: provider)
                        guard let self else { return saved }
                        self.populateModelPopup(for: self.selectedLocaleIdentifier())
                        self.updateSettingsWindowState()
                        return saved
                    },
                    onDeleteCloudKey: { [weak self] provider in
                        _ = KeychainHelper.deleteAPIKey(for: provider)
                        guard let self else { return }
                        self.populateModelPopup(for: self.selectedLocaleIdentifier())
                        self.updateSettingsWindowState()
                    },
                    onTestCloudProvider: { provider, pendingKey, baseURL, modelID, completion in
                        let keyToTest = pendingKey.isEmpty ? (KeychainHelper.apiKey(for: provider, bypassCache: true) ?? "") : pendingKey
                        Task {
                            let result = await KeychainHelper.testConnection(
                                provider: provider,
                                apiKey: keyToTest,
                                customBaseURL: baseURL,
                                customModel: modelID
                            )
                            completion(result.ok, result.message)
                        }
                    },
                    onTemplateChanged: { [weak self] templateID in
                        self?.selectTemplate(id: templateID)
                    },
                    onEditingToolbarPreferencesChanged: { [weak self] prefs in
                        self?.applyEditingToolbarPreferences(prefs)
                    },
                    onOpenTemplatesFolder: { [weak self] in
                        self?.openTemplatesFolder()
                    },
                    onVaultPathChanged: { [weak self] _ in
                        guard let self else { return }
                        self.syncLectureNotesIntoDestination(from: nil)
                        self.updateSettingsWindowState()
                    },
                    onRecordingsChanged: { [weak self] in
                        guard let self else { return }
                        self.libraryStore.loadAndReconcile()
                        if let selectedID = self.selectedLectureID, self.libraryStore.lecture(id: selectedID) == nil {
                            self.clearDisplayedToDraft(keepFilterSpace: false)
                        }
                        self.refreshSpacePopup()
                        self.updateSidebar()
                        self.updateMenuBar()
                        self.updateSettingsWindowState()
                    },
                    onHotKeysChanged: { [weak self] in
                        self?.reRegisterAllHotKeys()
                    },
                    onStopServers: { [weak self] in
                        self?.stopServersClicked()
                    },
                    onStopOnQuitChanged: { [weak self] enabled in
                        self?.setStopServersOnQuit(enabled)
                    },
                    onSettingsChanged: { [weak self] in
                        guard let self else { return }
                        self.syncNotifierSettings()
                        self.liveChunkSeconds = self.settings.liveTranscriptChunkSeconds
                        self.populateModelPopup(for: self.selectedLocaleIdentifier())
                        self.updateSettingsWindowState()
                    },
                    activeRecordingURLProvider: { [weak self] in
                        guard let self else { return nil }
                        if let live = self.liveAudioPath, !live.isEmpty, self.recorder != nil {
                            return URL(fileURLWithPath: live)
                        }
                        return self.activeRecordingURL ?? self.recordingURL
                    }
                )
            )
        }
        updateSettingsWindowState()
        settingsWindowController?.show(section: section)
    }

    private func syncNotifierSettings() {
        backgroundNotifier.silenceNotificationsEnabled = settings.notifySilenceDetected
        backgroundNotifier.noteSavedNotificationsEnabled = settings.notifyNoteSaved
    }

    private func registerConfiguredScratchpadHotKey() {
        let binding = settings.scratchpadHotKey
        let ok = globalHotKeys.registerScratchpadHotKey(binding: binding) { [weak self] in
            self?.toggleScratchpadFromHotKey()
        }
        hotKeyConflicts.scratchpadConflict = binding.enabled && !ok
        if binding.enabled && !ok {
            appendLiveLog("global scratchpad hotkey (\(binding.displayString)) unavailable (conflict or registration failed)")
        }
    }

    private func registerConfiguredRecordingHotKeys() {
        let pauseBinding = settings.pauseHotKey
        let stopBinding = settings.stopHotKey
        let ok = globalHotKeys.registerRecordingHotKeys(
            pauseBinding: pauseBinding,
            stopBinding: stopBinding,
            onPause: { [weak self] in self?.togglePause() },
            onStop: { [weak self] in self?.stopRecording() }
        )
        hotKeyConflicts.pauseConflict = pauseBinding.enabled && !globalHotKeys.isPauseRegistered
        hotKeyConflicts.stopConflict = stopBinding.enabled && !globalHotKeys.isStopRegistered
        if !ok {
            appendLiveLog("one or more global recording hotkeys unavailable (conflict or registration failed)")
        }
    }

    private func reRegisterAllHotKeys() {
        registerConfiguredScratchpadHotKey()
        if recorder != nil {
            registerConfiguredRecordingHotKeys()
        } else {
            hotKeyConflicts.pauseConflict = false
            hotKeyConflicts.stopConflict = false
        }
        updateMenuBar()
        updateSettingsWindowState()
    }

    private func currentEnginePopoverState() -> EnginePopoverState {
        let rows = lastServerEntries.map { entry in
            EngineServerRowState(
                key: entry.key,
                name: entry.name,
                port: entry.port,
                running: entry.running,
                rssMB: entry.rssMB
            )
        }
        let canStop = anyServerRunning && !busy && recorder == nil && !serverStopInFlight
        return EnginePopoverState(
            servers: rows,
            isStopping: serverStopInFlight,
            canStopServers: canStop,
            stopOnQuit: shouldStopServersOnQuit(),
            statusMessage: lastServerStatusMessage
        )
    }

    private func updateSettingsWindowState() {
        guard let controller = settingsWindowController else { return }
        let storageStats = RecordingsStorageHelper.stats()
        let catalog = ASRModelCatalog.shared
        controller.update(state: SettingsViewState(
            languages: availableLanguageChoices,
            allLanguages: catalog.languages,
            pinnedLanguageIDs: settings.pinnedLanguageIDs,
            availableModels: catalog.models,
            appleSupportedLocales: appleSupportedLocales,
            modelDownloadStates: modelDownloadStates,
            configuredCloudProviders: KeychainHelper.configuredProviders(),
            templates: templates,
            engineState: currentEnginePopoverState(),
            storageStats: storageStats,
            hotKeyConflicts: hotKeyConflicts,
            isRecordingActive: recorder != nil
        ))
    }

    private func scheduleElapsedTimer() {
        elapsedTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateElapsedLabel()
        }
        RunLoop.main.add(timer, forMode: .common)
        elapsedTimer = timer
    }

    func startElapsedTimer() {
        recordingStartedAt = Date()
        elapsedAccumulated = 0
        elapsedSegmentStart = Date()
        displayElapsedAccumulated = 0
        displayElapsedSegmentStart = liveAwaitingModel ? nil : Date()
        currentElapsedText = "00:00"
        scheduleElapsedTimer()
    }

    func stopElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        if let start = elapsedSegmentStart {
            elapsedAccumulated += Date().timeIntervalSince(start)
            elapsedSegmentStart = nil
        }
        if let start = displayElapsedSegmentStart {
            displayElapsedAccumulated += Date().timeIntervalSince(start)
            displayElapsedSegmentStart = nil
        }
        if recordingStartedAt != nil {
            updateElapsedLabel()
        }
    }

    func pauseElapsedCounting() {
        if let start = elapsedSegmentStart {
            elapsedAccumulated += Date().timeIntervalSince(start)
            elapsedSegmentStart = nil
        }
        if let start = displayElapsedSegmentStart {
            displayElapsedAccumulated += Date().timeIntervalSince(start)
            displayElapsedSegmentStart = nil
        }
        updateElapsedLabel()
    }

    func resumeElapsedCounting() {
        elapsedSegmentStart = Date()
        if !liveAwaitingModel {
            displayElapsedSegmentStart = Date()
        }
        updateElapsedLabel()
    }

    func startDisplayElapsedClockIfNeeded() {
        guard !liveAwaitingModel, displayElapsedSegmentStart == nil, !isPaused else { return }
        displayElapsedSegmentStart = Date()
        if elapsedTimer != nil {
            scheduleElapsedTimer()
        }
        updateElapsedLabel()
    }

    private func currentElapsedSeconds() -> Double {
        elapsedAccumulated + (elapsedSegmentStart.map { Date().timeIntervalSince($0) } ?? 0)
    }

    private func currentDisplayElapsedSeconds() -> Double {
        displayElapsedAccumulated + (displayElapsedSegmentStart.map { Date().timeIntervalSince($0) } ?? 0)
    }

    func updateElapsedLabel() {
        guard recordingStartedAt != nil else { return }
        let total = liveAwaitingModel ? 0 : currentDisplayElapsedSeconds()
        let seconds = max(0, Int(total))
        if seconds >= 3600 {
            currentElapsedText = String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
        } else {
            currentElapsedText = String(format: "%02d:%02d", seconds / 60, seconds % 60)
        }

        if settings.silenceAlertEnabled && recorder != nil && !isPaused && canStopRecording && !liveAwaitingModel {
            let lastAudible = lastAudibleAudioAt ?? recordingStartedAt ?? Date()
            if Date().timeIntervalSince(lastAudible) >= settings.effectiveSilenceAlertSeconds {
                if !silenceWarningActive {
                    silenceWarningActive = true
                    setStatus("No playback audio detected — check volume or output.")
                    backgroundNotifier.notifySilenceDetectedIfInBackground(
                        isWindowVisible: window.isVisible && !window.isMiniaturized
                    )
                }
            }
        }
        if recorder != nil && !isViewingActiveRecording {
            updateSidebar()
        }
        updateMenuBar()
    }


    // MARK: - ASR Servers

    private struct ServerEntryStatus {
        let key: String
        let name: String
        let port: Int
        let running: Bool
        let rssMB: Double
        let lastUsed: Date?
    }

    private func shouldStopServersOnQuit() -> Bool {
        settings.stopServersOnQuit
    }

    private func setStopServersOnQuit(_ enabled: Bool) {
        settings.stopServersOnQuit = enabled
        updateEnginePopoverState()
    }

    private func updateEnginePopoverState() {
        engineButton?.showsStatusDot = anyServerRunning
        enginePopoverController?.update(state: currentEnginePopoverState())
        updateSettingsWindowState()
    }

    @objc private func stopServersClicked() {
        guard !busy, recorder == nil, !serverStopInFlight else { return }
        stopServersInBackground(reason: "manual")
    }

    private func startServerPollTimer() {
        serverPollTimer?.invalidate()
        let timer = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.refreshServerStatus()
        }
        RunLoop.main.add(timer, forMode: .common)
        serverPollTimer = timer
    }

    private func resolvedManageServersPath() -> String? {
        let fm = FileManager.default
        if fm.isExecutableFile(atPath: manageServersPath) {
            return manageServersPath
        }
        if fm.isExecutableFile(atPath: legacyManageServersPath) {
            return legacyManageServersPath
        }
        return nil
    }

    private func refreshServerStatus() {
        guard !serverCheckInFlight else { return }
        guard let scriptPath = resolvedManageServersPath() else {
            anyServerRunning = false
            lastServerEntries = []
            if !serverStopInFlight {
                lastServerStatusMessage = "ASR servers unavailable"
            }
            updateEnginePopoverState()
            return
        }
        serverCheckInFlight = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let result = self.run(scriptPath, ["status", "--json"])
            let entries = Self.parseServerStatusJSON(result.output)
            DispatchQueue.main.async {
                self.serverCheckInFlight = false
                self.applyServerStatus(entries, commandSucceeded: result.code == 0)
            }
        }
    }

    private static func parseServerStatusJSON(_ output: String) -> [ServerEntryStatus] {
        guard let data = output.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        var entries: [ServerEntryStatus] = []
        for (key, value) in root {
            guard let dict = value as? [String: Any] else { continue }
            let name = (dict["name"] as? String) ?? key
            let port = (dict["port"] as? NSNumber)?.intValue ?? 0
            let running = (dict["running"] as? Bool) ?? false
            let rssMB = (dict["rss_mb"] as? NSNumber)?.doubleValue ?? 0.0
            let lastUsed: Date?
            if let ts = (dict["last_used"] as? NSNumber)?.doubleValue, ts > 0 {
                lastUsed = Date(timeIntervalSince1970: ts)
            } else {
                lastUsed = nil
            }
            entries.append(ServerEntryStatus(key: key, name: name, port: port, running: running, rssMB: rssMB, lastUsed: lastUsed))
        }
        return entries.sorted { lhs, rhs in
            if lhs.port != rhs.port { return lhs.port < rhs.port }
            return lhs.key < rhs.key
        }
    }

    private static func formatMemory(_ rssMB: Double) -> String? {
        guard rssMB > 0 else { return nil }
        if rssMB >= 1024.0 {
            return String(format: "%.1f GB", rssMB / 1024.0)
        }
        return String(format: "%.0f MB", rssMB)
    }

    private static func formatServerStatus(_ runningEntries: [ServerEntryStatus]) -> String {
        guard !runningEntries.isEmpty else {
            return "ASR servers: off"
        }
        if runningEntries.count == 1 {
            let s = runningEntries[0]
            if let mem = formatMemory(s.rssMB) {
                return "ASR servers: \(s.name) (\(s.port), \(mem))"
            }
            return "ASR servers: \(s.name) (\(s.port))"
        }
        let names = runningEntries.map { $0.name }.joined(separator: " & ")
        let totalMB = runningEntries.reduce(0.0) { $0 + $1.rssMB }
        if let mem = formatMemory(totalMB) {
            return "ASR servers: \(names) (\(mem))"
        }
        return "ASR servers: \(names)"
    }

    private func applyServerStatus(_ entries: [ServerEntryStatus], commandSucceeded: Bool) {
        defer { updateMenuBar() }
        guard commandSucceeded, !entries.isEmpty else {
            anyServerRunning = false
            lastServerEntries = []
            if !serverStopInFlight {
                lastServerStatusMessage = "ASR server status unknown"
            }
            updateEnginePopoverState()
            return
        }
        lastServerEntries = entries
        let runningEntries = entries.filter { $0.running }
        anyServerRunning = !runningEntries.isEmpty
        if !serverStopInFlight {
            lastServerStatusMessage = nil
        }
        updateEnginePopoverState()

        if recorder != nil || busy {
            lastServerActivityAt = Date()
            return
        }

        let idleTimeout = settings.effectiveServerIdleTimeoutSeconds
        if anyServerRunning && !serverStopInFlight && idleTimeout > 0 {
            let maxLastUsedFromJSON = runningEntries.compactMap { $0.lastUsed }.max()
            let mostRecentActivity = max(lastServerActivityAt, maxLastUsedFromJSON ?? .distantPast)
            if Date().timeIntervalSince(mostRecentActivity) >= idleTimeout {
                stopServersInBackground(reason: "idle timeout")
            }
        }
    }

    private func stopServersInBackground(reason: String) {
        guard !serverStopInFlight else { return }
        guard let scriptPath = resolvedManageServersPath() else { return }
        serverStopInFlight = true
        lastServerStatusMessage = reason == "idle timeout"
            ? "Stopping idle servers…"
            : "Stopping servers…"
        updateEnginePopoverState()
        updateMenuBar()
        appendLiveLog("stopping ASR servers (\(reason))")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            _ = self.run(scriptPath, ["stop", "all"])
            DispatchQueue.main.async {
                self.serverStopInFlight = false
                self.lastServerActivityAt = Date()
                self.refreshServerStatus()
            }
        }
    }


    // MARK: - Live transcript

    private func beginLiveTranscript() {
        liveSession += 1
        removeLivePCMFile()
        liveAudioPath = nil
        livePCMPath = nil
        liveConsumedSeconds = 0
        liveLastCheckedFileSize = 0
        livePieces = []
        liveTimedSegments = []
        liveCaption = LiveCaptionAssembler()
        liveUsesNativeStream = false
        liveStreamFellBack = false
        liveStreamDidStart = false
        liveStreamFinishCompleted = false
        liveStreamFinishSession = nil
        liveStreamFinishFooter = nil
        liveStreamFinishUpdateDrawer = nil
        liveStreamModel = nil
        liveBusy = false
        liveChunkSeconds = settings.liveTranscriptChunkSeconds
        liveStartedAt = Date()
        liveTimer?.invalidate()
        liveTimer = nil
        stopLiveWarmupProcess()
        stopNativeLiveStream()
        guard settings.liveTranscriptEnabled else {
            liveRecording = false
            liveShowing = false
            liveAwaitingModel = false
            setLiveTranscript("Live transcript is turned off in Settings.", isLive: false)
            return
        }
        liveRecording = true
        liveShowing = true
        liveAwaitingModel = true
        setLiveTranscript(L10n.tr("transcript.placeholder.model_loading"), isLive: true)
        let localeID = selectedLocaleIdentifier()
        appendLiveLog("--- live session \(liveSession) started, language \(localeID)")
        let liveModel = ASRModelCatalog.shared.resolveEffectiveLiveModel(
            for: localeID,
            settings: settings,
            appleSupportedLocales: appleSupportedLocales
        )
        if liveModel.isNativeStreaming {
            liveUsesNativeStream = true
            liveStreamModel = liveModel
            liveStreamLocaleID = localeID
            liveStreamAppleLocale = ASRModelCatalog.shared.language(id: localeID)?.appleLocale ?? localeID
            appendLiveLog("native stream armed model=\(liveModel.id) runtime=\(liveModel.runtime)")
            return
        }
        startLiveChunkTimer()
        if liveModel.isServerBacked {
            startChunkModelWarmup(model: liveModel, session: liveSession)
        }
    }

    private func startLiveChunkTimer() {
        liveTimer?.invalidate()
        if displayElapsedSegmentStart == nil && displayElapsedAccumulated == 0 {
            liveAwaitingModel = true
            setLiveTranscript(L10n.tr("transcript.placeholder.model_loading"), isLive: true)
        }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.pollLiveTranscript(final: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        liveTimer = timer
    }

    private func stopLiveWarmupProcess() {
        if let process = liveWarmupProcess, process.isRunning {
            process.terminate()
        }
        liveWarmupProcess = nil
    }

    private func startChunkModelWarmup(model: ASRModelSpec, session: Int) {
        stopLiveWarmupProcess()
        guard FileManager.default.isExecutableFile(atPath: asrDispatcherPath) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: asrDispatcherPath)
        process.arguments = ["--warmup", "--model", model.id]
        process.environment = sanitizedChildEnvironment()
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let pipesGroup = DispatchGroup()
        pipesGroup.enter()
        pipesGroup.enter()
        let stdoutReader = PipeLineReader(
            onLine: { _ in },
            onEOF: { pipesGroup.leave() }
        )
        let stderrReader = PipeLineReader(
            onLine: { [weak self] line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                DispatchQueue.main.async {
                    self?.appendLiveLog("warmup stderr: \(trimmed.prefix(500))")
                }
            },
            onEOF: { pipesGroup.leave() }
        )
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                stdoutReader.finish()
            } else {
                stdoutReader.append(data)
            }
        }
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                stderrReader.finish()
            } else {
                stderrReader.append(data)
            }
        }
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.global(qos: .utility).async {
                _ = pipesGroup.wait(timeout: .now() + 2.0)
                DispatchQueue.main.async {
                    output.fileHandleForReading.readabilityHandler = nil
                    errors.fileHandleForReading.readabilityHandler = nil
                    try? output.fileHandleForReading.close()
                    try? errors.fileHandleForReading.close()
                    guard let self else { return }
                    if self.liveWarmupProcess === proc {
                        self.liveWarmupProcess = nil
                    }
                    guard session == self.liveSession, self.liveRecording else { return }
                    if proc.terminationStatus == 0 {
                        self.appendLiveLog("chunk server warmup ready model=\(model.id)")
                        self.markLiveModelReadyIfNeeded()
                    } else {
                        self.appendLiveLog("chunk server warmup exited \(proc.terminationStatus) model=\(model.id)")
                    }
                }
            }
        }
        do {
            try process.run()
            liveWarmupProcess = process
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            stdoutReader.finish()
            stderrReader.finish()
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? errors.fileHandleForReading.close()
            try? errors.fileHandleForWriting.close()
            appendLiveLog("chunk server warmup failed to start: \(error.localizedDescription)")
        }
    }

    func markLiveModelReadyIfNeeded(refreshPlaceholder: Bool = true) {
        guard liveAwaitingModel else { return }
        liveAwaitingModel = false
        if lastAudibleAudioAt == nil {
            lastAudibleAudioAt = Date()
        }
        startDisplayElapsedClockIfNeeded()
        if recorder != nil && !isPaused {
            setStatus(recordingCaptureStatus())
        }
        if refreshPlaceholder && liveShowing && liveRecording {
            let hasCaptionText = !liveCaption.displayText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasPieceText = !livePieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if !hasCaptionText && !hasPieceText {
                setLiveTranscript(L10n.tr("transcript.placeholder.listening"), isLive: true)
            }
        }
    }

    private func noteLiveAudioPath(from text: String) {
        guard (recorder != nil || liveRecording), liveAudioPath == nil else { return }
        for line in text.split(separator: "\n") where line.hasPrefix("Output file: ") {
            liveAudioPath = String(line.dropFirst("Output file: ".count)).trimmingCharacters(in: .whitespaces)
        }
        guard let liveAudioPath, !liveAudioPath.isEmpty else { return }
        let audioURL = URL(fileURLWithPath: liveAudioPath)
        let stem = RecordingsStorageHelper.stem(for: audioURL)
        let existing = libraryStore.lecture(id: stem)
        let record = LectureRecord(
            id: stem,
            title: liveTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            spaceID: liveSpaceID,
            createdAt: existing?.createdAt ?? Date(),
            updatedAt: Date(),
            durationSeconds: existing?.durationSeconds ?? 0,
            audioFileName: audioURL.lastPathComponent,
            notesFileName: existing?.notesFileName,
            transcriptFileName: existing?.transcriptFileName,
            summaryFileName: existing?.summaryFileName,
            obsidianNotePath: existing?.obsidianNotePath,
            localeIdentifier: selectedLocaleIdentifier(),
            modelID: settings.selectedModelID(for: selectedLocaleIdentifier()),
            templateID: currentSelectedTemplateID()
        )
        let shouldSelectNewRecord = (selectedLectureID == nil && !userNavigatedAwayFromPendingRecording)
        libraryStore.upsertLecture(record)
        activeRecordingID = record.id
        if shouldSelectNewRecord {
            selectedLectureID = record.id
            lectureSelection.replace(primaryID: record.id, selectedIDs: [record.id], anchorID: record.id)
        }
        if !liveNotesBuffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveLiveNotesIfNeeded()
        }
        if let supersededID = pendingReplacedDraftID {
            pendingReplacedDraftID = nil
            if supersededID != record.id {
                try? libraryStore.trashLecture(id: supersededID)
            }
        }
        updateSidebar()
        refreshSpacePopup()
    }

    private func finishLiveTranscript(updateMainDrawer: Bool = true) {
        liveTimer?.invalidate()
        liveTimer = nil
        liveRecording = false
        liveAwaitingModel = false
        stopLiveWarmupProcess()
        noteLiveAudioPath(from: recorderOutput)
        let savedLine = recorderOutput
            .split(separator: "\n")
            .first { $0.hasPrefix("Saved recording: ") }
            .map(String.init) ?? ""
        if liveUsesNativeStream && !liveStreamFellBack {
            if !liveStreamDidStart {
                appendLiveLog("native stream did not start; using chunk transcription for the saved recording")
                liveUsesNativeStream = false
                showLiveText(footer: savedLine, updateMainDrawer: updateMainDrawer)
                pollLiveTranscript(final: true)
                return
            }
            requestNativeStreamFinish(footer: savedLine, updateMainDrawer: updateMainDrawer)
            return
        }
        showLiveText(footer: savedLine, updateMainDrawer: updateMainDrawer)
        // Transcribe the remaining tail once the file is finalized.
        pollLiveTranscript(final: true)
    }

    private func noteLivePCMLine(_ line: String) {
        guard livePCMPath == nil else { return }
        let path = String(line.dropFirst("Live PCM: ".count)).trimmingCharacters(in: .whitespaces)
        guard isSafeLivePCMPath(path) else {
            appendLiveLog("ignored live PCM path outside recordings")
            return
        }
        livePCMPath = path
        if liveUsesNativeStream && !liveStreamFellBack {
            startNativeLiveStreamIfNeeded()
        } else {
            // Chunked models never read this file. Unlink it while the recorder still holds it.
            removeLivePCMFile()
        }
    }

    private func isSafeLivePCMPath(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard url.pathExtension.lowercased() == "pcm" else { return false }
        let root = LectureNotesPaths.recordingsDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let file = url.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return file.hasPrefix(prefix)
    }

    private func startNativeLiveStreamIfNeeded() {
        guard liveUsesNativeStream, !liveStreamFellBack, !liveStreamDidStart else { return }
        guard let path = livePCMPath, let model = liveStreamModel else { return }
        let session = liveSession
        switch model.runtime {
        case "apple_speech":
            let speech = AppleLiveSpeechSession()
            liveSpeechSession = speech
            liveStreamDidStart = true
            appendLiveLog("apple speech stream started locale=\(liveStreamAppleLocale)")
            speech.start(pcmURL: URL(fileURLWithPath: path), localeIdentifier: liveStreamAppleLocale) { [weak self] event in
                DispatchQueue.main.async {
                    guard let self, session == self.liveSession else { return }
                    self.handleNativeStreamEvent(event)
                }
            }
        case "llama_realtime", "nemo_speech", "cloud_gemini_live":
            startRealtimeStream(model: model, pcmPath: path, session: session)
        default:
            fallbackLiveStreamToChunks(reason: "runtime \(model.runtime) has no native stream")
        }
    }

    private func startRealtimeStream(model: ASRModelSpec, pcmPath: String, session: Int) {
        guard FileManager.default.isExecutableFile(atPath: asrDispatcherPath) else {
            fallbackLiveStreamToChunks(reason: "asr-transcribe is missing")
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: asrDispatcherPath)
        process.arguments = ["--stream-pcm", pcmPath, "--model", model.id, "--locale", liveStreamLocaleID]
        let cloudEnv = cloudEnvironment(for: model)
        process.environment = sanitizedChildEnvironment(overrides: cloudEnv)
        let input = Pipe()
        let output = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        let streamPipesGroup = DispatchGroup()
        streamPipesGroup.enter()
        streamPipesGroup.enter()
        let stderrReader = PipeLineReader(
            onLine: { [weak self] line in
                let trimmed = Self.redactSecret(line.trimmingCharacters(in: .whitespacesAndNewlines), environment: cloudEnv)
                guard !trimmed.isEmpty else { return }
                DispatchQueue.main.async {
                    self?.appendLiveLog("realtime stderr: \(trimmed.prefix(500))")
                }
            },
            onEOF: {
                streamPipesGroup.leave()
            }
        )
        let stdoutReader = PipeLineReader(
            onLine: { [weak self] line in
                DispatchQueue.main.async {
                    guard let self, session == self.liveSession else { return }
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty, trimmed.hasPrefix("{") else { return }
                    self.handleRealtimeStreamLine(trimmed)
                }
            },
            onEOF: {
                streamPipesGroup.leave()
            }
        )
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                stderrReader.finish()
            } else {
                stderrReader.append(data)
            }
        }
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                stdoutReader.finish()
            } else {
                stdoutReader.append(data)
            }
        }
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.global(qos: .utility).async {
                _ = streamPipesGroup.wait(timeout: .now() + 2.0)
                DispatchQueue.main.async {
                    errors.fileHandleForReading.readabilityHandler = nil
                    output.fileHandleForReading.readabilityHandler = nil
                    try? errors.fileHandleForReading.close()
                    try? output.fileHandleForReading.close()
                    try? input.fileHandleForWriting.close()
                    guard let self, session == self.liveSession else { return }
                    guard self.liveRealtimeProcess === proc else { return }
                    self.liveRealtimeProcess = nil
                    self.liveRealtimeInput = nil
                    if self.liveStreamFellBack { return }
                    let hasCaption = !self.liveCaption.segments.isEmpty || !self.liveCaption.partial.isEmpty
                    if !hasCaption && (proc.terminationStatus != 0 || self.liveRecording) {
                        self.fallbackLiveStreamToChunks(reason: "realtime stream exited \(proc.terminationStatus)")
                        return
                    }
                    if !self.liveRecording {
                        self.completeNativeStreamFinish()
                    }
                }
            }
        }
        do {
            try process.run()
        } catch {
            errors.fileHandleForReading.readabilityHandler = nil
            output.fileHandleForReading.readabilityHandler = nil
            stderrReader.finish()
            stdoutReader.finish()
            try? errors.fileHandleForReading.close()
            try? errors.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? input.fileHandleForReading.close()
            try? input.fileHandleForWriting.close()
            fallbackLiveStreamToChunks(reason: error.localizedDescription)
            return
        }
        liveRealtimeProcess = process
        liveRealtimeInput = input
        liveStreamDidStart = true
        appendLiveLog("realtime stream started model=\(model.id)")
    }

    private func consumeRealtimeStreamText(_ text: String) {
        liveRealtimeLineBuffer += text
        while let newlineIndex = liveRealtimeLineBuffer.firstIndex(of: "\n") {
            var line = String(liveRealtimeLineBuffer[..<newlineIndex])
            liveRealtimeLineBuffer.removeSubrange(...newlineIndex)
            if line.hasSuffix("\r") { line.removeLast() }
            line = line.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, line.hasPrefix("{") else { continue }
            handleRealtimeStreamLine(line)
        }
    }

    func handleRealtimeStreamLine(_ line: String) {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else {
            return
        }
        switch type {
        case "ready":
            appendLiveLog("realtime stream model ready")
            markLiveModelReadyIfNeeded()
        case "partial":
            markLiveModelReadyIfNeeded(refreshPlaceholder: false)
            liveCaption.appendPartial(obj["text"] as? String ?? "")
            publishLiveCaption()
        case "partial_replace":
            markLiveModelReadyIfNeeded(refreshPlaceholder: false)
            liveCaption.replacePartial(obj["text"] as? String ?? "")
            publishLiveCaption()
        case "final":
            markLiveModelReadyIfNeeded(refreshPlaceholder: false)
            let start = (obj["start"] as? NSNumber)?.doubleValue ?? 0
            let end = (obj["end"] as? NSNumber)?.doubleValue ?? start
            liveCaption.commitFinal(start: start, end: end, text: obj["text"] as? String ?? "")
            publishLiveCaption()
        case "error":
            let message = obj["message"] as? String ?? "realtime stream error"
            let hasCaption = !liveCaption.segments.isEmpty || !liveCaption.partial.isEmpty
            if !hasCaption {
                fallbackLiveStreamToChunks(reason: message)
            } else {
                appendLiveLog("realtime stream error: \(message)")
                if !liveRecording {
                    completeNativeStreamFinish()
                }
            }
        default:
            break
        }
    }

    func handleNativeStreamEvent(_ event: LiveCaptionStreamEvent) {
        switch event {
        case .ready:
            appendLiveLog("apple speech model ready")
            markLiveModelReadyIfNeeded()
        case .partialReplace, .partialAppend, .finalSegment:
            markLiveModelReadyIfNeeded(refreshPlaceholder: false)
            liveCaption.apply(event)
            publishLiveCaption()
        case .failed(let message):
            let hasCaption = !liveCaption.segments.isEmpty || !liveCaption.partial.isEmpty
            if !hasCaption {
                fallbackLiveStreamToChunks(reason: message)
            } else {
                appendLiveLog("apple speech stream error: \(message)")
                if !liveRecording {
                    completeNativeStreamFinish()
                }
            }
        case .finished:
            if !liveRecording {
                completeNativeStreamFinish()
            }
        }
    }

    private func requestNativeStreamFinish(footer: String, updateMainDrawer: Bool) {
        let session = liveSession
        liveStreamFinishSession = session
        liveStreamFinishFooter = footer
        liveStreamFinishUpdateDrawer = updateMainDrawer ? nil : false
        liveSpeechSession?.requestStop()
        _ = Self.ignoreSigpipeOnce
        if let handle = liveRealtimeInput?.fileHandleForWriting {
            try? handle.write(contentsOf: Data("stop\n".utf8))
            try? handle.close()
        }
        if liveSpeechSession == nil && liveRealtimeProcess == nil {
            completeNativeStreamFinish()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
            guard let self, session == self.liveSession else { return }
            self.completeNativeStreamFinish()
        }
    }

    private func completeNativeStreamFinish() {
        if let liveStreamFinishSession, liveStreamFinishSession != liveSession { return }
        guard liveUsesNativeStream, !liveStreamFellBack, !liveStreamFinishCompleted else { return }
        liveStreamFinishCompleted = true
        let footer = liveStreamFinishFooter
        let updateDrawer = liveStreamFinishUpdateDrawer
        liveSpeechSession = nil
        liveRealtimeProcess = nil
        liveRealtimeInput = nil
        publishLiveCaption(footer: footer, updateMainDrawer: updateDrawer)
        let shouldAlign = Self.shouldUpdateDrawerForLiveStream(
            explicitOverride: updateDrawer,
            isViewingActiveRecording: isViewingActiveRecording,
            isRecording: recorder != nil,
            activeRecordingID: activeRecordingID,
            selectedLectureID: selectedLectureID
        )
        if shouldAlign,
           let path = liveAudioPath,
           !path.isEmpty,
           let lectureID = activeRecordingID {
            let text = liveCaption.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let audioURL = URL(fileURLWithPath: path)
                startWordAlignment(
                    forLectureID: lectureID,
                    transcript: text,
                    audioURL: audioURL,
                    durationHint: currentElapsedSeconds(),
                    localeHint: liveStreamLocaleID,
                    cacheURL: TranscriptWordAligner.liveWordsSidecarURL(forAudioURL: audioURL)
                )
            }
        }
        removeLivePCMFile()
    }

    private func publishLiveCaption(footer: String? = nil, updateMainDrawer: Bool? = nil) {
        livePieces = liveCaption.segments.map(\.text)
        liveTimedSegments = liveCaption.segments
        if let path = liveAudioPath, !path.isEmpty {
            let audioURL = URL(fileURLWithPath: path)
            TranscriptPlaybackSync.saveSegments(
                liveTimedSegments,
                to: TranscriptPlaybackSync.liveSegmentsSidecarURL(forAudioURL: audioURL)
            )
            if isViewingJustRecordedOrActive(audioPath: path) {
                transcriptDrawerView.setTimedSegments(liveTimedSegments.isEmpty ? nil : liveTimedSegments)
            }
        }
        var text = liveCaption.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            text = liveRecording ? L10n.tr("transcript.placeholder.listening") : L10n.tr("transcript.placeholder.no_speech")
        }
        if let footer, !footer.isEmpty {
            text += "\n\n" + footer
        }
        setLiveTranscript(text, isLive: liveRecording, updateMainDrawer: updateMainDrawer)
    }

    private func fallbackLiveStreamToChunks(reason: String) {
        guard liveUsesNativeStream, !liveStreamFellBack else { return }
        let hasCaption = !liveCaption.segments.isEmpty || !liveCaption.partial.isEmpty
        if hasCaption {
            appendLiveLog("native stream error after captions started: \(reason)")
            return
        }
        liveStreamFellBack = true
        liveUsesNativeStream = false
        appendLiveLog("native stream failed, falling back to chunks: \(reason)")
        liveSpeechSession?.requestStop()
        liveSpeechSession = nil
        let process = liveRealtimeProcess
        liveRealtimeProcess = nil
        liveRealtimeInput = nil
        if let process, process.isRunning {
            process.terminate()
        }
        removeLivePCMFile()
        if liveTimer == nil {
            startLiveChunkTimer()
        }
        pollLiveTranscript(final: !liveRecording)
    }

    private func stopNativeLiveStream() {
        stopLiveWarmupProcess()
        liveSpeechSession?.requestStop()
        liveSpeechSession = nil
        if let process = liveRealtimeProcess, process.isRunning {
            process.terminate()
        }
        liveRealtimeProcess = nil
        liveRealtimeInput = nil
        liveRealtimeLineBuffer = ""
    }

    private func removeLivePCMFile() {
        guard let path = livePCMPath, isSafeLivePCMPath(path) else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    private func pollLiveTranscript(final: Bool) {
        if !final && isPaused { return }
        if !final && (currentElapsedSeconds() - liveConsumedSeconds) < liveChunkSeconds { return }
        guard !liveBusy else {
            if final {
                // Retry shortly; the in-flight chunk will finish first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.pollLiveTranscript(final: true)
                }
            }
            return
        }
        guard liveRecording || final else { return }
        guard let path = liveAudioPath else { return }
        if !final {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                  let size = (attrs[.size] as? NSNumber)?.uint64Value,
                  size != liveLastCheckedFileSize else {
                return
            }
            liveLastCheckedFileSize = size
        }
        liveBusy = true
        let session = liveSession
        let start = liveConsumedSeconds
        let localeId = selectedLocaleIdentifier()
        let startedAt = liveStartedAt ?? Date()
        let supportedSnapshot = appleSupportedLocales
        liveQueue.async { [weak self] in
            guard let self else { return }
            let outcome = self.transcribeLiveChunks(
                path: path,
                from: start,
                final: final,
                localeId: localeId,
                startedAt: startedAt,
                supportedLocales: supportedSnapshot
            )
            DispatchQueue.main.async {
                guard session == self.liveSession else { return }
                self.liveBusy = false
                if let outcome {
                    self.liveConsumedSeconds = outcome.consumed
                    for piece in outcome.pieces where !piece.isEmpty {
                        self.livePieces.append(piece)
                    }
                    if !outcome.segments.isEmpty {
                        self.liveTimedSegments.append(contentsOf: outcome.segments)
                        let audioURL = URL(fileURLWithPath: path)
                        TranscriptPlaybackSync.saveSegments(
                            self.liveTimedSegments,
                            to: TranscriptPlaybackSync.liveSegmentsSidecarURL(forAudioURL: audioURL)
                        )
                        if self.isViewingJustRecordedOrActive(audioPath: path) {
                            self.transcriptDrawerView.setTimedSegments(self.liveTimedSegments)
                        }
                    }
                    if outcome.didLoadModel {
                        let hasText = !outcome.pieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        self.markLiveModelReadyIfNeeded(refreshPlaceholder: !hasText)
                    }
                    if !outcome.pieces.isEmpty {
                        self.showLiveText(footer: nil)
                    }
                }
                if final && outcome?.moreExpected == true {
                    self.pollLiveTranscript(final: true)
                }
            }
        }
    }

    private struct LiveOutcome {
        var consumed: Double
        var pieces: [String]
        var segments: [TranscriptTimedSegment]
        var moreExpected: Bool
        var didLoadModel: Bool
    }

    /// Copies the in-progress recording, then transcribes each complete chunk not yet consumed.
    private func transcribeLiveChunks(
        path: String,
        from start: Double,
        final: Bool,
        localeId: String,
        startedAt: Date,
        supportedLocales: Set<String>
    ) -> LiveOutcome? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return nil }
        let chunkStep = liveChunkSeconds
        guard chunkStep.isFinite, chunkStep > 0 else { return nil }
        let work = fm.temporaryDirectory.appendingPathComponent("lecture-live-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? fm.removeItem(at: work) }
        let snapshot = work.appendingPathComponent("snapshot.m4a")
        do {
            try fm.copyItem(at: URL(fileURLWithPath: path), to: snapshot)
        } catch {
            return nil
        }
        guard let duration = audioDuration(snapshot) else { return nil }

        var consumed = start
        var pieces: [String] = []
        var segments: [TranscriptTimedSegment] = []
        var anyChunkSucceeded = false
        var index = 0
        let liveModel = ASRModelCatalog.shared.resolveEffectiveLiveModel(
            for: localeId,
            settings: settings,
            appleSupportedLocales: supportedLocales
        )
        let liveEnv = cloudEnvironment(for: liveModel)
        while true {
            let available = duration - consumed
            let take: Double
            if available >= chunkStep {
                take = chunkStep
            } else if final && available >= 0.8 {
                take = available
            } else {
                break
            }
            let segment = work.appendingPathComponent("segment-\(index).m4a")
            let output = work.appendingPathComponent("segment-\(index).txt")
            index += 1
            var text = ""
            if exportSegment(snapshot, from: consumed, to: consumed + take, dest: segment) {
                let result = run(
                    transcribePath,
                    [segment.path, output.path, localeId, "--model", liveModel.id],
                    environment: liveEnv
                )
                if result.code == 0, let saved = try? String(contentsOf: output, encoding: .utf8) {
                    anyChunkSucceeded = true
                    text = saved.trimmingCharacters(in: .whitespacesAndNewlines)
                } else if result.code != 0 {
                    let detail = Self.redactSecret(result.output.trimmingCharacters(in: .whitespacesAndNewlines), environment: liveEnv)
                    appendLiveLog("chunk transcribe failed (\(result.code)): \(detail.prefix(500))")
                }
                if text == "(no speech recognized)" { text = "" }
            }
            let chunkEnd = consumed + take
            if !text.isEmpty {
                segments.append(TranscriptTimedSegment(start: consumed, end: chunkEnd, text: text))
            }
            consumed = chunkEnd
            pieces.append(text)
            let now = Date()
            let sinceStart = now.timeIntervalSince(startedAt)
            let delay = sinceStart - chunkEnd
            #if WONDERNOTES_RELEASE
            appendLiveLog(String(format: "chunk %.1f-%.1fs locale=%@ model=%@ final=%@ shown %.1fs after start, delay %.1fs, chars=%d", consumed - take, chunkEnd, localeId, liveModel.id, final ? "yes" : "no", sinceStart, delay, text.count))
            #else
            appendLiveLog(String(format: "chunk %.1f-%.1fs locale=%@ model=%@ final=%@ shown %.1fs after start, delay %.1fs: %@", consumed - take, chunkEnd, localeId, liveModel.id, final ? "yes" : "no", sinceStart, delay, text))
            #endif
        }
        return LiveOutcome(
            consumed: consumed,
            pieces: pieces,
            segments: segments,
            moreExpected: false,
            didLoadModel: anyChunkSucceeded
        )
    }

    private func audioDuration(_ url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let rate = file.processingFormat.sampleRate
        guard rate > 0 else { return nil }
        return Double(file.length) / rate
    }

    private final class ExportResultBox: @unchecked Sendable {
        var succeeded = false
    }

    func exportSegment(_ source: URL, from start: Double, to end: Double, dest: URL) -> Bool {
        guard start.isFinite, end.isFinite, start >= 0, end > start else { return false }
        let semaphore = DispatchSemaphore(value: 0)
        let box = ExportResultBox()
        Task.detached(priority: .userInitiated) {
            defer { semaphore.signal() }
            let asset = AVURLAsset(url: source)
            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return }
            let scale: CMTimeScale = 600
            export.timeRange = CMTimeRange(
                start: CMTime(seconds: start, preferredTimescale: scale),
                end: CMTime(seconds: end, preferredTimescale: scale)
            )
            do {
                try await export.export(to: dest, as: .m4a)
                box.succeeded = true
            } catch {
                box.succeeded = false
            }
        }
        semaphore.wait()
        return box.succeeded
    }

    private func isViewingJustRecordedOrActive(audioPath: String) -> Bool {
        if let activeRecordingID, selectedLectureID == activeRecordingID {
            return true
        }
        return recordingURL?.path == audioPath
    }

    private func showLiveText(footer: String?, updateMainDrawer: Bool? = nil) {
        guard liveShowing else { return }
        var text = livePieces.joined(separator: " ")
        if text.isEmpty {
            if liveAwaitingModel {
                text = L10n.tr("transcript.placeholder.model_loading")
            } else {
                text = liveRecording ? L10n.tr("transcript.placeholder.listening") : L10n.tr("transcript.placeholder.no_speech")
            }
        }
        if let footer, !footer.isEmpty {
            text += "\n\n" + footer
        }
        setLiveTranscript(text, isLive: liveRecording, updateMainDrawer: updateMainDrawer)
    }

    private func appendLiveLog(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let data = Data((stamp + " " + line + "\n").utf8)
        let logPath = liveLogPath
        let maxLogBytes: off_t = 1024 * 1024
        liveLogQueue.async {
            let parent = URL(fileURLWithPath: logPath).deletingLastPathComponent()
            try? FileManager.default.createDirectory(
                at: parent,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            var st = stat()
            if lstat(logPath, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_size > maxLogBytes {
                let truncFD = open(logPath, O_WRONLY | O_TRUNC | O_NOFOLLOW, 0o600)
                if truncFD >= 0 {
                    close(truncFD)
                }
            }
            let fd = open(logPath, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { return }
            defer { close(fd) }
            data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                _ = Darwin.write(fd, base, raw.count)
            }
        }
    }

    static func shouldUpdateDrawerForLiveStream(
        explicitOverride: Bool?,
        isViewingActiveRecording: Bool,
        isRecording: Bool,
        activeRecordingID: String?,
        selectedLectureID: String?
    ) -> Bool {
        if let explicitOverride {
            return explicitOverride
        }
        if isViewingActiveRecording {
            return true
        }
        return !isRecording && activeRecordingID != nil && activeRecordingID == selectedLectureID
    }

    private func setLiveTranscript(_ text: String, isLive: Bool, updateMainDrawer: Bool? = nil) {
        liveTranscriptText = text
        floatingPill?.updateTranscript(text, isLive: isLive)
        let shouldUpdateDrawer = Self.shouldUpdateDrawerForLiveStream(
            explicitOverride: updateMainDrawer,
            isViewingActiveRecording: isViewingActiveRecording,
            isRecording: recorder != nil,
            activeRecordingID: activeRecordingID,
            selectedLectureID: selectedLectureID
        )
        if shouldUpdateDrawer {
            lastTranscriptText = text
            transcriptDrawerView?.updateTranscript(text, isLive: isLive)
            updateTranscriptEngineHeader()
        }
    }

    private func setTranscript(_ text: String, isLive: Bool) {
        lastTranscriptText = text
        transcriptDrawerView?.updateTranscript(text, isLive: isLive)
        if recorder == nil && (selectedLectureID == nil || selectedLectureID == activeRecordingID) {
            liveTranscriptText = text
            floatingPill?.updateTranscript(text, isLive: isLive)
        }
        updateTranscriptEngineHeader()
    }

    private func currentEngineLanguageName() -> String {
        languagePopup?.titleOfSelectedItem ?? ""
    }

    private func currentEngineModelName() -> String {
        if let modelID = currentDisplayedLecture()?.modelID,
           let model = ASRModelCatalog.shared.model(id: modelID) {
            return model.shortName
        }
        return modelPopup?.titleOfSelectedItem ?? ""
    }

    private func updateTranscriptEngineHeader() {
        guard transcriptDrawerView != nil else { return }
        let lecture = currentDisplayedLecture()
        let savedTranscript = lecture.map { libraryStore.readTranscript(for: $0) } ?? ""
        let displayed = lastTranscriptText
        let isRecording = recorder != nil && isViewingActiveRecording
        let effectiveDisplayed = TranscriptDrawerView.isLocalizedPlaceholderTranscript(displayed) ? "" : displayed
        let finished = MainWindowLayout.hasFinishedTranscript(
            savedTranscript: savedTranscript,
            displayedTranscript: effectiveDisplayed,
            isRecording: isRecording
        )
        let state = MainWindowLayout.transcriptEngineHeaderState(
            isRecording: isRecording,
            hasFinishedTranscript: finished
        )
        let languageName: String
        if let locale = lecture?.localeIdentifier, !locale.isEmpty {
            languageName = ASRModelCatalog.shared.language(id: locale)?.title
                ?? currentEngineLanguageName()
        } else {
            languageName = currentEngineLanguageName()
        }
        transcriptDrawerView.setEngineHeader(
            state: state,
            languageName: languageName,
            modelName: currentEngineModelName()
        )
        languagePopup?.isEnabled = state != .inUse
        modelPopup?.isEnabled = state != .inUse
    }

    @objc private func retranscribeCurrentLecture() {
        guard !busy, recorder == nil else { return }
        let targetLectureID = selectedLectureID
        let targetLecture = targetLectureID.flatMap { libraryStore.lecture(id: $0) }
        let targetRecordingURL = targetLecture.flatMap { libraryStore.url(forFileName: $0.audioFileName) } ?? recordingURL
        guard let targetRecordingURL, FileManager.default.fileExists(atPath: targetRecordingURL.path) else {
            setStatus("No recording available to retranscribe.")
            return
        }
        let localeId = selectedLocaleIdentifier()
        let finalModel = ASRModelCatalog.shared.resolveEffectiveFinalModel(
            for: localeId,
            settings: settings,
            appleSupportedLocales: appleSupportedLocales
        )
        let transcriptPlan = resolveTranscriptURL(for: targetRecordingURL, localeId: localeId, model: finalModel)
        let targetRecordID = targetLectureID ?? RecordingsStorageHelper.stem(for: targetRecordingURL)
        busy = true
        activePipelineLectureID = targetRecordID
        lastServerActivityAt = Date()
        setStatus(transcriptPlan.reuseURL != nil ? "Reusing transcript…" : "Retranscribing (\(finalModel.shortName))…")
        updateMenuBar()
        updateTranscriptEngineHeader()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let transcriptURL: URL
            if let reuseURL = transcriptPlan.reuseURL {
                transcriptURL = reuseURL
            } else {
                let env = self.cloudEnvironment(for: finalModel)
                let transcribed = self.run(
                    self.transcribePath,
                    [targetRecordingURL.path, transcriptPlan.target.path, localeId, "--model", finalModel.id],
                    environment: env
                )
                if transcribed.code != 0 {
                    let detail = Self.redactSecret(transcribed.output.trimmingCharacters(in: .whitespacesAndNewlines), environment: env)
                    self.appendLiveLog("retranscribe failed (\(transcribed.code)): \(detail.prefix(500))")
                    DispatchQueue.main.async {
                        self.busy = false
                        self.activePipelineLectureID = nil
                        self.setStatus("Transcription failed.")
                        self.updateMenuBar()
                        self.refreshServerStatus()
                        self.updateTranscriptEngineHeader()
                    }
                    return
                }
                transcriptURL = transcriptPlan.target
            }

            DispatchQueue.main.async {
                self.busy = false
                self.activePipelineLectureID = nil
                self.lastServerActivityAt = Date()
                if var record = self.libraryStore.lecture(id: targetRecordID) {
                    record = record.applyingRetranscribe(
                        localeIdentifier: localeId,
                        modelID: finalModel.id,
                        transcriptFileName: transcriptURL.lastPathComponent,
                        updatedAt: Date()
                    )
                    self.libraryStore.upsertLecture(record)
                    self.libraryStore.invalidateSearchCache(forLectureID: record.id)
                }
                let stillSelected = (self.selectedLectureID == targetRecordID)
                    || (self.selectedLectureID == nil && targetLectureID == nil)
                if stillSelected,
                   let transcriptText = try? String(contentsOf: transcriptURL, encoding: .utf8),
                   !transcriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let sidecar = TranscriptPlaybackSync.segmentsSidecarURL(forTranscriptURL: transcriptURL)
                    let loadedSegments = TranscriptPlaybackSync.loadSegments(from: sidecar)
                    self.transcriptDrawerView.clearPlaybackHighlight()
                    self.setTranscript(transcriptText, isLive: false)
                    self.transcriptDrawerView.setTimedSegments(loadedSegments)
                    self.startWordAlignment(
                        forLectureID: targetRecordID,
                        transcript: transcriptText,
                        audioURL: targetRecordingURL,
                        durationHint: self.libraryStore.lecture(id: targetRecordID)?.durationSeconds ?? 0,
                        localeHint: localeId,
                        cacheURL: TranscriptWordAligner.wordsSidecarURL(forTranscriptURL: transcriptURL)
                    )
                    if let lecture = self.libraryStore.lecture(id: targetRecordID) {
                        self.applyLectureEngineSelectionToPopups(lecture)
                    }
                }
                self.updateSidebar()
                self.setStatus("Transcript updated.")
                self.updateMenuBar()
                self.refreshServerStatus()
                self.updateTranscriptEngineHeader()
            }
        }
    }
}

#if !WONDERNOTES_TEST
@main
enum LectureNotesEntry {
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        HoverTooltipTiming.registerFasterTooltips()
        let app = LectureApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
#endif
