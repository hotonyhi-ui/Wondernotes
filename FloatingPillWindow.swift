import AppKit
import Foundation
import QuartzCore

enum FloatingHUDMode: String {
    case circle
    case pill
    case scratchpad
}

enum FloatingScratchpadPaneMode: String {
    case split
    case transcript
    case notes
}

struct FloatingPillState: Equatable {
    var phase: MenuBarState.Phase
    var elapsedText: String
    var isPaused: Bool
    var canStart: Bool = false
    var canPause: Bool
    var canStop: Bool
    var statusText: String
    var canInsertTimestamp: Bool = false

    var displayText: String {
        switch phase {
        case .recording, .paused:
            return elapsedText
        case .silenceDetected:
            return L10n.tr("menubar.no_audio_elapsed", elapsedText)
        case .makingNote(let s):
            return MenuBarState.compactMakingNoteLabel(s)
        case .recordingSaved:
            return L10n.tr("floating.saved")
        case .noteSaved:
            return L10n.tr("notification.note_saved.title")
        case .problem:
            return L10n.tr("menubar.status.problem")
        case .idle:
            return L10n.tr("status.ready_short")
        }
    }
}

enum FloatingScratchpadNotesPolicy {
    static func notesText(isRecording: Bool, displayedNotes: String, liveNotes: String) -> String {
        isRecording ? liveNotes : displayedNotes
    }
}

struct FloatingPillActions {
    var onStartRecording: () -> Void
    var onTogglePause: () -> Void
    var onStopRecording: () -> Void
    var onShowMainWindow: () -> Void
    var onHidePill: () -> Void
    var onNotesChanged: (String) -> Void = { _ in }
    var onInsertTimestamp: () -> Void = {}
    var onModeChanged: (FloatingHUDMode) -> Void = { _ in }
}

private final class FloatingHUDPanel: NSPanel {
    var allowsKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowsKeyFocus }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, let textView = firstResponder as? NSTextView {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = event.charactersIgnoringModifiers?.lowercased()
            let hasOnlyCommand = flags.contains(.command)
                && !flags.contains(.control)
                && !flags.contains(.option)
                && !flags.contains(.shift)
            let hasCommandShift = flags.contains([.command, .shift])
                && !flags.contains(.control)
                && !flags.contains(.option)

            if hasOnlyCommand {
                switch chars {
                case "c":
                    textView.copy(nil)
                    return true
                case "a":
                    textView.selectAll(nil)
                    return true
                case "v" where textView.isEditable:
                    textView.paste(nil)
                    return true
                case "x" where textView.isEditable:
                    textView.cut(nil)
                    return true
                case "z" where textView.isEditable && textView.allowsUndo:
                    textView.undoManager?.undo()
                    return true
                default:
                    break
                }
            } else if hasCommandShift, chars == "z", textView.isEditable, textView.allowsUndo {
                textView.undoManager?.redo()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class DraggableHeaderView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

private final class DraggableClickArea: NSView {
    var onClick: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) != nil ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let startPoint = NSEvent.mouseLocation
        var didDrag = false
        window.trackEvents(
            matching: [.leftMouseDragged, .leftMouseUp],
            timeout: .greatestFiniteMagnitude,
            mode: .eventTracking
        ) { trackedEvent, stop in
            guard let trackedEvent else { return }
            switch trackedEvent.type {
            case .leftMouseDragged:
                let cur = NSEvent.mouseLocation
                if hypot(cur.x - startPoint.x, cur.y - startPoint.y) >= 3.0 {
                    didDrag = true
                    stop.pointee = true
                }
            case .leftMouseUp:
                stop.pointee = true
            default:
                break
            }
        }
        if didDrag {
            window.performDrag(with: event)
        } else {
            onClick?()
        }
    }
}

private final class PillIconButton: HoverAwareButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureHoverChrome()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureHoverChrome()
    }

    private func configureHoverChrome() {
        wantsLayer = true
        layer?.cornerRadius = 6
        appliesDefaultHoverFill = true
    }
}

private final class PillStatusDotView: NSView {
    var dotColor: NSColor = .systemGray {
        didSet { updateColor() }
    }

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

    override func layout() {
        super.layout()
        layer?.cornerRadius = min(bounds.width, bounds.height) / 2
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }

    private func updateColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = dotColor.cgColor
        }
    }
}

private final class PassThroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class TranslucentGlassWell: NSView {
    var onLayout: ((NSSize) -> Void)?

    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        applyLayerStyling()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateLayer() {
        applyLayerStyling()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyLayerStyling()
    }

    override func layout() {
        super.layout()
        onLayout?(bounds.size)
    }

    private func applyLayerStyling() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.cornerRadius = 10
            layer?.masksToBounds = true
            layer?.borderWidth = 0.5
            layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.32).cgColor
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        }
    }
}

private final class ScratchpadSplitView: NSSplitView {
    private(set) var isDividerHovered = false
    private(set) var isDividerDragging = false

    private var dividerTrackingArea: NSTrackingArea?
    private let dividerGlowLayer = CALayer()
    private let dividerPillLayer = CALayer()

    override var dividerThickness: CGFloat { 10 }
    override var dividerColor: NSColor { .clear }
    override func drawDivider(in rect: NSRect) {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        dividerGlowLayer.zPosition = 10
        dividerPillLayer.zPosition = 11
        layer?.addSublayer(dividerGlowLayer)
        layer?.addSublayer(dividerPillLayer)
        updateDividerAppearance(animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func currentDividerRect() -> NSRect {
        guard !isHidden, arrangedSubviews.count == 2 else { return .zero }
        let first = arrangedSubviews[0]
        let second = arrangedSubviews[1]
        guard !first.isHidden, !second.isHidden else { return .zero }
        let y = isFlipped ? first.frame.maxY : second.frame.maxY
        return NSRect(x: 0, y: y, width: bounds.width, height: dividerThickness)
    }

    private func dividerHitRect() -> NSRect {
        let dividerRect = currentDividerRect()
        guard !dividerRect.isEmpty else { return .zero }
        return dividerRect.insetBy(dx: 0, dy: -2).intersection(bounds)
    }

    func refreshDividerMetrics() {
        updateDividerAppearance(animated: false)
        updateTrackingAreas()
        window?.invalidateCursorRects(for: self)
    }

    func resetHoverState() {
        isDividerHovered = false
        isDividerDragging = false
        updateDividerAppearance(animated: false)
        updateTrackingAreas()
        window?.invalidateCursorRects(for: self)
    }

    func setDividerStateForTesting(hovered: Bool, dragging: Bool) {
        isDividerHovered = hovered
        isDividerDragging = dragging
        updateDividerAppearance(animated: false)
    }

    override func layout() {
        super.layout()
        refreshDividerMetrics()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateDividerAppearance(animated: false)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let dividerTrackingArea {
            removeTrackingArea(dividerTrackingArea)
            self.dividerTrackingArea = nil
        }
        let hitRect = dividerHitRect()
        guard !hitRect.isEmpty else { return }
        let area = NSTrackingArea(
            rect: hitRect,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        dividerTrackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        let hitRect = dividerHitRect()
        if !hitRect.isEmpty {
            addCursorRect(hitRect, cursor: .resizeUpDown)
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if isDividerDragging || dividerHitRect().contains(point) {
            NSCursor.resizeUpDown.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    override func mouseEntered(with event: NSEvent) {
        isDividerHovered = true
        NSCursor.resizeUpDown.set()
        updateDividerAppearance(animated: true)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let inside = dividerHitRect().contains(point)
        if inside != isDividerHovered {
            isDividerHovered = inside
            updateDividerAppearance(animated: true)
        }
        if inside || isDividerDragging {
            NSCursor.resizeUpDown.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    override func mouseExited(with event: NSEvent) {
        isDividerHovered = false
        if !isDividerDragging {
            NSCursor.arrow.set()
            window?.invalidateCursorRects(for: self)
        }
        updateDividerAppearance(animated: true)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard dividerHitRect().contains(point) else {
            super.mouseDown(with: event)
            return
        }

        isDividerDragging = true
        updateDividerAppearance(animated: true)
        NSCursor.resizeUpDown.push()
        defer {
            isDividerDragging = false
            NSCursor.pop()
            if let window {
                let currentPoint = convert(window.mouseLocationOutsideOfEventStream, from: nil)
                isDividerHovered = dividerHitRect().contains(currentPoint)
            } else {
                isDividerHovered = false
            }
            updateDividerAppearance(animated: true)
            updateTrackingAreas()
            window?.invalidateCursorRects(for: self)
        }
        super.mouseDown(with: event)
    }

    private func updateDividerAppearance(animated: Bool) {
        let dividerRect = currentDividerRect()
        let hidden = dividerRect.isEmpty

        let pillWidth: CGFloat
        let pillHeight: CGFloat
        let glowAlpha: CGFloat

        if isDividerDragging {
            pillWidth = 68
            pillHeight = 4.5
            glowAlpha = 0.55
        } else if isDividerHovered {
            pillWidth = 54
            pillHeight = 4.0
            glowAlpha = 0.32
        } else {
            pillWidth = 36
            pillHeight = 3.0
            glowAlpha = 0.0
        }

        let applyChanges = {
            self.dividerGlowLayer.isHidden = hidden
            self.dividerPillLayer.isHidden = hidden
            guard !hidden else { return }

            self.effectiveAppearance.performAsCurrentDrawingAppearance {
                let glowWidth = max(0, dividerRect.width - 28)
                self.dividerGlowLayer.frame = NSRect(
                    x: dividerRect.minX + (dividerRect.width - glowWidth) / 2,
                    y: dividerRect.midY - 0.5,
                    width: glowWidth,
                    height: 1.0
                )
                self.dividerGlowLayer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(glowAlpha).cgColor
                self.dividerGlowLayer.opacity = glowAlpha > 0 ? 1.0 : 0.0

                self.dividerPillLayer.frame = NSRect(
                    x: dividerRect.midX - pillWidth / 2,
                    y: dividerRect.midY - pillHeight / 2,
                    width: pillWidth,
                    height: pillHeight
                )
                self.dividerPillLayer.cornerRadius = pillHeight / 2
                if self.isDividerDragging {
                    self.dividerPillLayer.backgroundColor = NSColor.controlAccentColor.cgColor
                } else if self.isDividerHovered {
                    self.dividerPillLayer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor
                } else {
                    self.dividerPillLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.24).cgColor
                }
            }
        }

        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.14)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            applyChanges()
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            applyChanges()
            CATransaction.commit()
        }
    }
}

final class FloatingPillController: NSObject, NSWindowDelegate, NSSplitViewDelegate, NSTextViewDelegate {
    private enum PrimaryMode {
        case start
        case pauseResume
        case disabled
    }

    private static let circleSize = NSSize(width: 36, height: 36)
    private static let pillSize = NSSize(width: 292, height: 36)
    private static let defaultScratchpadSize = NSSize(width: 380, height: 440)
    private static let scratchpadMinSize = NSSize(width: 360, height: 280)
    private static let scratchpadMaxSize = NSSize(width: 1000, height: 1000)
    private static let scratchpadHeaderHeight: CGFloat = 38
    private static let compactHeaderHeight: CGFloat = 36
    private static let defaultSplitRatio: CGFloat = 0.48

    private static let originXKey = "floatingPillOriginX"
    private static let originYKey = "floatingPillOriginY"
    private static let collapsedKey = "floatingPillCollapsed"
    private static let hudModeKey = "floatingHUDMode"
    private static let lastExpandedModeKey = "floatingHUDLastExpandedMode"
    private static let scratchpadWidthKey = "floatingScratchpadWidth"
    private static let scratchpadHeightKey = "floatingScratchpadHeight"
    private static let paneModeKey = "floatingScratchpadPaneMode"
    private static let splitRatioKey = "floatingScratchpadSplitRatio"

    private let panel: FloatingHUDPanel
    private let glassView: NSGlassEffectView
    private let rootContentView = NSView(frame: .zero)
    private let actions: FloatingPillActions

    private var primaryMode: PrimaryMode = .disabled
    private(set) var mode: FloatingHUDMode
    private var lastExpandedMode: FloatingHUDMode
    private var scratchpadSize: NSSize
    private(set) var paneMode: FloatingScratchpadPaneMode
    private var splitRatio: CGFloat

    private var isResizingProgrammatically = false
    private var isApplyingSplitLayout = false
    private var isSyncingNotes = false
    private var isUpdatingTranscript = false
    private var isTranscriptPinned = true
    private var lastTranscriptIsLive = false
    private var isNotesSaved = true
    private var resizeGeneration: Int = 0
    private var copyFeedbackGeneration: Int = 0
    private var lastState: FloatingPillState?

    // Header views
    private let headerView = DraggableHeaderView(frame: .zero)
    private let clickArea = DraggableClickArea(frame: NSRect(x: 0, y: 0, width: 152, height: 36))
    private let dotView = PillStatusDotView(frame: NSRect(x: 13, y: 13, width: 10, height: 10))
    private let labelField = NSTextField(frame: NSRect(x: 29, y: 9, width: 120, height: 18))
    private let primaryButton = PillIconButton(frame: NSRect(x: 156, y: 6, width: 24, height: 24))
    private let stopButton = PillIconButton(frame: NSRect(x: 182, y: 6, width: 24, height: 24))
    private let paneModeControl = NSSegmentedControl(labels: [L10n.tr("floating.pane.split"), L10n.tr("notes.mode.live"), L10n.tr("pane.notes")], trackingMode: .selectOne, target: nil, action: nil)
    private let expandButton = PillIconButton(frame: NSRect(x: 208, y: 6, width: 24, height: 24))
    private let collapseButton = PillIconButton(frame: NSRect(x: 234, y: 6, width: 24, height: 24))
    private let closeButton = PillIconButton(frame: NSRect(x: 260, y: 6, width: 22, height: 24))

    // Scratchpad body views
    private let bodyContainer = NSView(frame: .zero)
    private let splitView = ScratchpadSplitView(frame: .zero)

    private let transcriptWell = TranslucentGlassWell(frame: NSRect(x: 0, y: 0, width: 360, height: 180))
    private let transcriptHeaderView = NSView(frame: .zero)
    private let transcriptTitleLabel = NSTextField(labelWithString: L10n.tr("pane.transcript"))
    private let jumpToLatestButton = HoverAwareButton(title: L10n.tr("transcript.latest"), target: nil, action: nil)
    private let copyTranscriptButton = PillIconButton(frame: .zero)
    private let transcriptScrollView = NSScrollView(frame: .zero)
    private let transcriptTextView = NSTextView(frame: NSRect(x: 0, y: 0, width: 340, height: 150))

    private let notesWell = TranslucentGlassWell(frame: NSRect(x: 0, y: 0, width: 360, height: 180))
    private let notesHeaderView = NSView(frame: .zero)
    private let notesTitleLabel = NSTextField(labelWithString: L10n.tr("floating.my_notes"))
    private let notesSavedLabel = NSTextField(labelWithString: L10n.tr("notes.auto_saved"))
    private let timestampButton = HoverAwareButton(title: "⌘T", target: nil, action: nil)
    private let notesScrollView = NSScrollView(frame: .zero)
    private let notesTextView = ObsidianMarkdownNotesTextView(frame: NSRect(x: 0, y: 0, width: 340, height: 150))
    private let notesPlaceholderLabel = PassThroughLabel(labelWithString: L10n.tr("floating.notes_placeholder"))

    var isVisible: Bool {
        panel.isVisible
    }

    var isKeyWindow: Bool {
        panel.isKeyWindow
    }

    var isCollapsed: Bool {
        mode == .circle
    }

    var isScratchpadExpanded: Bool {
        mode == .scratchpad
    }

    var primaryButtonForTesting: NSButton {
        primaryButton
    }

    var panelFrameForTesting: NSRect {
        panel.frame
    }

    var collapseButtonForTesting: NSButton {
        collapseButton
    }

    var expandButtonForTesting: NSButton {
        expandButton
    }

    var paneModeControlForTesting: NSSegmentedControl {
        paneModeControl
    }

    var notesTextViewForTesting: NSTextView {
        notesTextView
    }

    var notesMarkdownEditor: ObsidianMarkdownNotesTextView {
        notesTextView
    }

    var transcriptTextViewForTesting: NSTextView {
        transcriptTextView
    }

    var jumpToLatestButtonForTesting: NSButton {
        jumpToLatestButton
    }

    var copyTranscriptButtonForTesting: NSButton {
        copyTranscriptButton
    }

    var isSplitDividerHoveredForTesting: Bool {
        splitView.isDividerHovered
    }

    var isSplitDividerDraggingForTesting: Bool {
        splitView.isDividerDragging
    }

    func setSplitDividerHoverForTesting(hovered: Bool, dragging: Bool = false) {
        splitView.setDividerStateForTesting(hovered: hovered, dragging: dragging)
    }

    var timestampButtonForTesting: NSButton {
        timestampButton
    }

    var notesSavedLabelForTesting: NSTextField {
        notesSavedLabel
    }

    var panelForTesting: NSPanel {
        panel
    }

    init(actions: FloatingPillActions) {
        self.actions = actions

        let defaults = UserDefaults.standard
        let initialMode: FloatingHUDMode
        if let rawMode = defaults.string(forKey: Self.hudModeKey),
           let parsedMode = FloatingHUDMode(rawValue: rawMode) {
            initialMode = parsedMode
        } else if defaults.bool(forKey: Self.collapsedKey) {
            initialMode = .circle
        } else {
            initialMode = .pill
        }
        self.mode = initialMode
        defaults.set(initialMode == .circle, forKey: Self.collapsedKey)

        if let rawLast = defaults.string(forKey: Self.lastExpandedModeKey),
           let parsedLast = FloatingHUDMode(rawValue: rawLast),
           parsedLast == .pill || parsedLast == .scratchpad {
            self.lastExpandedMode = parsedLast
        } else {
            self.lastExpandedMode = .pill
        }

        let storedWidth = defaults.object(forKey: Self.scratchpadWidthKey) != nil
            ? defaults.double(forKey: Self.scratchpadWidthKey)
            : Double(Self.defaultScratchpadSize.width)
        let storedHeight = defaults.object(forKey: Self.scratchpadHeightKey) != nil
            ? defaults.double(forKey: Self.scratchpadHeightKey)
            : Double(Self.defaultScratchpadSize.height)
        let safeWidth = storedWidth.isFinite ? storedWidth : Double(Self.defaultScratchpadSize.width)
        let safeHeight = storedHeight.isFinite ? storedHeight : Double(Self.defaultScratchpadSize.height)
        self.scratchpadSize = NSSize(
            width: Self.clamp(CGFloat(safeWidth), min: Self.scratchpadMinSize.width, max: Self.scratchpadMaxSize.width),
            height: Self.clamp(CGFloat(safeHeight), min: Self.scratchpadMinSize.height, max: Self.scratchpadMaxSize.height)
        )

        if let rawPane = defaults.string(forKey: Self.paneModeKey),
           let parsedPane = FloatingScratchpadPaneMode(rawValue: rawPane) {
            self.paneMode = parsedPane
        } else {
            self.paneMode = .split
        }

        let storedRatio = defaults.object(forKey: Self.splitRatioKey) != nil
            ? defaults.double(forKey: Self.splitRatioKey)
            : Double(Self.defaultSplitRatio)
        let safeRatio = storedRatio.isFinite ? storedRatio : Double(Self.defaultSplitRatio)
        self.splitRatio = Self.clamp(CGFloat(safeRatio), min: 0.2, max: 0.8)

        let initialSize: NSSize
        switch initialMode {
        case .circle:
            initialSize = Self.circleSize
        case .pill:
            initialSize = Self.pillSize
        case .scratchpad:
            initialSize = self.scratchpadSize
        }

        let initialOrigin = Self.initialOrigin(forSize: initialSize)
        let contentRect = NSRect(origin: initialOrigin, size: initialSize)
        var initialMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        if initialMode == .scratchpad {
            initialMask.insert(.resizable)
        }
        self.panel = FloatingHUDPanel(
            contentRect: contentRect,
            styleMask: initialMask,
            backing: .buffered,
            defer: false
        )
        self.glassView = NSGlassEffectView(frame: NSRect(origin: .zero, size: initialSize))
        super.init()

        configurePanelProperties(for: initialMode, lockedSize: initialSize)

        glassView.style = .regular
        glassView.cornerRadius = (initialMode == .scratchpad) ? 16 : 18
        glassView.autoresizingMask = [.width, .height]

        rootContentView.frame = glassView.bounds
        rootContentView.autoresizingMask = [.width, .height]
        glassView.contentView = rootContentView

        setupHeaderViews()
        setupScratchpadBodyViews()

        panel.contentView = glassView
        panel.delegate = self

        applyLayout(forMode: initialMode, targetSize: initialSize)
        if initialMode == .scratchpad {
            applyPaneMode()
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppLanguageDidChange),
            name: .appLanguageDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        let panelToClose = panel
        splitView.delegate = nil
        notesTextView.delegate = nil
        panelToClose.delegate = nil
        if Thread.isMainThread {
            panelToClose.orderOut(nil)
        } else {
            DispatchQueue.main.async {
                panelToClose.orderOut(nil)
            }
        }
    }

    @objc private func handleAppLanguageDidChange() {
        refreshLocalization()
    }

    func refreshLocalization() {
        paneModeControl.setLabel(L10n.tr("floating.pane.split"), forSegment: 0)
        paneModeControl.setLabel(L10n.tr("notes.mode.live"), forSegment: 1)
        paneModeControl.setLabel(L10n.tr("pane.notes"), forSegment: 2)
        paneModeControl.toolTip = L10n.tr("floating.switch_layout")
        transcriptTitleLabel.stringValue = L10n.tr("pane.transcript")
        jumpToLatestButton.title = L10n.tr("transcript.latest")
        jumpToLatestButton.toolTip = L10n.tr("floating.jump_latest_tooltip")
        copyTranscriptButton.toolTip = L10n.tr("transcript.copy_accessibility")
        notesTitleLabel.stringValue = L10n.tr("floating.my_notes")
        notesSavedLabel.stringValue = isNotesSaved ? L10n.tr("notes.auto_saved") : L10n.tr("menubar.saving")
        timestampButton.toolTip = L10n.tr("floating.insert_timestamp_tooltip")
        notesPlaceholderLabel.stringValue = L10n.tr("floating.notes_placeholder")
        collapseButton.toolTip = L10n.tr("floating.shrink_to_circle")
        stopButton.toolTip = L10n.tr("menu.recording.stop")
        applyLayout(forMode: mode, targetSize: panel.frame.size)
        if let lastState {
            update(lastState)
        } else {
            labelField.stringValue = L10n.tr("status.ready_short")
            primaryButton.toolTip = L10n.tr("status.ready_short")
            updateClickAreaTooltip()
        }
    }

    // MARK: - Public Visibility & Mode API

    func show() {
        panel.orderFrontRegardless()
    }

    func hide() {
        if panel.isKeyWindow {
            panel.makeFirstResponder(nil)
        }
        panel.orderOut(nil)
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func setCollapsed(_ collapsed: Bool, animated: Bool = true) {
        if collapsed {
            setMode(.circle, animated: animated)
        } else if mode == .circle {
            setMode(lastExpandedMode, animated: animated)
        } else {
            setMode(mode, animated: animated)
        }
    }

    func toggleCollapsed() {
        setCollapsed(!isCollapsed, animated: true)
    }

    func setMode(_ newMode: FloatingHUDMode, animated: Bool = true) {
        let previousMode = mode
        if newMode == .circle, previousMode != .circle {
            lastExpandedMode = previousMode
            UserDefaults.standard.set(previousMode.rawValue, forKey: Self.lastExpandedModeKey)
        } else if newMode == .pill || newMode == .scratchpad {
            lastExpandedMode = newMode
            UserDefaults.standard.set(newMode.rawValue, forKey: Self.lastExpandedModeKey)
        }

        mode = newMode
        let defaults = UserDefaults.standard
        defaults.set(newMode.rawValue, forKey: Self.hudModeKey)
        defaults.set(newMode == .circle, forKey: Self.collapsedKey)

        let targetSize = size(for: newMode)
        let activeVisibleFrame = currentVisibleFrame()
        let target = Self.targetFrame(from: panel.frame, targetSize: targetSize, within: activeVisibleFrame)

        glassView.cornerRadius = (newMode == .scratchpad) ? 16 : 18

        resizeGeneration += 1
        let generation = resizeGeneration
        isResizingProgrammatically = true

        preparePanelForTransition(to: newMode, targetSize: target.size, animated: animated)
        applyLayout(forMode: newMode, targetSize: target.size)

        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(target, display: true)
            }, completionHandler: { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.resizeGeneration == generation else { return }
                    self.finalizePanelTransition(to: newMode, lockedSize: target.size)
                    self.isResizingProgrammatically = false
                    self.persistOrigin(self.panel.frame.origin)
                }
            })
        } else {
            panel.setFrame(target, display: true)
            finalizePanelTransition(to: newMode, lockedSize: target.size)
            isResizingProgrammatically = false
            persistOrigin(target.origin)
        }

        if newMode != previousMode {
            actions.onModeChanged(newMode)
        }
    }

    func toggleScratchpad(animated: Bool = true) {
        if mode == .scratchpad {
            setMode(.pill, animated: animated)
        } else {
            setMode(.scratchpad, animated: animated)
        }
    }

    func focusNotesEditor(ensureVisible: Bool = true) {
        if ensureVisible {
            if mode != .scratchpad {
                setMode(.scratchpad, animated: false)
            }
            if paneMode == .transcript {
                setPaneMode(.split)
            }
            panel.allowsKeyFocus = true
            panel.makeKeyAndOrderFront(nil)
        } else if isVisible, mode == .scratchpad {
            if paneMode == .transcript {
                setPaneMode(.split)
            }
            panel.allowsKeyFocus = true
            panel.makeKey()
        }
        panel.makeFirstResponder(notesTextView)
    }

    func setPaneMode(_ newPaneMode: FloatingScratchpadPaneMode) {
        paneMode = newPaneMode
        UserDefaults.standard.set(newPaneMode.rawValue, forKey: Self.paneModeKey)
        syncPaneModeControlSelection()
        applyPaneMode()
    }

    func syncNotes(_ text: String, saved: Bool) {
        if notesTextView.string != text {
            isSyncingNotes = true
            notesTextView.string = text
            notesPlaceholderLabel.isHidden = !text.isEmpty
            isSyncingNotes = false
        }
        setNotesSaved(saved)
    }

    func setNotesSaved(_ saved: Bool) {
        isNotesSaved = saved
        notesSavedLabel.stringValue = saved ? L10n.tr("notes.auto_saved") : L10n.tr("menubar.saving")
    }

    func updateTranscript(_ text: String, isLive: Bool) {
        lastTranscriptIsLive = isLive
        let visibleRect = transcriptScrollView.contentView.bounds
        let documentHeight = transcriptScrollView.documentView?.bounds.height ?? transcriptTextView.bounds.height
        let shouldScroll = Self.shouldAutoScroll(
            visibleRect: visibleRect,
            documentHeight: documentHeight,
            isPinned: isTranscriptPinned
        )

        isUpdatingTranscript = true
        defer { isUpdatingTranscript = false }

        transcriptTextView.string = text
        if let container = transcriptTextView.textContainer {
            transcriptTextView.layoutManager?.ensureLayout(for: container)
        }

        if text.isEmpty {
            isTranscriptPinned = true
        } else if isLive && shouldScroll {
            isTranscriptPinned = true
            scrollTranscriptToBottom()
        }
        updateJumpToLatestVisibility()
    }

    func insertTimestampText(_ elapsedText: String) -> String? {
        let trimmed = elapsedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let (safeRange, insertion) = Self.formattedTimestampInsertion(
            currentText: notesTextView.string,
            selectedRange: notesTextView.selectedRange(),
            elapsedText: trimmed
        )

        if notesTextView.shouldChangeText(in: safeRange, replacementString: insertion) {
            notesTextView.replaceCharacters(in: safeRange, with: insertion)
            notesTextView.didChangeText()
            notesTextView.scrollRangeToVisible(notesTextView.selectedRange())
        }
        return notesTextView.string
    }

    func update(_ state: FloatingPillState) {
        lastState = state
        dotView.dotColor = dotColor(for: state.phase)
        labelField.stringValue = state.displayText
        updateClickAreaTooltip()

        if state.canPause {
            primaryMode = .pauseResume
            let pauseSymbol = state.isPaused ? "play.fill" : "pause.fill"
            let pauseDesc = state.isPaused ? L10n.tr("floating.resume_recording") : L10n.tr("floating.pause_recording")
            primaryButton.image = makeIconImage(symbolName: pauseSymbol, accessibilityDescription: pauseDesc)
            primaryButton.toolTip = pauseDesc
            primaryButton.isEnabled = true
        } else if state.canStart {
            primaryMode = .start
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.systemRed]))
            let image = NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: L10n.tr("pill.start_recording"))?
                .withSymbolConfiguration(config)
            image?.isTemplate = false
            primaryButton.image = image
            primaryButton.toolTip = L10n.tr("pill.start_recording")
            primaryButton.isEnabled = true
        } else {
            primaryMode = .disabled
            primaryButton.image = makeIconImage(symbolName: "record.circle", accessibilityDescription: state.displayText)
            primaryButton.toolTip = state.displayText
            primaryButton.isEnabled = false
        }

        stopButton.toolTip = L10n.tr("menu.recording.stop")
        stopButton.isEnabled = state.canStop
        timestampButton.isEnabled = state.canInsertTimestamp
    }

    func triggerPrimaryActionForTesting() {
        handlePrimaryAction()
    }

    // MARK: - NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        guard !isResizingProgrammatically else { return }
        persistOrigin(panel.frame.origin)
    }

    func windowDidResize(_ notification: Notification) {
        let size = panel.frame.size
        layoutContents(for: size, mode: mode)
        guard !isResizingProgrammatically, mode == .scratchpad else { return }

        let clampedWidth = Self.clamp(size.width, min: Self.scratchpadMinSize.width, max: Self.scratchpadMaxSize.width)
        let clampedHeight = Self.clamp(size.height, min: Self.scratchpadMinSize.height, max: Self.scratchpadMaxSize.height)
        scratchpadSize = NSSize(width: clampedWidth, height: clampedHeight)

        let defaults = UserDefaults.standard
        defaults.set(Double(clampedWidth), forKey: Self.scratchpadWidthKey)
        defaults.set(Double(clampedHeight), forKey: Self.scratchpadHeightKey)
        persistOrigin(panel.frame.origin)
    }

    // MARK: - NSSplitViewDelegate

    func splitView(_ splitView: NSSplitView, shouldHideDividerAt dividerIndex: Int) -> Bool {
        paneMode != .split
    }

    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        guard paneMode == .split else { return proposedMinimumPosition }
        return max(proposedMinimumPosition, splitView.bounds.height * 0.2)
    }

    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        guard paneMode == .split else { return proposedMaximumPosition }
        return min(proposedMaximumPosition, splitView.bounds.height * 0.8)
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard !isApplyingSplitLayout,
              mode == .scratchpad,
              paneMode == .split,
              !splitView.isHidden,
              transcriptWell.superview === splitView,
              notesWell.superview === splitView,
              !transcriptWell.isHidden,
              !notesWell.isHidden else {
            return
        }
        let usable = splitView.bounds.height - splitView.dividerThickness
        guard usable > 1 else { return }
        let ratio = Self.clamp(transcriptWell.frame.height / usable, min: 0.2, max: 0.8)
        splitRatio = ratio
        UserDefaults.standard.set(Double(ratio), forKey: Self.splitRatioKey)
        splitView.refreshDividerMetrics()
        if isTranscriptPinned && !transcriptTextView.string.isEmpty {
            isUpdatingTranscript = true
            scrollTranscriptToBottom()
            isUpdatingTranscript = false
        }
        updateJumpToLatestVisibility()
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        guard let textView = notification.object as? NSTextView,
              textView === notesTextView else {
            return
        }
        notesPlaceholderLabel.isHidden = !notesTextView.string.isEmpty
        guard !isSyncingNotes else { return }
        actions.onNotesChanged(notesTextView.string)
    }

    // MARK: - Static Geometry & Helpers

    static func targetFrame(from currentFrame: NSRect, targetSize: NSSize, within visibleFrame: NSRect) -> NSRect {
        let safeVisibleX = visibleFrame.origin.x.isFinite ? visibleFrame.origin.x : 0
        let safeVisibleY = visibleFrame.origin.y.isFinite ? visibleFrame.origin.y : 0
        let safeVisibleW = (visibleFrame.size.width.isFinite && visibleFrame.size.width > 0) ? visibleFrame.size.width : 1440
        let safeVisibleH = (visibleFrame.size.height.isFinite && visibleFrame.size.height > 0) ? visibleFrame.size.height : 900
        let safeVisible = NSRect(x: safeVisibleX, y: safeVisibleY, width: safeVisibleW, height: safeVisibleH)

        let safeTargetW = (targetSize.width.isFinite && targetSize.width >= 0) ? targetSize.width : pillSize.width
        let safeTargetH = (targetSize.height.isFinite && targetSize.height >= 0) ? targetSize.height : pillSize.height

        let width = min(safeTargetW, safeVisible.width)
        let height = min(safeTargetH, safeVisible.height)

        let curW = (currentFrame.size.width.isFinite && currentFrame.size.width >= 0) ? currentFrame.size.width : width
        let curH = (currentFrame.size.height.isFinite && currentFrame.size.height >= 0) ? currentFrame.size.height : height
        let curX = currentFrame.origin.x.isFinite ? currentFrame.origin.x : (safeVisible.maxX - curW - 16)
        let curY = currentFrame.origin.y.isFinite ? currentFrame.origin.y : (safeVisible.maxY - curH - 16)
        let safeCurrent = NSRect(x: curX, y: curY, width: curW, height: curH)

        let rawX = safeCurrent.midX >= safeVisible.midX
            ? safeCurrent.maxX - width
            : safeCurrent.minX
        let rawY = safeCurrent.maxY - height
        let minX = safeVisible.minX
        let maxX = max(safeVisible.minX, safeVisible.maxX - width)
        let minY = safeVisible.minY
        let maxY = max(safeVisible.minY, safeVisible.maxY - height)
        let finalX = rawX.isFinite ? min(max(rawX, minX), maxX) : minX
        let finalY = rawY.isFinite ? min(max(rawY, minY), maxY) : minY
        return NSRect(
            x: finalX,
            y: finalY,
            width: width,
            height: height
        )
    }

    static func targetFrame(from currentFrame: NSRect, collapsed: Bool, within visibleFrame: NSRect) -> NSRect {
        targetFrame(from: currentFrame, targetSize: collapsed ? circleSize : pillSize, within: visibleFrame)
    }

    static func shouldAutoScroll(
        visibleRect: NSRect,
        documentHeight: CGFloat,
        isPinned: Bool,
        tolerance: CGFloat = 28
    ) -> Bool {
        if isPinned {
            return true
        }
        return visibleRect.maxY >= documentHeight - tolerance
    }

    static func formattedTimestampInsertion(
        currentText: String,
        selectedRange: NSRange,
        elapsedText: String
    ) -> (range: NSRange, insertion: String) {
        let nsText = currentText as NSString
        let location = min(max(0, selectedRange.location), nsText.length)
        let length = min(max(0, selectedRange.length), nsText.length - location)
        let safeRange = NSRange(location: location, length: length)
        let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
        let lineContent = nsText.substring(with: lineRange).trimmingCharacters(in: .newlines)
        let needsNewline = !lineContent.isEmpty && location > lineRange.location
        let insertion = (needsNewline ? "\n" : "") + "[\(elapsedText)] "
        return (safeRange, insertion)
    }

    // MARK: - Setup

    private func setupHeaderViews() {
        rootContentView.addSubview(headerView)

        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 5
        dotView.dotColor = .systemGray
        clickArea.addSubview(dotView)

        labelField.isEditable = false
        labelField.isSelectable = false
        labelField.isBezeled = false
        labelField.drawsBackground = false
        labelField.alignment = .left
        labelField.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        labelField.textColor = .labelColor
        labelField.lineBreakMode = .byTruncatingTail
        labelField.usesSingleLineMode = true
        labelField.maximumNumberOfLines = 1
        labelField.stringValue = L10n.tr("status.ready_short")
        clickArea.addSubview(labelField)

        clickArea.onClick = { [weak self] in
            self?.handleClickAreaTap()
        }
        headerView.addSubview(clickArea)

        configureIconButton(primaryButton, symbolName: "record.circle", accessibilityDescription: L10n.tr("status.ready_short"), action: #selector(handlePrimaryAction))
        primaryButton.toolTip = L10n.tr("status.ready_short")
        primaryButton.isEnabled = false
        headerView.addSubview(primaryButton)

        configureIconButton(stopButton, symbolName: "stop.fill", accessibilityDescription: L10n.tr("menu.recording.stop"), action: #selector(handleStopRecording))
        stopButton.isEnabled = false
        headerView.addSubview(stopButton)

        paneModeControl.controlSize = .small
        paneModeControl.segmentStyle = .automatic
        paneModeControl.target = self
        paneModeControl.action = #selector(handlePaneModeSegmentChanged)
        paneModeControl.toolTip = L10n.tr("floating.switch_layout")
        syncPaneModeControlSelection()
        headerView.addSubview(paneModeControl)

        configureIconButton(
            expandButton,
            symbolName: "chevron.down",
            accessibilityDescription: L10n.tr("floating.expand_scratchpad"),
            action: #selector(handleExpandOrCollapseScratchpad),
            pointSize: 11
        )
        expandButton.toolTip = L10n.tr("floating.expand_scratchpad_shortcut")
        headerView.addSubview(expandButton)

        configureIconButton(
            collapseButton,
            symbolName: "arrow.down.right.and.arrow.up.left",
            accessibilityDescription: L10n.tr("floating.shrink_to_circle"),
            action: #selector(handleCollapsePill),
            pointSize: 10
        )
        collapseButton.toolTip = L10n.tr("floating.shrink_to_circle")
        headerView.addSubview(collapseButton)

        configureIconButton(closeButton, symbolName: "xmark", accessibilityDescription: L10n.tr("floating.hide_pill"), action: #selector(handleHidePill))
        closeButton.toolTip = L10n.tr("floating.hide_pill")
        headerView.addSubview(closeButton)
    }

    private func setupScratchpadBodyViews() {
        rootContentView.addSubview(bodyContainer)

        splitView.isVertical = false
        splitView.delegate = self
        splitView.autoresizingMask = [.width, .height]
        bodyContainer.addSubview(splitView)

        // Transcript well
        transcriptTitleLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        transcriptTitleLabel.textColor = .secondaryLabelColor
        transcriptHeaderView.addSubview(transcriptTitleLabel)

        jumpToLatestButton.isBordered = false
        jumpToLatestButton.bezelStyle = .inline
        jumpToLatestButton.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        jumpToLatestButton.contentTintColor = .controlAccentColor
        jumpToLatestButton.target = self
        jumpToLatestButton.action = #selector(handleJumpToLatest)
        jumpToLatestButton.toolTip = L10n.tr("floating.jump_latest_tooltip")
        jumpToLatestButton.isHidden = true
        jumpToLatestButton.wantsLayer = true
        jumpToLatestButton.layer?.cornerRadius = 6
        jumpToLatestButton.appliesDefaultHoverFill = true
        transcriptHeaderView.addSubview(jumpToLatestButton)

        configureIconButton(
            copyTranscriptButton,
            symbolName: "doc.on.doc",
            accessibilityDescription: L10n.tr("transcript.copy_accessibility"),
            action: #selector(handleCopyTranscript),
            pointSize: 10.5
        )
        copyTranscriptButton.toolTip = L10n.tr("transcript.copy_accessibility")
        transcriptHeaderView.addSubview(copyTranscriptButton)

        transcriptScrollView.drawsBackground = false
        transcriptScrollView.hasVerticalScroller = true
        transcriptScrollView.hasHorizontalScroller = false
        transcriptScrollView.autohidesScrollers = true
        transcriptScrollView.borderType = .noBorder
        transcriptScrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTranscriptBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: transcriptScrollView.contentView
        )

        transcriptTextView.isEditable = false
        transcriptTextView.isSelectable = true
        transcriptTextView.isRichText = false
        transcriptTextView.drawsBackground = false
        transcriptTextView.font = NSFont.systemFont(ofSize: 12.5)
        transcriptTextView.textColor = .labelColor
        transcriptTextView.textContainerInset = NSSize(width: 6, height: 6)
        transcriptTextView.isVerticallyResizable = true
        transcriptTextView.isHorizontallyResizable = false
        transcriptTextView.autoresizingMask = [.width]
        transcriptTextView.textContainer?.widthTracksTextView = true
        transcriptTextView.textContainer?.containerSize = NSSize(width: 340, height: CGFloat.greatestFiniteMagnitude)
        transcriptScrollView.documentView = transcriptTextView

        transcriptWell.addSubview(transcriptHeaderView)
        transcriptWell.addSubview(transcriptScrollView)
        transcriptWell.onLayout = { [weak self] size in
            self?.layoutTranscriptWell(size: size)
        }

        // Notes well
        notesTitleLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        notesTitleLabel.textColor = .secondaryLabelColor
        notesHeaderView.addSubview(notesTitleLabel)

        notesSavedLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        notesSavedLabel.textColor = .tertiaryLabelColor
        notesSavedLabel.alignment = .right
        notesHeaderView.addSubview(notesSavedLabel)

        timestampButton.isBordered = false
        timestampButton.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        timestampButton.image = makeIconImage(symbolName: "clock", accessibilityDescription: L10n.tr("settings.shortcuts.in_app.insert_timestamp"), pointSize: 10.5)
        timestampButton.imagePosition = .imageLeading
        timestampButton.target = self
        timestampButton.action = #selector(handleTimestampButton)
        timestampButton.toolTip = L10n.tr("floating.insert_timestamp_tooltip")
        timestampButton.isEnabled = false
        timestampButton.wantsLayer = true
        timestampButton.layer?.cornerRadius = 6
        timestampButton.appliesDefaultHoverFill = true
        notesHeaderView.addSubview(timestampButton)

        notesScrollView.drawsBackground = false
        notesScrollView.hasVerticalScroller = true
        notesScrollView.hasHorizontalScroller = false
        notesScrollView.autohidesScrollers = true
        notesScrollView.borderType = .noBorder

        notesTextView.isEditable = true
        notesTextView.isSelectable = true
        notesTextView.isRichText = false
        notesTextView.allowsUndo = true
        notesTextView.isAutomaticQuoteSubstitutionEnabled = false
        notesTextView.drawsBackground = false
        notesTextView.textColor = .labelColor
        notesTextView.textContainerInset = NSSize(width: 6, height: 6)
        notesTextView.isVerticallyResizable = true
        notesTextView.isHorizontallyResizable = false
        notesTextView.autoresizingMask = [.width]
        notesTextView.textContainer?.widthTracksTextView = true
        notesTextView.textContainer?.containerSize = NSSize(width: 340, height: CGFloat.greatestFiniteMagnitude)
        notesTextView.delegate = self
        notesTextView.editingMode = .livePreview
        notesTextView.floatingSelectionToolbarEnabled = false
        notesTextView.onInsertTimestampRequested = { [weak self] in
            guard let self, self.lastState?.canInsertTimestamp == true else { return }
            self.actions.onInsertTimestamp()
        }
        notesScrollView.documentView = notesTextView

        notesPlaceholderLabel.font = NSFont.systemFont(ofSize: 12.5)
        notesPlaceholderLabel.textColor = .placeholderTextColor
        notesPlaceholderLabel.isEditable = false
        notesPlaceholderLabel.isSelectable = false
        notesPlaceholderLabel.drawsBackground = false

        notesWell.addSubview(notesHeaderView)
        notesWell.addSubview(notesScrollView)
        notesWell.addSubview(notesPlaceholderLabel)
        notesWell.onLayout = { [weak self] size in
            self?.layoutNotesWell(size: size)
        }

        splitView.addArrangedSubview(transcriptWell)
        splitView.addArrangedSubview(notesWell)
    }

    // MARK: - Panel Configuration

    private func configurePanelProperties(for mode: FloatingHUDMode, lockedSize: NSSize) {
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false

        if mode == .scratchpad {
            panel.allowsKeyFocus = true
            panel.minSize = Self.scratchpadMinSize
            panel.maxSize = Self.scratchpadMaxSize
        } else {
            panel.allowsKeyFocus = false
            panel.minSize = lockedSize
            panel.maxSize = lockedSize
        }
    }

    private func preparePanelForTransition(to newMode: FloatingHUDMode, targetSize: NSSize, animated: Bool) {
        if newMode == .scratchpad {
            panel.allowsKeyFocus = true
            if !panel.styleMask.contains(.resizable) {
                panel.styleMask.insert(.resizable)
            }
            reapplyChromeProperties()
            panel.minSize = Self.scratchpadMinSize
            panel.maxSize = Self.scratchpadMaxSize
        } else {
            panel.makeFirstResponder(nil)
            panel.allowsKeyFocus = false
            if panel.isKeyWindow && panel.isVisible {
                if NSApp.isActive {
                    NSApp.mainWindow?.makeKey()
                } else {
                    panel.orderOut(nil)
                    panel.orderFrontRegardless()
                }
            }
            if panel.styleMask.contains(.resizable) {
                panel.styleMask.remove(.resizable)
            }
            reapplyChromeProperties()
            if animated {
                let curSize = panel.frame.size
                panel.minSize = NSSize(width: min(curSize.width, targetSize.width), height: min(curSize.height, targetSize.height))
                panel.maxSize = NSSize(width: max(curSize.width, targetSize.width), height: max(curSize.height, targetSize.height))
            } else {
                panel.minSize = targetSize
                panel.maxSize = targetSize
            }
        }
    }

    private func finalizePanelTransition(to newMode: FloatingHUDMode, lockedSize: NSSize) {
        if newMode == .scratchpad {
            applyPaneMode()
            if isTranscriptPinned && !transcriptTextView.string.isEmpty {
                scrollTranscriptToBottom()
            }
        } else {
            panel.minSize = lockedSize
            panel.maxSize = lockedSize
        }
    }

    private func reapplyChromeProperties() {
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false
    }

    // MARK: - Layout

    private func applyLayout(forMode mode: FloatingHUDMode, targetSize: NSSize) {
        switch mode {
        case .circle:
            labelField.isHidden = true
            primaryButton.isHidden = true
            stopButton.isHidden = true
            paneModeControl.isHidden = true
            expandButton.isHidden = true
            collapseButton.isHidden = true
            closeButton.isHidden = true
            bodyContainer.isHidden = true
        case .pill:
            labelField.isHidden = false
            primaryButton.isHidden = false
            stopButton.isHidden = false
            paneModeControl.isHidden = true
            expandButton.isHidden = false
            collapseButton.isHidden = false
            closeButton.isHidden = false
            bodyContainer.isHidden = true

            expandButton.image = makeIconImage(symbolName: "chevron.down", accessibilityDescription: L10n.tr("floating.expand_scratchpad"), pointSize: 11)
            expandButton.toolTip = L10n.tr("floating.expand_scratchpad_shortcut")
            closeButton.toolTip = L10n.tr("floating.hide_pill")
        case .scratchpad:
            labelField.isHidden = false
            primaryButton.isHidden = false
            stopButton.isHidden = false
            paneModeControl.isHidden = false
            expandButton.isHidden = false
            collapseButton.isHidden = false
            closeButton.isHidden = false
            bodyContainer.isHidden = false

            expandButton.image = makeIconImage(symbolName: "chevron.up", accessibilityDescription: L10n.tr("floating.collapse_to_pill"), pointSize: 11)
            expandButton.toolTip = L10n.tr("floating.collapse_to_pill")
            closeButton.toolTip = L10n.tr("floating.hide_scratchpad")
        }

        layoutContents(for: targetSize, mode: mode)
        updateClickAreaTooltip()
    }

    private func layoutContents(for size: NSSize, mode: FloatingHUDMode) {
        rootContentView.frame = NSRect(origin: .zero, size: size)
        let headerHeight: CGFloat = (mode == .scratchpad) ? Self.scratchpadHeaderHeight : Self.compactHeaderHeight
        headerView.frame = NSRect(x: 0, y: size.height - headerHeight, width: size.width, height: headerHeight)

        switch mode {
        case .circle:
            clickArea.frame = NSRect(x: 0, y: 0, width: size.width, height: headerHeight)
            dotView.frame = NSRect(x: 12, y: 12, width: 12, height: 12)
            dotView.layer?.cornerRadius = 6

        case .pill:
            clickArea.frame = NSRect(x: 0, y: 0, width: 152, height: headerHeight)
            dotView.frame = NSRect(x: 13, y: 13, width: 10, height: 10)
            dotView.layer?.cornerRadius = 5
            labelField.frame = NSRect(x: 29, y: 9, width: 120, height: 18)
            primaryButton.frame = NSRect(x: 156, y: 6, width: 24, height: 24)
            stopButton.frame = NSRect(x: 182, y: 6, width: 24, height: 24)
            expandButton.frame = NSRect(x: 208, y: 6, width: 24, height: 24)
            collapseButton.frame = NSRect(x: 234, y: 6, width: 24, height: 24)
            closeButton.frame = NSRect(x: 260, y: 6, width: 22, height: 24)

        case .scratchpad:
            let rightPad: CGFloat = 10
            let btnY: CGFloat = 7
            let closeX = size.width - rightPad - 22
            closeButton.frame = NSRect(x: closeX, y: btnY, width: 22, height: 24)

            let collapseX = closeX - 2 - 24
            collapseButton.frame = NSRect(x: collapseX, y: btnY, width: 24, height: 24)

            let expandX = collapseX - 2 - 24
            expandButton.frame = NSRect(x: expandX, y: btnY, width: 24, height: 24)

            let maxAllowedPaneW = max(116, expandX - 6 - (40 + 4 + 24 + 2 + 24 + 6))
            let paneW: CGFloat = min(maxAllowedPaneW, max(116, ceil(paneModeControl.fittingSize.width)))
            let paneX = expandX - 6 - paneW
            paneModeControl.frame = NSRect(x: paneX, y: 8, width: paneW, height: 22)

            let stopX = paneX - 6 - 24
            stopButton.frame = NSRect(x: stopX, y: btnY, width: 24, height: 24)

            let primaryX = stopX - 2 - 24
            primaryButton.frame = NSRect(x: primaryX, y: btnY, width: 24, height: 24)

            let clickWidth = max(40, primaryX - 4)
            clickArea.frame = NSRect(x: 0, y: 0, width: clickWidth, height: headerHeight)
            dotView.frame = NSRect(x: 13, y: 14, width: 10, height: 10)
            dotView.layer?.cornerRadius = 5
            labelField.frame = NSRect(x: 29, y: 10, width: max(0, clickWidth - 33), height: 18)

            let bodyRect = NSRect(
                x: 10,
                y: 10,
                width: max(0, size.width - 20),
                height: max(0, size.height - headerHeight - 10)
            )
            bodyContainer.frame = bodyRect
            splitView.frame = NSRect(origin: .zero, size: bodyRect.size)
            applyPaneMode()
        }
    }

    private func layoutTranscriptWell(size: NSSize) {
        let headerH: CGFloat = 22
        let scrollH = max(0, size.height - headerH)
        transcriptHeaderView.frame = NSRect(x: 0, y: size.height - headerH, width: size.width, height: headerH)

        let copyX = max(10, size.width - 8 - 20)
        copyTranscriptButton.frame = NSRect(x: copyX, y: 1, width: 20, height: 20)

        let titleMaxW = max(48, copyX - 16)
        let titleW = min(titleMaxW, max(60, ceil(transcriptTitleLabel.intrinsicContentSize.width) + 2))
        transcriptTitleLabel.frame = NSRect(x: 10, y: 3, width: titleW, height: 16)

        let minLatestX = transcriptTitleLabel.frame.maxX + 6
        let desiredLatestW = max(56, ceil(jumpToLatestButton.intrinsicContentSize.width) + 12)
        let latestW = min(desiredLatestW, max(0, copyX - 6 - minLatestX))
        let latestX = max(minLatestX, copyX - 6 - latestW)
        jumpToLatestButton.frame = NSRect(x: latestX, y: 2, width: latestW, height: 18)

        transcriptScrollView.frame = NSRect(x: 0, y: 0, width: size.width, height: scrollH)
        let contentW = max(1, transcriptScrollView.contentSize.width)
        let contentH = max(1, transcriptScrollView.contentSize.height)
        transcriptTextView.minSize = NSSize(width: 0, height: contentH)
        transcriptTextView.textContainer?.containerSize = NSSize(width: contentW, height: CGFloat.greatestFiniteMagnitude)
    }

    private func layoutNotesWell(size: NSSize) {
        let headerH: CGFloat = 22
        let scrollH = max(0, size.height - headerH)
        notesHeaderView.frame = NSRect(x: 0, y: size.height - headerH, width: size.width, height: headerH)

        let tsW = max(46, min(72, ceil(timestampButton.intrinsicContentSize.width) + 8))
        let tsX = max(82, size.width - 8 - tsW)
        timestampButton.frame = NSRect(x: tsX, y: 1, width: tsW, height: 20)

        let titleW = min(max(60, ceil(notesTitleLabel.intrinsicContentSize.width) + 2), max(60, tsX - 24))
        notesTitleLabel.frame = NSRect(x: 10, y: 3, width: titleW, height: 16)

        let minSavedX = notesTitleLabel.frame.maxX + 6
        let desiredSavedW = max(60, ceil(notesSavedLabel.intrinsicContentSize.width) + 4)
        let savedW = min(desiredSavedW, max(0, tsX - 6 - minSavedX))
        let savedX = max(minSavedX, tsX - 6 - savedW)
        notesSavedLabel.frame = NSRect(x: savedX, y: 3, width: savedW, height: 15)

        notesScrollView.frame = NSRect(x: 0, y: 0, width: size.width, height: scrollH)
        let contentW = max(1, notesScrollView.contentSize.width)
        let contentH = max(1, notesScrollView.contentSize.height)
        notesTextView.minSize = NSSize(width: 0, height: contentH)
        notesTextView.textContainer?.containerSize = NSSize(width: contentW, height: CGFloat.greatestFiniteMagnitude)

        notesPlaceholderLabel.frame = NSRect(
            x: 11,
            y: max(0, scrollH - 24),
            width: max(0, size.width - 22),
            height: 18
        )
    }

    private func applyPaneMode() {
        isApplyingSplitLayout = true
        defer { isApplyingSplitLayout = false }

        let wasNotesFirstResponder = (panel.firstResponder === notesTextView)
        let bodyBounds = bodyContainer.bounds

        switch paneMode {
        case .split:
            if transcriptWell.superview === bodyContainer {
                transcriptWell.removeFromSuperview()
            }
            if notesWell.superview === bodyContainer {
                notesWell.removeFromSuperview()
            }
            if transcriptWell.superview !== splitView {
                splitView.addArrangedSubview(transcriptWell)
            }
            if notesWell.superview !== splitView {
                splitView.addArrangedSubview(notesWell)
            }
            // Ensure consistent top/bottom order if notesWell was re-added first
            if splitView.arrangedSubviews.first !== transcriptWell {
                splitView.removeArrangedSubview(transcriptWell)
                transcriptWell.removeFromSuperview()
                splitView.insertArrangedSubview(transcriptWell, at: 0)
            }
            splitView.isHidden = false
            transcriptWell.isHidden = false
            notesWell.isHidden = false
            transcriptWell.autoresizingMask = []
            notesWell.autoresizingMask = []
            splitView.frame = bodyBounds
            splitView.adjustSubviews()
            let usable = splitView.bounds.height - splitView.dividerThickness
            if usable > 1 {
                splitView.setPosition(usable * splitRatio, ofDividerAt: 0)
            }
            splitView.refreshDividerMetrics()

        case .transcript:
            splitView.resetHoverState()
            splitView.isHidden = true
            if transcriptWell.superview === splitView {
                splitView.removeArrangedSubview(transcriptWell)
                transcriptWell.removeFromSuperview()
            }
            if notesWell.superview === splitView {
                splitView.removeArrangedSubview(notesWell)
            }
            notesWell.removeFromSuperview()
            if transcriptWell.superview !== bodyContainer {
                bodyContainer.addSubview(transcriptWell)
            }
            transcriptWell.isHidden = false
            transcriptWell.autoresizingMask = [.width, .height]
            transcriptWell.frame = bodyBounds

        case .notes:
            splitView.resetHoverState()
            splitView.isHidden = true
            if transcriptWell.superview === splitView {
                splitView.removeArrangedSubview(transcriptWell)
            }
            transcriptWell.removeFromSuperview()
            if notesWell.superview === splitView {
                splitView.removeArrangedSubview(notesWell)
                notesWell.removeFromSuperview()
            }
            if notesWell.superview !== bodyContainer {
                bodyContainer.addSubview(notesWell)
            }
            notesWell.isHidden = false
            notesWell.autoresizingMask = [.width, .height]
            notesWell.frame = bodyBounds
        }

        transcriptWell.needsLayout = true
        notesWell.needsLayout = true
        bodyContainer.layoutSubtreeIfNeeded()

        if wasNotesFirstResponder && paneMode != .transcript {
            panel.makeFirstResponder(notesTextView)
        }
        if isTranscriptPinned && !transcriptTextView.string.isEmpty && paneMode != .notes {
            if let container = transcriptTextView.textContainer {
                transcriptTextView.layoutManager?.ensureLayout(for: container)
            }
            scrollTranscriptToBottom()
        }
    }

    private func syncPaneModeControlSelection() {
        switch paneMode {
        case .split:
            paneModeControl.selectedSegment = 0
        case .transcript:
            paneModeControl.selectedSegment = 1
        case .notes:
            paneModeControl.selectedSegment = 2
        }
    }

    // MARK: - Helpers

    private func size(for mode: FloatingHUDMode) -> NSSize {
        switch mode {
        case .circle:
            return Self.circleSize
        case .pill:
            return Self.pillSize
        case .scratchpad:
            return scratchpadSize
        }
    }

    private func currentVisibleFrame() -> NSRect {
        let screens = NSScreen.screens
        let centerPoint = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        return Self.screen(containingOrClosestTo: centerPoint, in: screens)?.visibleFrame
            ?? (NSScreen.main ?? screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func persistOrigin(_ origin: NSPoint) {
        let defaults = UserDefaults.standard
        defaults.set(Double(origin.x), forKey: Self.originXKey)
        defaults.set(Double(origin.y), forKey: Self.originYKey)
    }

    private func scrollTranscriptToBottom() {
        let docHeight = transcriptTextView.bounds.height
        let visibleHeight = transcriptScrollView.contentView.bounds.height
        let targetY = max(0, docHeight - visibleHeight)
        transcriptScrollView.contentView.scroll(to: NSPoint(x: 0, y: targetY))
        transcriptScrollView.reflectScrolledClipView(transcriptScrollView.contentView)
    }

    private func updateJumpToLatestVisibility() {
        let visibleRect = transcriptScrollView.contentView.bounds
        let documentHeight = transcriptScrollView.documentView?.bounds.height ?? transcriptTextView.bounds.height
        let hasOverflow = documentHeight > visibleRect.height + 4
        jumpToLatestButton.isHidden = !lastTranscriptIsLive || isTranscriptPinned || !hasOverflow
    }

    private func updateClickAreaTooltip() {
        if isCollapsed {
            let summary = lastState.map(collapsedSummary(for:)) ?? L10n.tr("status.ready_short")
            clickArea.toolTip = L10n.tr("floating.click_to_expand", summary)
        } else if let state = lastState {
            clickArea.toolTip = state.statusText.isEmpty ? state.displayText : state.statusText
        } else {
            clickArea.toolTip = L10n.tr("menu.window.show")
        }
    }

    private func collapsedSummary(for state: FloatingPillState) -> String {
        switch state.phase {
        case .recording:
            return state.elapsedText.isEmpty ? L10n.tr("menubar.status.recording") : L10n.tr("sidebar.live.recording_elapsed", state.elapsedText)
        case .paused:
            return state.elapsedText.isEmpty ? L10n.tr("menubar.status.paused") : L10n.tr("sidebar.live.paused_elapsed", state.elapsedText)
        case .silenceDetected:
            return state.elapsedText.isEmpty ? L10n.tr("floating.no_audio") : L10n.tr("floating.no_audio_elapsed", state.elapsedText)
        case .idle:
            if state.statusText.isEmpty || state.statusText == "Ready." || state.statusText == L10n.tr("status.ready") {
                return state.displayText
            }
            return state.statusText
        case .makingNote, .recordingSaved, .noteSaved, .problem:
            return state.statusText.isEmpty ? state.displayText : state.statusText
        }
    }

    private func configureIconButton(
        _ button: NSButton,
        symbolName: String,
        accessibilityDescription: String,
        action: Selector,
        pointSize: CGFloat = 11
    ) {
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.imagePosition = .imageOnly
        button.image = makeIconImage(symbolName: symbolName, accessibilityDescription: accessibilityDescription, pointSize: pointSize)
        button.target = self
        button.action = action
    }

    private func makeIconImage(symbolName: String, accessibilityDescription: String, pointSize: CGFloat = 11) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription)?.withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    private func dotColor(for phase: MenuBarState.Phase) -> NSColor {
        switch phase {
        case .recording:
            return .systemRed
        case .paused, .silenceDetected, .problem:
            return .systemOrange
        case .makingNote:
            return .systemBlue
        case .recordingSaved, .noteSaved:
            return .systemGreen
        case .idle:
            return .systemGray
        }
    }

    private static func clamp(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        guard value.isFinite else { return minVal }
        return Swift.min(Swift.max(value, minVal), maxVal)
    }

    private static func initialOrigin(forSize size: NSSize) -> NSPoint {
        let screens = NSScreen.screens
        let defaultFrame = (NSScreen.main ?? screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let defaults = UserDefaults.standard
        let rawOrigin: NSPoint
        let targetFrame: NSRect
        if defaults.object(forKey: originXKey) != nil,
           defaults.object(forKey: originYKey) != nil {
            let storedX = defaults.double(forKey: originXKey)
            let storedY = defaults.double(forKey: originYKey)
            if storedX.isFinite, storedY.isFinite {
                rawOrigin = NSPoint(x: storedX, y: storedY)
                targetFrame = screen(containingOrClosestTo: rawOrigin, in: screens)?.visibleFrame ?? defaultFrame
            } else {
                targetFrame = defaultFrame
                rawOrigin = NSPoint(
                    x: targetFrame.maxX - size.width - 16,
                    y: targetFrame.maxY - size.height - 16
                )
            }
        } else {
            targetFrame = defaultFrame
            rawOrigin = NSPoint(
                x: targetFrame.maxX - size.width - 16,
                y: targetFrame.maxY - size.height - 16
            )
        }

        let minX = targetFrame.minX
        let maxX = max(targetFrame.minX, targetFrame.maxX - size.width)
        let minY = targetFrame.minY
        let maxY = max(targetFrame.minY, targetFrame.maxY - size.height)
        return NSPoint(
            x: min(max(rawOrigin.x, minX), maxX),
            y: min(max(rawOrigin.y, minY), maxY)
        )
    }

    private static func screen(containingOrClosestTo point: NSPoint, in screens: [NSScreen]) -> NSScreen? {
        if let containing = screens.first(where: { $0.visibleFrame.contains(point) }) {
            return containing
        }
        return screens.min { lhs, rhs in
            distanceSquared(from: point, to: lhs.visibleFrame) < distanceSquared(from: point, to: rhs.visibleFrame)
        }
    }

    private static func distanceSquared(from point: NSPoint, to rect: NSRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }

    // MARK: - Actions & Notifications

    @objc private func handlePrimaryAction() {
        switch primaryMode {
        case .start:
            actions.onStartRecording()
        case .pauseResume:
            actions.onTogglePause()
        case .disabled:
            break
        }
    }

    @objc private func handleStopRecording() {
        actions.onStopRecording()
    }

    @objc private func handleClickAreaTap() {
        if mode == .circle {
            setMode(lastExpandedMode, animated: true)
        } else {
            actions.onShowMainWindow()
        }
    }

    @objc private func handleExpandOrCollapseScratchpad() {
        if mode == .scratchpad {
            setMode(.pill, animated: true)
        } else {
            setMode(.scratchpad, animated: true)
        }
    }

    @objc private func handleCollapsePill() {
        setMode(.circle, animated: true)
    }

    @objc private func handleHidePill() {
        actions.onHidePill()
    }

    @objc private func handlePaneModeSegmentChanged() {
        switch paneModeControl.selectedSegment {
        case 0:
            setPaneMode(.split)
        case 1:
            setPaneMode(.transcript)
        case 2:
            setPaneMode(.notes)
        default:
            break
        }
    }

    @objc private func handleJumpToLatest() {
        isTranscriptPinned = true
        jumpToLatestButton.isHidden = true
        scrollTranscriptToBottom()
    }

    @objc private func handleCopyTranscript() {
        let text = transcriptTextView.string
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        copyFeedbackGeneration += 1
        let generation = copyFeedbackGeneration
        copyTranscriptButton.image = makeIconImage(symbolName: "checkmark", accessibilityDescription: "Copied", pointSize: 10.5)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.copyFeedbackGeneration == generation else { return }
            self.copyTranscriptButton.image = self.makeIconImage(
                symbolName: "doc.on.doc",
                accessibilityDescription: L10n.tr("transcript.copy_accessibility"),
                pointSize: 10.5
            )
        }
    }

    @objc private func handleTimestampButton() {
        actions.onInsertTimestamp()
    }

    @objc private func handleTranscriptBoundsDidChange(_ notification: Notification) {
        guard !isUpdatingTranscript,
              !isResizingProgrammatically,
              !isApplyingSplitLayout,
              !splitView.isDividerDragging,
              mode == .scratchpad else {
            return
        }
        let visibleRect = transcriptScrollView.contentView.bounds
        let documentHeight = transcriptScrollView.documentView?.bounds.height ?? transcriptTextView.bounds.height
        let pinned = visibleRect.maxY >= documentHeight - 28
        isTranscriptPinned = pinned
        updateJumpToLatestVisibility()
    }
}
