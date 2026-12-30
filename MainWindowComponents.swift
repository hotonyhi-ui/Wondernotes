import AppKit
import Foundation
import QuartzCore

// MARK: - Theme

enum MainWindowTheme {
    static let bgCanvas = color(0xFFFFFF, 0x1C1C1E, name: "MainWindow.bgCanvas")
    static let bgDrawer = color(0xF6F6F7, 0x242427, name: "MainWindow.bgDrawer")
    static let bgChip = color(0xF2F2F5, 0x2C2C30, name: "MainWindow.bgChip")
    static let bgChipActive = color(0xE5E5EA, 0x3A3A3F, name: "MainWindow.bgChipActive")
    static let bgGlassWarnTint = color(0xFFF7E6, 0x3A2B12, lightAlpha: 0.92, darkAlpha: 0.92, name: "MainWindow.bgGlassWarnTint")
    static let bgTimestampBadge = color(0xF0F2F5, 0x2F3136, name: "MainWindow.bgTimestampBadge")
    static let bgTimestampLink = color(0xEBF3FF, 0x1D3557, name: "MainWindow.bgTimestampLink")
    static let bgTranscriptPlaying = color(0x007AFF, 0x0A84FF, lightAlpha: 0.14, darkAlpha: 0.24, name: "MainWindow.bgTranscriptPlaying")
    static let textTranscriptUpcoming = color(0x9A9AA0, 0x6E6E73, name: "MainWindow.textTranscriptUpcoming")
    static let accentLinkText = color(0x0066CC, 0x64B5F6, name: "MainWindow.accentLinkText")
    static let bgLiveCard = color(0xFFF2F1, 0x3D1C1B, name: "MainWindow.bgLiveCard")
    static let borderLiveCard = color(0xFFD3D0, 0x6E2B28, name: "MainWindow.borderLiveCard")
    static let borderSubtle = color(0xE5E5EA, 0x36363A, name: "MainWindow.borderSubtle")
    static let borderGlass = color(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.14, name: "MainWindow.borderGlass")
    static let dangerTint = color(0xFF3B30, 0xFF453A, lightAlpha: 0.13, darkAlpha: 0.20, name: "MainWindow.dangerTint")
    static let stateRecording = color(0xFF3B30, 0xFF453A, name: "MainWindow.stateRecording")
    static let stateWarning = color(0xFF9500, 0xFF9F0A, name: "MainWindow.stateWarning")
    static let stateSaved = color(0x34C759, 0x30D158, name: "MainWindow.stateSaved")

    static func color(
        _ lightHex: UInt32,
        _ darkHex: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1,
        name: String
    ) -> NSColor {
        NSColor(name: NSColor.Name(name)) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? darkHex : lightHex
            let alpha = isDark ? darkAlpha : lightAlpha
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha
            )
        }
    }

    fileprivate static func resolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
        var resolved = color.cgColor
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = color.cgColor
        }
        return resolved
    }

    static func hoveredFill(from color: NSColor, appearance: NSAppearance? = nil) -> NSColor {
        var result = color
        let targetAppearance = appearance ?? NSAppearance.currentDrawing()
        targetAppearance.performAsCurrentDrawingAppearance {
            guard let rgb = color.usingColorSpace(.sRGB) else {
                result = color
                return
            }
            let brightness = (rgb.redComponent * 0.299) + (rgb.greenComponent * 0.587) + (rgb.blueComponent * 0.114)
            if brightness > 0.65 {
                result = rgb.blended(withFraction: 0.16, of: .black) ?? rgb
            } else {
                result = rgb.blended(withFraction: 0.18, of: .white) ?? rgb
            }
        }
        return result
    }
}

// MARK: - Pane mode switch

final class PaneModeSwitch: NSView {
    private let control = NSSegmentedControl(
        labels: [L10n.tr("pane.notes"), L10n.tr("pane.both"), L10n.tr("pane.transcript")],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private(set) var mode: MainWindowLayout.PaneMode
    var onChange: ((MainWindowLayout.PaneMode) -> Void)?
    private var languageChangeObserver: NSObjectProtocol?

    var segmentTitles: [String] {
        (0..<control.segmentCount).map { control.label(forSegment: $0) ?? "" }
    }

    init(mode: MainWindowLayout.PaneMode) {
        self.mode = mode
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        control.translatesAutoresizingMaskIntoConstraints = false
        control.segmentStyle = .rounded
        control.controlSize = .small
        control.font = .systemFont(ofSize: 11, weight: .medium)
        control.target = self
        control.action = #selector(handleChange)
        control.setAccessibilityLabel(L10n.tr("pane.view"))
        control.toolTip = L10n.tr("pane.view")
        addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: leadingAnchor),
            control.trailingAnchor.constraint(equalTo: trailingAnchor),
            control.topAnchor.constraint(equalTo: topAnchor),
            control.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 24),
        ])
        apply(mode)
        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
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
        control.setLabel(L10n.tr("pane.notes"), forSegment: 0)
        control.setLabel(L10n.tr("pane.both"), forSegment: 1)
        control.setLabel(L10n.tr("pane.transcript"), forSegment: 2)
        control.setAccessibilityLabel(L10n.tr("pane.view"))
        control.toolTip = L10n.tr("pane.view")
    }

    func select(_ mode: MainWindowLayout.PaneMode) {
        apply(mode)
    }

    private func apply(_ mode: MainWindowLayout.PaneMode) {
        self.mode = mode
        switch mode {
        case .notes:
            control.selectedSegment = 0
        case .both:
            control.selectedSegment = 1
        case .transcript:
            control.selectedSegment = 2
        }
    }

    @objc private func handleChange() {
        let next: MainWindowLayout.PaneMode
        switch control.selectedSegment {
        case 0:
            next = .notes
        case 2:
            next = .transcript
        default:
            next = .both
        }
        apply(next)
        onChange?(next)
    }
}

// MARK: - Pointer hover

enum HoverTooltipTiming {
    static let defaultsKey = "NSInitialToolTipDelay"
    static let initialDelayMilliseconds = 400

    static func registerFasterTooltips(defaults: UserDefaults = .standard) {
        defaults.register(defaults: [defaultsKey: initialDelayMilliseconds])
    }
}

class HoverAwareButton: NSButton {
    private var hoverTrackingArea: NSTrackingArea?
    private(set) var isPointerHovered = false
    var appliesDefaultHoverFill = false
    var onHoverAppearance: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
        refreshPointerHoverFromMouseLocation()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        setPointerHovered(isEnabled && !isHiddenOrHasHiddenAncestor)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        setPointerHovered(false)
    }

    override var isEnabled: Bool {
        didSet {
            if !isEnabled {
                setPointerHovered(false)
            } else {
                pointerHoverDidChange()
            }
        }
    }

    override var isHidden: Bool {
        didSet {
            if isHidden {
                setPointerHovered(false)
            } else {
                refreshPointerHoverFromMouseLocation()
            }
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        setPointerHovered(false)
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        refreshPointerHoverFromMouseLocation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            setPointerHovered(false)
        } else {
            refreshPointerHoverFromMouseLocation()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        pointerHoverDidChange()
    }

    func setPointerHovered(_ hovered: Bool) {
        guard isPointerHovered != hovered else { return }
        isPointerHovered = hovered
        pointerHoverDidChange()
    }

    func pointerHoverDidChange() {
        if appliesDefaultHoverFill {
            applyDefaultPointerHoverFill()
        }
        onHoverAppearance?(isPointerHovered && isEnabled)
    }

    func applyDefaultPointerHoverFill() {
        wantsLayer = true
        if (layer?.cornerRadius ?? 0) == 0 {
            layer?.cornerRadius = 6
        }
        if isPointerHovered && isEnabled {
            layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.bgChipActive, for: self)
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    private func refreshPointerHoverFromMouseLocation() {
        guard let window, isEnabled, !isHiddenOrHasHiddenAncestor else {
            setPointerHovered(false)
            return
        }
        let local = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        setPointerHovered(bounds.contains(local))
    }
}

class HoverAwarePopUpButton: NSPopUpButton {
    private var hoverTrackingArea: NSTrackingArea?
    private(set) var isPointerHovered = false

    override init(frame buttonFrame: NSRect, pullsDown flag: Bool) {
        super.init(frame: buttonFrame, pullsDown: flag)
        registerMenuObservers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerMenuObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func registerMenuObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePopUpWillOpen(_:)),
            name: NSPopUpButton.willPopUpNotification,
            object: self
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuDidEndTracking(_:)),
            name: NSMenu.didEndTrackingNotification,
            object: nil
        )
    }

    @objc private func handlePopUpWillOpen(_ notification: Notification) {
        setPointerHovered(false)
    }

    @objc private func handleMenuDidEndTracking(_ notification: Notification) {
        guard let trackedMenu = notification.object as? NSMenu, trackedMenu === menu else { return }
        refreshPointerHoverFromMouseLocation()
    }

    override var isEnabled: Bool {
        didSet {
            if !isEnabled {
                setPointerHovered(false)
            } else {
                pointerHoverDidChange()
            }
        }
    }

    override var isHidden: Bool {
        didSet {
            if isHidden {
                setPointerHovered(false)
            } else {
                refreshPointerHoverFromMouseLocation()
            }
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        setPointerHovered(false)
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        refreshPointerHoverFromMouseLocation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            setPointerHovered(false)
        } else {
            refreshPointerHoverFromMouseLocation()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        pointerHoverDidChange()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
        refreshPointerHoverFromMouseLocation()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        setPointerHovered(isEnabled && !isHiddenOrHasHiddenAncestor)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        setPointerHovered(false)
    }

    func setPointerHovered(_ hovered: Bool) {
        guard isPointerHovered != hovered else { return }
        isPointerHovered = hovered
        pointerHoverDidChange()
    }

    func pointerHoverDidChange() {
        wantsLayer = true
        if (layer?.cornerRadius ?? 0) == 0 {
            layer?.cornerRadius = 6
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (isPointerHovered && isEnabled)
                ? MainWindowTheme.bgChipActive.cgColor
                : NSColor.clear.cgColor
        }
    }

    private func refreshPointerHoverFromMouseLocation() {
        guard let window, isEnabled, !isHiddenOrHasHiddenAncestor else {
            setPointerHovered(false)
            return
        }
        let local = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        setPointerHovered(bounds.contains(local))
    }
}

// MARK: - Window Frame Helper

enum WindowFrameHelper {
    private static func finite(_ value: CGFloat, fallback: CGFloat = 0) -> CGFloat {
        value.isFinite ? value : fallback
    }

    private static func sanitizedVisibleFrame(_ visibleFrame: NSRect) -> NSRect {
        let x = finite(visibleFrame.origin.x, fallback: 0)
        let y = finite(visibleFrame.origin.y, fallback: 0)
        let width = max(0, finite(visibleFrame.size.width, fallback: 1440))
        let height = max(0, finite(visibleFrame.size.height, fallback: 900))
        return NSRect(x: x, y: y, width: width, height: height)
    }

    static func clampedFrameForDrawerToggle(
        currentFrame: NSRect,
        opening: Bool,
        drawerWidth: CGFloat,
        minCanvasWidth: CGFloat,
        visibleFrame: NSRect
    ) -> NSRect {
        let visible = sanitizedVisibleFrame(visibleFrame)
        let safeDrawerWidth = max(0, finite(drawerWidth, fallback: 0))
        let safeMinCanvas = max(0, finite(minCanvasWidth, fallback: 0))
        let curX = finite(currentFrame.origin.x, fallback: visible.minX)
        let curY = finite(currentFrame.origin.y, fallback: visible.minY)
        let curW = max(0, finite(currentFrame.size.width, fallback: visible.width))
        let curH = max(0, finite(currentFrame.size.height, fallback: visible.height))

        let topY = finite(curY + curH, fallback: visible.maxY)
        let newHeight = min(max(curH, 0), visible.height)

        let delta = opening ? safeDrawerWidth : -safeDrawerWidth
        let rawWidth = curW + delta
        let minAllowedWidth = opening
            ? min(visible.width, safeMinCanvas + safeDrawerWidth)
            : min(visible.width, safeMinCanvas)
        let newWidth = min(max(rawWidth, minAllowedWidth), visible.width)

        var newX = curX
        if !newX.isFinite || newX + newWidth > visible.maxX {
            newX = visible.maxX - newWidth
        }
        newX = max(visible.minX, min(newX, visible.maxX - newWidth))

        var newY = topY - newHeight
        newY = max(visible.minY, min(newY, visible.maxY - newHeight))

        return NSRect(x: newX, y: newY, width: newWidth, height: newHeight)
    }

    static func clampedDrawerWidth(
        proposed: CGFloat,
        windowWidth: CGFloat,
        minCanvasWidth: CGFloat,
        minDrawerWidth: CGFloat,
        maxDrawerWidth: CGFloat
    ) -> CGFloat {
        let safeMinDrawer = max(0, finite(minDrawerWidth, fallback: 0))
        let safeMaxDrawer = max(safeMinDrawer, finite(maxDrawerWidth, fallback: safeMinDrawer))
        let safeProposed = finite(proposed, fallback: safeMinDrawer)
        let safeWindowWidth = max(0, finite(windowWidth, fallback: 0))
        let safeMinCanvas = max(0, finite(minCanvasWidth, fallback: 0))
        let available = max(safeMinDrawer, safeWindowWidth - safeMinCanvas)
        let upperBound = min(safeMaxDrawer, available)
        return min(max(safeProposed, safeMinDrawer), upperBound)
    }

    static func clampedFrameForSideToggle(
        currentFrame: NSRect,
        opening: Bool,
        paneWidth: CGFloat,
        otherOpenPaneWidth: CGFloat,
        minCanvasWidth: CGFloat,
        visibleFrame: NSRect,
        anchorRightEdge: Bool = false
    ) -> NSRect {
        let visible = sanitizedVisibleFrame(visibleFrame)
        let safePaneWidth = max(0, finite(paneWidth, fallback: 0))
        let safeOtherWidth = max(0, finite(otherOpenPaneWidth, fallback: 0))
        let safeMinCanvas = max(0, finite(minCanvasWidth, fallback: 0))
        let curX = finite(currentFrame.origin.x, fallback: visible.minX)
        let curY = finite(currentFrame.origin.y, fallback: visible.minY)
        let curW = max(0, finite(currentFrame.size.width, fallback: visible.width))
        let curH = max(0, finite(currentFrame.size.height, fallback: visible.height))

        let topY = finite(curY + curH, fallback: visible.maxY)
        let curMaxX = finite(curX + curW, fallback: visible.maxX)
        let newHeight = min(max(curH, 0), visible.height)

        let delta = opening ? safePaneWidth : -safePaneWidth
        let rawWidth = curW + delta
        let minAllowedWidth = min(
            visible.width,
            safeMinCanvas + safeOtherWidth + (opening ? safePaneWidth : 0)
        )
        let newWidth = min(max(rawWidth, minAllowedWidth), visible.width)

        var newX = anchorRightEdge ? (curMaxX - newWidth) : curX
        newX = max(visible.minX, min(newX, visible.maxX - newWidth))

        var newY = topY - newHeight
        newY = max(visible.minY, min(newY, visible.maxY - newHeight))

        return NSRect(x: newX, y: newY, width: newWidth, height: newHeight)
    }

    static func clampedPaneWidth(
        proposed: CGFloat,
        windowWidth: CGFloat,
        otherOpenPaneWidth: CGFloat,
        minCanvasWidth: CGFloat,
        minPaneWidth: CGFloat,
        maxPaneWidth: CGFloat
    ) -> CGFloat {
        let safeMinPane = max(0, finite(minPaneWidth, fallback: 0))
        let safeMaxPane = max(safeMinPane, finite(maxPaneWidth, fallback: safeMinPane))
        let safeProposed = finite(proposed, fallback: safeMinPane)
        let safeWindowWidth = max(0, finite(windowWidth, fallback: 0))
        let safeOtherWidth = max(0, finite(otherOpenPaneWidth, fallback: 0))
        let safeMinCanvas = max(0, finite(minCanvasWidth, fallback: 0))
        let available = max(safeMinPane, safeWindowWidth - safeMinCanvas - safeOtherWidth)
        let upperBound = min(safeMaxPane, available)
        return min(max(safeProposed, safeMinPane), upperBound)
    }
}

// MARK: - Live Waveform View

final class LiveWaveformView: NSView {
    enum Mode {
        case active
        case paused
    }

    static let barCount = 13
    private static let barWidth: CGFloat = 3
    private static let barGap: CGFloat = 2.5
    private static let minBarHeight: CGFloat = 4
    private static let maxBarHeight: CGFloat = 20

    private var barLayers: [CALayer] = []
    private var phase: Double = 0
    private var lastLevel: CGFloat = 0

    var mode: Mode = .active {
        didSet {
            guard oldValue != mode else { return }
            updateBarColors()
            if mode == .paused {
                setFlatBars()
            } else {
                updateLevel(lastLevel)
            }
        }
    }

    private(set) var currentBarHeights: [CGFloat] = Array(repeating: minBarHeight, count: barCount)

    override var intrinsicContentSize: NSSize {
        let width = CGFloat(Self.barCount) * Self.barWidth + CGFloat(Self.barCount - 1) * Self.barGap
        return NSSize(width: width, height: Self.maxBarHeight)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayers()
    }

    private func setupLayers() {
        wantsLayer = true
        guard let rootLayer = layer else { return }
        rootLayer.masksToBounds = false

        barLayers = (0..<Self.barCount).map { _ in
            let bar = CALayer()
            bar.cornerRadius = Self.barWidth / 2
            rootLayer.addSublayer(bar)
            return bar
        }
        updateBarColors()
        layoutBars()
    }

    func updateLevel(_ normalized: CGFloat) {
        guard normalized.isFinite else {
            setFlatBars()
            return
        }
        let clamped = min(max(normalized, 0), 1)
        lastLevel = clamped

        guard mode == .active, clamped > 0.001 else {
            setFlatBars()
            return
        }

        phase += 0.42
        if phase > .pi * 200 {
            phase.formRemainder(dividingBy: .pi * 2)
        }
        let center = Double(Self.barCount - 1) / 2.0
        var heights: [CGFloat] = []
        heights.reserveCapacity(Self.barCount)

        for i in 0..<Self.barCount {
            let distance = abs(Double(i) - center) / center
            // Bell-curve weighting keeps the center tallest and edges tapered.
            let bell = max(0.28, 1.0 - (distance * distance) * 0.72)
            let wave = 0.62 + 0.38 * sin(phase + Double(i) * 0.72)
            let harmonic = 0.85 + 0.15 * cos(phase * 1.37 - Double(i) * 1.15)
            let factor = CGFloat(bell * wave * harmonic)
            let h = Self.minBarHeight + (Self.maxBarHeight - Self.minBarHeight) * clamped * factor
            heights.append(min(max(h, Self.minBarHeight), Self.maxBarHeight))
        }

        currentBarHeights = heights
        layoutBars()
    }

    private func setFlatBars() {
        currentBarHeights = Array(repeating: Self.minBarHeight, count: Self.barCount)
        layoutBars()
    }

    private func layoutBars() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let totalWidth = CGFloat(Self.barCount) * Self.barWidth + CGFloat(Self.barCount - 1) * Self.barGap
        let startX = (bounds.width > 0 ? (bounds.width - totalWidth) / 2.0 : 0)
        let midY = (bounds.height > 0 ? bounds.height / 2.0 : Self.maxBarHeight / 2.0)

        for (index, bar) in barLayers.enumerated() {
            let height = currentBarHeights[index]
            let x = startX + CGFloat(index) * (Self.barWidth + Self.barGap)
            let y = midY - height / 2.0
            bar.frame = CGRect(x: x, y: y, width: Self.barWidth, height: height)
        }

        CATransaction.commit()
    }

    private func updateBarColors() {
        let color: NSColor = (mode == .active) ? MainWindowTheme.stateRecording : .tertiaryLabelColor
        let cg = MainWindowTheme.resolvedCGColor(color, for: self)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in barLayers {
            bar.backgroundColor = cg
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        layoutBars()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBarColors()
    }
}

// MARK: - Pill Button & Helpers

private final class PillActionButton: HoverAwareButton {
    var backgroundColorToken: NSColor? {
        didSet { updateAppearance() }
    }
    var foregroundColorToken: NSColor = .labelColor {
        didSet { updateAppearance() }
    }
    var borderColorToken: NSColor? {
        didSet { updateAppearance() }
    }
    var dotColorToken: NSColor? {
        didSet { updateAppearance() }
    }
    var horizontalPadding: CGFloat = 12 {
        didSet { invalidateIntrinsicContentSize() }
    }
    var verticalPadding: CGFloat = 6 {
        didSet { invalidateIntrinsicContentSize() }
    }
    var fixedHeight: CGFloat = 30 {
        didSet {
            layer?.cornerRadius = fixedHeight / 2
            heightConstraint?.constant = fixedHeight
            invalidateIntrinsicContentSize()
        }
    }
    private var heightConstraint: NSLayoutConstraint?
    var buttonFont: NSFont = .systemFont(ofSize: 12.5, weight: .medium) {
        didSet { updateAppearance() }
    }
    var sfSymbolName: String? {
        didSet { updateAppearance() }
    }
    var textTitle: String = "" {
        didSet { updateAppearance() }
    }

    override var isEnabled: Bool {
        didSet { updateAppearance() }
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        let width: CGFloat
        if textTitle.isEmpty {
            width = fixedHeight
        } else {
            let dotWidth: CGFloat = (dotColorToken != nil) ? 13 : 0
            width = max(fixedHeight, ceil(base.width) + horizontalPadding * 2 + dotWidth)
        }
        return NSSize(width: width, height: fixedHeight)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        appliesDefaultHoverFill = false
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        imagePosition = .imageLeading
        imageHugsTitle = true
        wantsLayer = true
        layer?.cornerRadius = fixedHeight / 2
        layer?.masksToBounds = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        let constraint = heightAnchor.constraint(equalToConstant: fixedHeight)
        constraint.isActive = true
        heightConstraint = constraint
    }

    override func pointerHoverDidChange() {
        updateAppearance()
    }

    override func highlight(_ flag: Bool) {
        super.highlight(flag)
        alphaValue = !isEnabled ? 0.45 : (flag ? 0.78 : 1.0)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .arrow)
    }

    override func cursorUpdate(with event: NSEvent) {
        super.cursorUpdate(with: event)
        NSCursor.arrow.set()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    private func updateAppearance() {
        alphaValue = isEnabled ? (isHighlighted ? 0.78 : 1.0) : 0.45

        if let bg = backgroundColorToken {
            let shown = (isPointerHovered && isEnabled)
                ? MainWindowTheme.hoveredFill(from: bg, appearance: effectiveAppearance)
                : bg
            layer?.backgroundColor = MainWindowTheme.resolvedCGColor(shown, for: self)
        } else if isPointerHovered && isEnabled {
            layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.bgChipActive, for: self)
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }

        if let border = borderColorToken {
            layer?.borderWidth = 0.75
            layer?.borderColor = MainWindowTheme.resolvedCGColor(border, for: self)
        } else {
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }

        var fgColor = foregroundColorToken
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fgColor = foregroundColorToken.usingColorSpace(.sRGB) ?? foregroundColorToken
        }

        if let dot = dotColorToken {
            let img = makeDotImage(color: dot, diameter: 7)
            image = img
            imagePosition = textTitle.isEmpty ? .imageOnly : .imageLeading
        } else if let symbol = sfSymbolName {
            let config = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
            let img = NSImage(systemSymbolName: symbol, accessibilityDescription: textTitle)?
                .withSymbolConfiguration(config)
            img?.isTemplate = true
            image = img
            contentTintColor = fgColor
            imagePosition = textTitle.isEmpty ? .imageOnly : .imageLeading
        } else {
            image = nil
            imagePosition = .noImage
        }

        if textTitle.isEmpty {
            title = ""
            attributedTitle = NSAttributedString(string: "")
        } else {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: buttonFont,
                .foregroundColor: fgColor,
            ]
            attributedTitle = NSAttributedString(string: textTitle, attributes: attrs)
        }

        invalidateIntrinsicContentSize()
    }

    private func makeDotImage(color: NSColor, diameter: CGFloat) -> NSImage {
        let size = NSSize(width: diameter, height: diameter)
        let appearance = effectiveAppearance
        let image = NSImage(size: size, flipped: false) { rect in
            appearance.performAsCurrentDrawingAppearance {
                color.setFill()
                NSBezierPath(ovalIn: rect).fill()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}

private final class DynamicCircleDotView: NSView {
    var dotColor: NSColor = .tertiaryLabelColor {
        didSet { updateColor() }
    }

    private let diameter: CGFloat

    init(diameter: CGFloat = 7, color: NSColor = .tertiaryLabelColor) {
        self.diameter = diameter
        self.dotColor = color
        super.init(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        wantsLayer = true
        layer?.cornerRadius = diameter / 2
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter),
        ])
        updateColor()
    }

    required init?(coder: NSCoder) {
        self.diameter = 7
        super.init(coder: coder)
    }

    private func updateColor() {
        layer?.backgroundColor = MainWindowTheme.resolvedCGColor(dotColor, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }
}

private final class ThemedDividerView: NSView {
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func layout() {
        super.layout()
        layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }
}

// MARK: - Adaptive Bottom Pill

enum MainWindowPillPhase: Equatable {
    case idle
    case recording
    case paused
    case silenceWarning
    case readyToEnhance
    case makingNote(String)
    case saved
}

struct MainWindowPillState: Equatable {
    var phase: MainWindowPillPhase
    var elapsedText: String
    var canStart: Bool
    var canPause: Bool
    var canStop: Bool
    var canMakeNote: Bool
}

struct MainWindowPillActions {
    var onStartRecording: () -> Void
    var onTogglePause: () -> Void
    var onStopRecording: () -> Void
    var onMakeNote: () -> Void
    var onSelectTemplate: (String) -> Void
    var onSelectTemplateAndRegenerate: (String) -> Void
    var onOpenTemplatesFolder: () -> Void
    var onOpenNote: () -> Void
    var onExportPDF: () -> Void
    var onExportWord: () -> Void
    var onOpenInObsidian: () -> Void
    var onRevealInFinder: () -> Void
}

final class AdaptiveBottomPillView: NSView {
    private static let openTemplatesFolderMarker = "__OPEN_TEMPLATES_FOLDER__"
    private static let pillHeight: CGFloat = 44
    private static let cornerRadius: CGFloat = 22

    private let actions: MainWindowPillActions
    var onWillOpenTemplateMenu: (() -> Void)?
    private let glassView = NSGlassEffectView(frame: .zero)
    private let contentContainer = NSView(frame: .zero)
    private let stackView = NSStackView()

    private var cachedTemplates: [NoteTemplate] = []
    private var selectedTemplateID: String = TemplateStore.defaultTemplateID
    private var lastState: MainWindowPillState?

    // Phase-scoped reusable controls for smooth in-place updates.
    private var startButton: PillActionButton?
    private var pauseButton: PillActionButton?
    private var stopButton: PillActionButton?
    private var makeNoteButton: PillActionButton?
    private var newRecordingButton: PillActionButton?
    private var timerLabel: NSTextField?
    private var makingNoteLabel: NSTextField?
    private var waveformView: LiveWaveformView?
    private var templatePopUp: NSPopUpButton?
    private var regeneratePopUp: NSPopUpButton?
    private var dividers: [NSView] = []
    private var cursorTrackingArea: NSTrackingArea?

    private(set) var currentPhase: MainWindowPillPhase = .idle
    var regeneratePopUpIsEnabledForTesting: Bool? { regeneratePopUp?.isEnabled }
    var lastStateForTesting: MainWindowPillState? { lastState }

    static func resolvedPhase(
        isRecording: Bool,
        isViewingActiveRecording: Bool,
        isPaused: Bool,
        silenceWarningActive: Bool,
        isBusy: Bool,
        isViewingActivePipeline: Bool,
        busyStatusText: String,
        displayedHasAudio: Bool,
        displayedHasSummary: Bool
    ) -> MainWindowPillPhase {
        if isRecording && isViewingActiveRecording {
            if isPaused {
                return .paused
            }
            if silenceWarningActive {
                return .silenceWarning
            }
            return .recording
        }
        if isBusy && isViewingActivePipeline {
            return .makingNote(busyStatusText)
        }
        if displayedHasSummary && displayedHasAudio {
            return .saved
        }
        return displayedHasAudio ? .readyToEnhance : .idle
    }

    init(actions: MainWindowPillActions) {
        self.actions = actions
        super.init(frame: .zero)
        setup()
        renderPhase(.idle, state: MainWindowPillState(
            phase: .idle,
            elapsedText: "00:00",
            canStart: true,
            canPause: false,
            canStop: false,
            canMakeNote: false
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.14)
        shadow.shadowBlurRadius = 14
        shadow.shadowOffset = NSSize(width: 0, height: -4)
        self.shadow = shadow

        glassView.translatesAutoresizingMaskIntoConstraints = false
        glassView.style = .regular
        glassView.cornerRadius = Self.cornerRadius
        glassView.wantsLayer = true
        glassView.layer?.cornerRadius = Self.cornerRadius
        glassView.layer?.borderWidth = 0.75
        addSubview(glassView)

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        glassView.contentView = contentContainer

        stackView.orientation = .horizontal
        stackView.alignment = .centerY
        stackView.spacing = 8
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.setContentHuggingPriority(.required, for: .horizontal)
        contentContainer.addSubview(stackView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.pillHeight),

            glassView.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassView.topAnchor.constraint(equalTo: topAnchor),
            glassView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stackView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 10),
            stackView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -10),
            stackView.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
        ])

        updateGlassAppearance()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePopUpWillPopUp(_:)),
            name: NSPopUpButton.willPopUpNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppLanguageDidChange),
            name: .appLanguageDidChange,
            object: nil
        )
    }

    @objc private func handleAppLanguageDidChange() {
        refreshLocalization()
    }

    func refreshLocalization() {
        guard let state = lastState else { return }
        renderPhase(state.phase, state: state)
        updateGlassAppearance()
    }

    @objc private func handlePopUpWillPopUp(_ notification: Notification) {
        guard let popup = notification.object as? NSPopUpButton,
              popup === templatePopUp || popup === regeneratePopUp else {
            return
        }
        onWillOpenTemplateMenu?()
    }

    func update(state: MainWindowPillState) {
        let sameKind = isSamePhaseKind(currentPhase, state.phase)
        lastState = state
        currentPhase = state.phase

        if !sameKind {
            renderPhase(state.phase, state: state)
            window?.invalidateCursorRects(for: self)
        } else {
            applyInPlaceUpdates(state: state)
        }
        updateGlassAppearance()
    }

    func updateAudioLevel(_ normalized: CGFloat) {
        waveformView?.updateLevel(normalized)
    }

    func updateTemplates(_ templates: [NoteTemplate], selectedID: String) {
        cachedTemplates = templates
        selectedTemplateID = selectedID
        if let popup = templatePopUp {
            populateTemplatePopUp(popup)
        }
        if let popup = regeneratePopUp {
            populateRegeneratePopUp(popup)
        }
    }

    private func isSamePhaseKind(_ lhs: MainWindowPillPhase, _ rhs: MainWindowPillPhase) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle),
             (.recording, .recording),
             (.paused, .paused),
             (.silenceWarning, .silenceWarning),
             (.readyToEnhance, .readyToEnhance),
             (.makingNote, .makingNote),
             (.saved, .saved):
            return true
        default:
            return false
        }
    }

    private func clearStack() {
        for view in stackView.arrangedSubviews {
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        startButton = nil
        pauseButton = nil
        stopButton = nil
        makeNoteButton = nil
        newRecordingButton = nil
        timerLabel = nil
        makingNoteLabel = nil
        waveformView = nil
        templatePopUp = nil
        regeneratePopUp = nil
        dividers.removeAll()
    }

    private func addDivider() {
        let div = ThemedDividerView()
        div.wantsLayer = true
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 18),
        ])
        div.layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
        dividers.append(div)
        stackView.addArrangedSubview(div)
    }

    private func renderPhase(_ phase: MainWindowPillPhase, state: MainWindowPillState) {
        clearStack()

        switch phase {
        case .idle:
            let start = PillActionButton()
            start.textTitle = L10n.tr("pill.start_recording")
            start.dotColorToken = MainWindowTheme.stateRecording
            start.backgroundColorToken = .labelColor
            start.foregroundColorToken = .windowBackgroundColor
            start.horizontalPadding = 13
            start.target = self
            start.action = #selector(handleStartRecording)
            start.isEnabled = state.canStart
            start.toolTip = L10n.tr("pill.record")
            startButton = start
            stackView.addArrangedSubview(start)

            addDivider()

            let label = NSTextField(labelWithString: L10n.tr("pill.system_audio"))
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.textColor = .secondaryLabelColor
            stackView.addArrangedSubview(label)

        case .recording:
            let waveform = LiveWaveformView()
            waveform.mode = .active
            waveformView = waveform
            stackView.addArrangedSubview(waveform)

            let timer = makeTimerLabel(text: state.elapsedText, color: MainWindowTheme.stateRecording)
            timerLabel = timer
            stackView.addArrangedSubview(timer)

            addDivider()

            let pause = makePauseResumeButton(title: L10n.tr("common.pause"), symbol: "pause.fill", enabled: state.canPause)
            pauseButton = pause
            stackView.addArrangedSubview(pause)

            let stop = makeStopButton(enabled: state.canStop)
            stopButton = stop
            stackView.addArrangedSubview(stop)

        case .paused:
            let dot = DynamicCircleDotView(diameter: 7, color: MainWindowTheme.stateWarning)
            stackView.addArrangedSubview(dot)

            let waveform = LiveWaveformView()
            waveform.mode = .paused
            waveformView = waveform
            stackView.addArrangedSubview(waveform)

            let timer = makeTimerLabel(text: L10n.tr("pill.elapsed_paused", state.elapsedText), color: MainWindowTheme.stateWarning)
            timerLabel = timer
            stackView.addArrangedSubview(timer)

            addDivider()

            let resume = makePauseResumeButton(title: L10n.tr("common.resume"), symbol: "play.fill", enabled: state.canPause)
            pauseButton = resume
            stackView.addArrangedSubview(resume)

            let stop = makeStopButton(enabled: state.canStop)
            stopButton = stop
            stackView.addArrangedSubview(stop)

        case .silenceWarning:
            let icon = NSImageView()
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            icon.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: L10n.tr("common.warning"))?
                .withSymbolConfiguration(config)
            icon.contentTintColor = MainWindowTheme.stateWarning
            stackView.addArrangedSubview(icon)

            let warn = NSTextField(labelWithString: L10n.tr("pill.silence_warning"))
            warn.font = .systemFont(ofSize: 12, weight: .medium)
            warn.textColor = .labelColor
            stackView.addArrangedSubview(warn)

            let timer = makeTimerLabel(text: state.elapsedText, color: MainWindowTheme.stateWarning)
            timerLabel = timer
            stackView.addArrangedSubview(timer)

            addDivider()

            let pause = makePauseResumeButton(title: L10n.tr("common.pause"), symbol: "pause.fill", enabled: state.canPause)
            pauseButton = pause
            stackView.addArrangedSubview(pause)

            let stop = makeStopButton(enabled: state.canStop)
            stopButton = stop
            stackView.addArrangedSubview(stop)

        case .readyToEnhance:
            let popup = HoverAwarePopUpButton(frame: .zero, pullsDown: false)
            popup.controlSize = .small
            popup.font = .systemFont(ofSize: 12, weight: .medium)
            popup.target = self
            popup.action = #selector(handleTemplatePopupChanged(_:))
            popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            popup.toolTip = L10n.tr("pill.template")
            templatePopUp = popup
            populateTemplatePopUp(popup)
            stackView.addArrangedSubview(popup)

            let makeNote = PillActionButton()
            makeNote.textTitle = L10n.tr("pill.make_note")
            makeNote.sfSymbolName = "sparkles"
            makeNote.backgroundColorToken = .controlAccentColor
            makeNote.foregroundColorToken = .white
            makeNote.horizontalPadding = 13
            makeNote.target = self
            makeNote.action = #selector(handleMakeNote)
            makeNote.isEnabled = state.canMakeNote
            makeNote.toolTip = L10n.tr("pill.make_note")
            makeNoteButton = makeNote
            stackView.addArrangedSubview(makeNote)

            addDivider()

            let newRec = makeIconButton(symbol: "record.circle", tooltip: L10n.tr("pill.record"), action: #selector(handleStartRecording))
            newRec.isEnabled = state.canStart
            newRecordingButton = newRec
            stackView.addArrangedSubview(newRec)

        case .makingNote(let msg):
            let spinner = NSProgressIndicator()
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.isDisplayedWhenStopped = true
            spinner.startAnimation(nil)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                spinner.widthAnchor.constraint(equalToConstant: 16),
                spinner.heightAnchor.constraint(equalToConstant: 16),
            ])
            stackView.addArrangedSubview(spinner)

            let label = NSTextField(labelWithString: msg)
            label.font = .systemFont(ofSize: 12.5, weight: .medium)
            label.textColor = .labelColor
            label.lineBreakMode = .byTruncatingTail
            makingNoteLabel = label
            stackView.addArrangedSubview(label)

        case .saved:
            let regenPopup = HoverAwarePopUpButton(frame: .zero, pullsDown: true)
            regenPopup.controlSize = .small
            regenPopup.font = .systemFont(ofSize: 12, weight: .medium)
            regenPopup.target = self
            regenPopup.action = #selector(handleRegeneratePopupChanged(_:))
            regenPopup.isEnabled = state.canMakeNote
            regeneratePopUp = regenPopup
            populateRegeneratePopUp(regenPopup)
            regenPopup.toolTip = L10n.tr("pill.regenerate")
            stackView.addArrangedSubview(regenPopup)

            let openNote = PillActionButton()
            openNote.textTitle = L10n.tr("summary.open_note")
            openNote.sfSymbolName = "doc.text"
            openNote.backgroundColorToken = .controlAccentColor
            openNote.foregroundColorToken = .white
            openNote.horizontalPadding = 13
            openNote.target = self
            openNote.action = #selector(handleOpenNote)
            openNote.toolTip = L10n.tr("summary.open_note")
            stackView.addArrangedSubview(openNote)

            let exportPDF = makeIconButton(symbol: "doc.richtext", tooltip: L10n.tr("export.format.pdf"), action: #selector(handleExportPDF))
            stackView.addArrangedSubview(exportPDF)

            let exportWord = makeIconButton(symbol: "doc", tooltip: L10n.tr("export.format.word"), action: #selector(handleExportWord))
            stackView.addArrangedSubview(exportWord)

            if NoteQuickOpen.isObsidianInstalled {
                let openObsidian = makeIconButton(symbol: "arrow.up.right.square", tooltip: "Obsidian", action: #selector(handleOpenInObsidian))
                stackView.addArrangedSubview(openObsidian)
            }

            let reveal = makeIconButton(symbol: "folder", tooltip: L10n.tr("common.finder"), action: #selector(handleRevealInFinder))
            stackView.addArrangedSubview(reveal)

            addDivider()

            let newRec = makeIconButton(symbol: "record.circle", tooltip: L10n.tr("pill.record"), action: #selector(handleStartRecording))
            newRec.isEnabled = state.canStart
            newRecordingButton = newRec
            stackView.addArrangedSubview(newRec)
        }
    }

    private func applyInPlaceUpdates(state: MainWindowPillState) {
        switch state.phase {
        case .idle:
            startButton?.isEnabled = state.canStart
        case .recording:
            timerLabel?.stringValue = state.elapsedText
            pauseButton?.isEnabled = state.canPause
            stopButton?.isEnabled = state.canStop
        case .paused:
            timerLabel?.stringValue = L10n.tr("pill.elapsed_paused", state.elapsedText)
            pauseButton?.isEnabled = state.canPause
            stopButton?.isEnabled = state.canStop
        case .silenceWarning:
            timerLabel?.stringValue = state.elapsedText
            pauseButton?.isEnabled = state.canPause
            stopButton?.isEnabled = state.canStop
        case .readyToEnhance:
            makeNoteButton?.isEnabled = state.canMakeNote
            newRecordingButton?.isEnabled = state.canStart
        case .makingNote(let msg):
            makingNoteLabel?.stringValue = msg
        case .saved:
            regeneratePopUp?.isEnabled = state.canMakeNote
            newRecordingButton?.isEnabled = state.canStart
        }
    }

    private func makeTimerLabel(text: String, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        label.textColor = color
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    private func makePauseResumeButton(title: String, symbol: String, enabled: Bool) -> PillActionButton {
        let button = PillActionButton()
        button.textTitle = title
        button.sfSymbolName = symbol
        button.backgroundColorToken = MainWindowTheme.bgChip
        button.foregroundColorToken = .labelColor
        button.horizontalPadding = 11
        button.target = self
        button.action = #selector(handleTogglePause)
        button.isEnabled = enabled
        button.toolTip = title
        return button
    }

    private func makeStopButton(enabled: Bool) -> PillActionButton {
        let button = PillActionButton()
        button.textTitle = L10n.tr("common.stop")
        button.sfSymbolName = "stop.fill"
        button.backgroundColorToken = MainWindowTheme.dangerTint
        button.foregroundColorToken = MainWindowTheme.stateRecording
        button.horizontalPadding = 11
        button.target = self
        button.action = #selector(handleStopRecording)
        button.isEnabled = enabled
        button.toolTip = L10n.tr("common.stop")
        return button
    }

    private func makeIconButton(symbol: String, tooltip: String, action: Selector) -> PillActionButton {
        let button = PillActionButton()
        button.textTitle = ""
        button.sfSymbolName = symbol
        button.backgroundColorToken = nil
        button.foregroundColorToken = .secondaryLabelColor
        button.fixedHeight = 28
        button.toolTip = tooltip
        button.setAccessibilityLabel(tooltip)
        button.target = self
        button.action = action
        return button
    }

    private func populateTemplatePopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        guard let menu = popup.menu else { return }

        var indexToSelect: Int = 0
        for (idx, template) in cachedTemplates.enumerated() {
            let item = NSMenuItem(title: template.name, action: nil, keyEquivalent: "")
            item.representedObject = template.id
            menu.addItem(item)
            if template.id == selectedTemplateID {
                indexToSelect = idx
            }
        }

        if !cachedTemplates.isEmpty {
            menu.addItem(.separator())
        }

        let openItem = NSMenuItem(title: L10n.tr("common.open_templates_folder"), action: nil, keyEquivalent: "")
        openItem.representedObject = Self.openTemplatesFolderMarker
        menu.addItem(openItem)

        if !cachedTemplates.isEmpty {
            popup.selectItem(at: indexToSelect)
        }
    }

    private func populateRegeneratePopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        guard let menu = popup.menu else { return }

        // First item is the pullsDown button title.
        let titleItem = NSMenuItem(title: L10n.tr("pill.regenerate"), action: nil, keyEquivalent: "")
        menu.addItem(titleItem)

        for template in cachedTemplates {
            let item = NSMenuItem(title: template.name, action: nil, keyEquivalent: "")
            item.representedObject = template.id
            menu.addItem(item)
        }

        if !cachedTemplates.isEmpty {
            menu.addItem(.separator())
        }

        let openItem = NSMenuItem(title: L10n.tr("common.open_templates_folder"), action: nil, keyEquivalent: "")
        openItem.representedObject = Self.openTemplatesFolderMarker
        menu.addItem(openItem)
    }

    private func updateGlassAppearance() {
        let isWarning = (currentPhase == .silenceWarning)
        if isWarning {
            glassView.tintColor = MainWindowTheme.bgGlassWarnTint
            glassView.layer?.borderWidth = 1.0
            let warnBorder = MainWindowTheme.stateWarning.withAlphaComponent(0.55)
            glassView.layer?.borderColor = MainWindowTheme.resolvedCGColor(warnBorder, for: self)
        } else {
            glassView.tintColor = nil
            glassView.layer?.borderWidth = 0.75
            glassView.layer?.borderColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderGlass, for: self)
        }

        let divColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
        for div in dividers {
            div.layer?.backgroundColor = divColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateGlassAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = cursorTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.cursorUpdate, .mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        cursorTrackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .arrow)
    }

    override func cursorUpdate(with event: NSEvent) {
        super.cursorUpdate(with: event)
        NSCursor.arrow.set()
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    // MARK: Actions

    @objc private func handleStartRecording() { actions.onStartRecording() }
    @objc private func handleTogglePause() { actions.onTogglePause() }
    @objc private func handleStopRecording() { actions.onStopRecording() }
    @objc private func handleMakeNote() { actions.onMakeNote() }
    @objc private func handleOpenNote() { actions.onOpenNote() }
    @objc private func handleExportPDF() { actions.onExportPDF() }
    @objc private func handleExportWord() { actions.onExportWord() }
    @objc private func handleOpenInObsidian() { actions.onOpenInObsidian() }
    @objc private func handleRevealInFinder() { actions.onRevealInFinder() }

    @objc private func handleTemplatePopupChanged(_ sender: NSPopUpButton) {
        guard let id = sender.selectedItem?.representedObject as? String else { return }
        if id == Self.openTemplatesFolderMarker {
            if let restoreIdx = cachedTemplates.firstIndex(where: { $0.id == selectedTemplateID }) {
                sender.selectItem(at: restoreIdx)
            }
            actions.onOpenTemplatesFolder()
            return
        }
        selectedTemplateID = id
        actions.onSelectTemplate(id)
    }

    @objc private func handleRegeneratePopupChanged(_ sender: NSPopUpButton) {
        guard let id = sender.selectedItem?.representedObject as? String else { return }
        if id == Self.openTemplatesFolderMarker {
            actions.onOpenTemplatesFolder()
            return
        }
        selectedTemplateID = id
        actions.onSelectTemplateAndRegenerate(id)
    }
}

// MARK: - Engine / Settings Popover

struct EngineServerRowState: Equatable {
    var key: String
    var name: String
    var port: Int
    var running: Bool
    var rssMB: Double
}

struct EnginePopoverState: Equatable {
    var servers: [EngineServerRowState]
    var isStopping: Bool
    var canStopServers: Bool
    var stopOnQuit: Bool
    var statusMessage: String? = nil
}

struct EnginePopoverActions {
    var onStopServers: () -> Void
    var onStopOnQuitChanged: (Bool) -> Void
    var onOpenSettings: (() -> Void)? = nil
}

private final class KeycapBadgeView: NSView {
    private let label: NSTextField

    init(text: String) {
        self.label = NSTextField(labelWithString: text)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.borderWidth = 0.75
        translatesAutoresizingMaskIntoConstraints = false

        label.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        label.textColor = .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2.5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.5),
        ])
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColors() {
        layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.bgChip, for: self)
        layer?.borderColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

final class EngineSettingsPopoverController: NSViewController {
    private let actions: EnginePopoverActions
    private var pendingState: EnginePopoverState?
    private(set) var currentState: EnginePopoverState?

    private let rootStack = NSStackView()
    private let serversStack = NSStackView()
    private(set) var stopButton = NSButton(title: L10n.tr("common.stop"), target: nil, action: nil)
    private(set) var stopOnQuitSwitch = NSSwitch()
    private(set) var statusCaptionLabel = NSTextField(labelWithString: L10n.tr("engine.auto_stops_idle"))
    private var enginesHeaderLabel: NSTextField?
    private var quitLabel: NSTextField?
    private var shortcutsHeaderLabel: NSTextField?
    private var shortcutRowLabels: [NSTextField] = []
    private var settingsFooterButton: HoverAwareButton?
    private var languageChangeObserver: NSObjectProtocol?

    private static var shortcuts: [(label: String, keys: String)] {
        [
            (L10n.tr("settings.shortcuts.pause_resume.title"), "⌘⇧P"),
            (L10n.tr("settings.shortcuts.stop_recording.title"), "⌘⇧S"),
            (L10n.tr("engine.shortcut.floating_scratchpad"), "⌃⌥N"),
            (L10n.tr("settings.shortcuts.in_app.insert_timestamp"), "⌘T"),
        ]
    }

    init(actions: EnginePopoverActions) {
        self.actions = actions
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = NSSize(width: 300, height: 290)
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

    func refreshLocalization() {
        guard isViewLoaded else { return }
        if let enginesHeaderLabel {
            applySectionHeaderText(L10n.tr("engine.section.local_asr"), to: enginesHeaderLabel)
        }
        quitLabel?.stringValue = L10n.tr("settings.engines.stop_on_quit.title")
        if let shortcutsHeaderLabel {
            applySectionHeaderText(L10n.tr("engine.section.shortcuts"), to: shortcutsHeaderLabel)
        }
        let items = Self.shortcuts
        for (idx, label) in shortcutRowLabels.enumerated() where idx < items.count {
            label.stringValue = items[idx].label
        }
        settingsFooterButton?.title = L10n.tr("menu.settings")
        if let state = currentState {
            applyState(state)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 290))
        container.translatesAutoresizingMaskIntoConstraints = false

        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 12
        rootStack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(rootStack)

        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 300),
            rootStack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            rootStack.topAnchor.constraint(equalTo: container.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        // Section 1: Local ASR Engines
        let enginesHeader = makeSectionHeader(L10n.tr("engine.section.local_asr"))
        enginesHeaderLabel = enginesHeader
        rootStack.addArrangedSubview(enginesHeader)

        serversStack.orientation = .vertical
        serversStack.alignment = .leading
        serversStack.spacing = 8
        serversStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.addArrangedSubview(serversStack)
        serversStack.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

        // Stop row
        let stopRow = NSStackView()
        stopRow.orientation = .horizontal
        stopRow.alignment = .centerY
        stopRow.distribution = .fill
        stopRow.translatesAutoresizingMaskIntoConstraints = false

        statusCaptionLabel.font = .systemFont(ofSize: 11)
        statusCaptionLabel.textColor = .secondaryLabelColor
        statusCaptionLabel.lineBreakMode = .byTruncatingTail
        statusCaptionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        stopButton.bezelStyle = .push
        stopButton.controlSize = .small
        stopButton.font = .systemFont(ofSize: 11.5, weight: .medium)
        stopButton.target = self
        stopButton.action = #selector(handleStopServers)
        stopButton.setContentHuggingPriority(.required, for: .horizontal)

        stopRow.addArrangedSubview(statusCaptionLabel)
        stopRow.addArrangedSubview(NSView())
        stopRow.addArrangedSubview(stopButton)
        rootStack.addArrangedSubview(stopRow)
        stopRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

        // Stop servers on quit row
        let quitRow = NSStackView()
        quitRow.orientation = .horizontal
        quitRow.alignment = .centerY
        quitRow.translatesAutoresizingMaskIntoConstraints = false

        let quitLabel = NSTextField(labelWithString: L10n.tr("settings.engines.stop_on_quit.title"))
        quitLabel.font = .systemFont(ofSize: 12.5)
        quitLabel.textColor = .labelColor
        self.quitLabel = quitLabel

        stopOnQuitSwitch.controlSize = .small
        stopOnQuitSwitch.target = self
        stopOnQuitSwitch.action = #selector(handleStopOnQuitChanged)

        quitRow.addArrangedSubview(quitLabel)
        quitRow.addArrangedSubview(NSView())
        quitRow.addArrangedSubview(stopOnQuitSwitch)
        rootStack.addArrangedSubview(quitRow)
        quitRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

        // Divider
        let divider = ThemedDividerView()
        divider.wantsLayer = true
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
        rootStack.addArrangedSubview(divider)
        divider.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

        // Section 2: Shortcuts
        let shortcutsHeader = makeSectionHeader(L10n.tr("engine.section.shortcuts"))
        shortcutsHeaderLabel = shortcutsHeader
        rootStack.addArrangedSubview(shortcutsHeader)

        let shortcutsStack = NSStackView()
        shortcutsStack.orientation = .vertical
        shortcutsStack.alignment = .leading
        shortcutsStack.spacing = 7
        shortcutsStack.translatesAutoresizingMaskIntoConstraints = false
        shortcutRowLabels.removeAll()

        for shortcut in Self.shortcuts {
            let row = NSStackView()
            row.orientation = .horizontal
            row.alignment = .centerY
            row.translatesAutoresizingMaskIntoConstraints = false

            let titleLabel = NSTextField(labelWithString: shortcut.label)
            titleLabel.font = .systemFont(ofSize: 12.5)
            titleLabel.textColor = .labelColor
            shortcutRowLabels.append(titleLabel)

            let keycap = KeycapBadgeView(text: shortcut.keys)

            row.addArrangedSubview(titleLabel)
            row.addArrangedSubview(NSView())
            row.addArrangedSubview(keycap)

            shortcutsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: shortcutsStack.widthAnchor).isActive = true
        }

        rootStack.addArrangedSubview(shortcutsStack)
        shortcutsStack.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

        if actions.onOpenSettings != nil {
            let footerDivider = ThemedDividerView()
            footerDivider.wantsLayer = true
            footerDivider.translatesAutoresizingMaskIntoConstraints = false
            footerDivider.heightAnchor.constraint(equalToConstant: 1).isActive = true
            rootStack.addArrangedSubview(footerDivider)
            footerDivider.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true

            let settingsRow = NSStackView()
            settingsRow.orientation = .horizontal
            settingsRow.alignment = .centerY
            settingsRow.translatesAutoresizingMaskIntoConstraints = false

            let settingsButton = HoverAwareButton(title: L10n.tr("menu.settings"), target: self, action: #selector(handleOpenSettings))
            settingsFooterButton = settingsButton
            settingsButton.isBordered = false
            settingsButton.font = .systemFont(ofSize: 12.5, weight: .medium)
            settingsButton.contentTintColor = .labelColor
            settingsButton.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: L10n.tr("settings.window.title"))?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .medium))
            settingsButton.imagePosition = .imageLeading
            settingsButton.imageHugsTitle = true
            settingsButton.target = self
            settingsButton.action = #selector(handleOpenSettings)
            settingsButton.appliesDefaultHoverFill = true
            settingsButton.wantsLayer = true
            settingsButton.layer?.cornerRadius = 6

            let settingsKeycap = KeycapBadgeView(text: "⌘,")

            settingsRow.addArrangedSubview(settingsButton)
            settingsRow.addArrangedSubview(NSView())
            settingsRow.addArrangedSubview(settingsKeycap)
            rootStack.addArrangedSubview(settingsRow)
            settingsRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -32).isActive = true
        }

        self.view = container

        let initial = pendingState ?? EnginePopoverState(
            servers: [],
            isStopping: false,
            canStopServers: false,
            stopOnQuit: true,
            statusMessage: nil
        )
        applyState(initial)
    }

    func update(state: EnginePopoverState) {
        currentState = state
        pendingState = state
        guard isViewLoaded else { return }
        applyState(state)
    }

    private func applyState(_ state: EnginePopoverState) {
        currentState = state

        for view in serversStack.arrangedSubviews {
            serversStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let runningServers = state.servers.filter(\.running)
        if runningServers.isEmpty {
            let row = makeServerRow(
                dotColor: .tertiaryLabelColor,
                title: L10n.tr("engine.all_idle_title"),
                subtitle: L10n.tr("engine.all_idle_subtitle")
            )
            serversStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: serversStack.widthAnchor).isActive = true
        } else {
            for server in runningServers {
                let ram = Self.formatRAM(rssMB: server.rssMB)
                let subtitle = L10n.tr("settings.engines.running_subtitle", server.port, ram)
                let row = makeServerRow(
                    dotColor: MainWindowTheme.stateSaved,
                    title: server.name,
                    subtitle: subtitle
                )
                serversStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: serversStack.widthAnchor).isActive = true
            }
        }

        if let msg = state.statusMessage, !msg.isEmpty {
            statusCaptionLabel.stringValue = msg
        } else if state.isStopping {
            statusCaptionLabel.stringValue = L10n.tr("engine.stopping_servers")
        } else {
            statusCaptionLabel.stringValue = L10n.tr("engine.auto_stops_idle")
        }

        stopButton.title = state.isStopping ? L10n.tr("common.stopping") : L10n.tr("common.stop")
        stopButton.isEnabled = state.canStopServers && !state.isStopping
        stopOnQuitSwitch.state = state.stopOnQuit ? .on : .off

        view.layoutSubtreeIfNeeded()
        let fitted = rootStack.fittingSize
        preferredContentSize = NSSize(width: 300, height: max(220, ceil(fitted.height)))
    }

    private func makeSectionHeader(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        applySectionHeaderText(text, to: label)
        return label
    }

    private func applySectionHeaderText(_ text: String, to label: NSTextField) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor,
            .kern: 0.6,
        ]
        label.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
    }

    private func makeServerRow(dotColor: NSColor, title: String, subtitle: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .firstBaseline
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false

        let dotWrapper = NSView()
        dotWrapper.translatesAutoresizingMaskIntoConstraints = false
        let dot = DynamicCircleDotView(diameter: 7, color: dotColor)
        dotWrapper.addSubview(dot)
        NSLayoutConstraint.activate([
            dotWrapper.widthAnchor.constraint(equalToConstant: 7),
            dotWrapper.heightAnchor.constraint(equalToConstant: 12),
            dot.centerXAnchor.constraint(equalTo: dotWrapper.centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: dotWrapper.centerYAnchor),
        ])

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let nameLabel = NSTextField(labelWithString: title)
        nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLabel.textColor = .labelColor

        let subtitleLabel = NSTextField(labelWithString: subtitle)
        subtitleLabel.font = .systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor

        textStack.addArrangedSubview(nameLabel)
        textStack.addArrangedSubview(subtitleLabel)

        row.addArrangedSubview(dotWrapper)
        row.addArrangedSubview(textStack)
        return row
    }

    private static func formatRAM(rssMB: Double) -> String {
        if rssMB >= 1024 {
            return String(format: "%.1f GB RAM", rssMB / 1024.0)
        }
        return String(format: "%.0f MB RAM", max(0, rssMB))
    }

    @objc private func handleStopServers() {
        actions.onStopServers()
    }

    @objc private func handleStopOnQuitChanged() {
        actions.onStopOnQuitChanged(stopOnQuitSwitch.state == .on)
    }

    @objc private func handleOpenSettings() {
        actions.onOpenSettings?()
    }
}

// MARK: - Transcript Drawer View

private final class PlaybackTranscriptTextView: NSTextView {
    var onClickCharacterIndex: ((Int) -> Void)?
    var isSeekClickEnabled: Bool = false

    private var highlightedWordRects: [NSRect] = []

    func setHighlightedWordRects(_ rects: [NSRect]) {
        let oldRects = highlightedWordRects
        guard oldRects != rects else { return }
        highlightedWordRects = rects
        for rect in oldRects {
            setNeedsDisplay(rect.insetBy(dx: -6, dy: -4))
        }
        for rect in rects {
            setNeedsDisplay(rect.insetBy(dx: -6, dy: -4))
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard !highlightedWordRects.isEmpty else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            MainWindowTheme.bgTranscriptPlaying.setFill()
            for wordRect in highlightedWordRects {
                let pillRect = wordRect.insetBy(dx: -3.5, dy: -1.0)
                if pillRect.intersects(rect) {
                    NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5).fill()
                }
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let downPoint = convert(event.locationInWindow, from: nil)
        super.mouseDown(with: event)
        guard isSeekClickEnabled,
              event.clickCount == 1,
              selectedRange().length == 0,
              !string.isEmpty else {
            return
        }
        let upLocation = NSApp.currentEvent?.locationInWindow ?? event.locationInWindow
        let upPoint = convert(upLocation, from: nil)
        let distance = hypot(upPoint.x - downPoint.x, upPoint.y - downPoint.y)
        guard distance <= 4.0 else { return }

        let charIndex = characterIndexForInsertion(at: upPoint)
        onClickCharacterIndex?(charIndex)
    }
}

final class TranscriptDrawerView: NSView {
    static let preferredWidth: CGFloat = MainWindowLayout.defaultTranscriptWidth
    static let minWidth: CGFloat = MainWindowLayout.minTranscriptWidth
    static let maxWidth: CGFloat = MainWindowLayout.maxTranscriptWidth

    var onSeekToTime: ((TimeInterval) -> Void)?
    var onConfirmRetranscribe: (() -> Void)?

    private let leftBorderView = ThemedDividerView()
    private let headerBottomBorderView = ThemedDividerView()
    private let headerView = NSView()
    private var headerHeightConstraint: NSLayoutConstraint!
    private var titleCenterYConstraint: NSLayoutConstraint!
    private var titleTopConstraint: NSLayoutConstraint!
    private var liveDotCenterYConstraint: NSLayoutConstraint!
    private var liveDotTopConstraint: NSLayoutConstraint!
    private var copyCenterYConstraint: NSLayoutConstraint!
    private var copyTopConstraint: NSLayoutConstraint!
    private var engineCenterYConstraint: NSLayoutConstraint!
    private var engineTopConstraint: NSLayoutConstraint!
    private var engineLeadingToTitleConstraint: NSLayoutConstraint!
    private var engineLeadingToHeaderConstraint: NSLayoutConstraint!
    private var engineTrailingToCopyConstraint: NSLayoutConstraint!
    private var engineTrailingToHeaderConstraint: NSLayoutConstraint!
    private var titleTrailingToEngineConstraint: NSLayoutConstraint!
    private var titleTrailingToCopyConstraint: NSLayoutConstraint!
    private var usesStackedHeader = false
    private var usesWrappedRetranscribeActions = false
    private let liveDotViewImpl = DynamicCircleDotView(diameter: 7, color: .tertiaryLabelColor)
    var liveDotView: NSView { liveDotViewImpl }
    private let titleLabel = NSTextField(labelWithString: L10n.tr("transcript.live_title"))
    private let copyButton = HoverAwareButton()
    var copyButtonToolTip: String? { copyButton.toolTip }
    var cancelRetranscribeToolTip: String? { cancelRetranscribeButton.toolTip }
    var headerFrameForTesting: NSRect { headerView.frame }
    var copyButtonFrameInDrawerForTesting: NSRect { copyButton.convert(copyButton.bounds, to: self) }
    var usesWrappedRetranscribeActionsForTesting: Bool { usesWrappedRetranscribeActions }
    var titleFitsWithoutTruncationForTesting: Bool {
        titleLabel.layoutSubtreeIfNeeded()
        let needed = titleLabel.intrinsicContentSize.width
        return needed <= 1 || titleLabel.frame.width + 0.5 >= min(needed, 72)
    }
    private let engineContainer = NSStackView()
    private let engineStack = NSStackView()
    private let retranscribeActionsRow = NSStackView()
    private weak var languagePopup: NSView?
    private weak var modelPopup: NSView?
    let engineInUseLabel = NSTextField(labelWithString: "")
    let modelUsedLabel = NSTextField(labelWithString: "")
    let retranscribeButton = HoverAwareButton()
    let confirmRetranscribeButton = HoverAwareButton()
    private let cancelRetranscribeButton = HoverAwareButton()
    private var engineHeaderState: MainWindowLayout.TranscriptEngineHeaderState = .choose
    private var isChoosingRetranscribe = false
    private var currentLanguageName = ""
    private var currentModelName = ""
    private let scrollView = NSScrollView()
    private let playbackTextView = PlaybackTranscriptTextView()
    var textView: NSTextView { playbackTextView }
    private let latestButtonImpl = PillActionButton()
    var latestButton: NSButton { latestButtonImpl }

    private var isPinnedToBottom: Bool = true
    private var isProgrammaticScroll: Bool = false
    private var programmaticScrollGeneration: Int = 0
    private var copyResetWorkItem: DispatchWorkItem?
    private(set) var isLive: Bool = false
    private(set) var currentTranscript: String = ""
    var playbackWordTokenCount: Int { playbackWordTokens.count }
    var playbackHighlightIsActive: Bool { isHighlightActive }

    private var timedSegments: [TranscriptTimedSegment]?
    private var alignedWordTokens: [TranscriptWordToken]?
    private var isAligningAudio: Bool = false
    private var playbackCues: [TranscriptCue] = []
    private var playbackWordTokens: [TranscriptWordToken] = []
    private var playbackDuration: TimeInterval = 0
    private var currentPlaybackTime: TimeInterval = 0
    private var isAudioPlaying: Bool = false
    private var isHighlightActive: Bool = false
    private var currentPlaybackState = TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
    private var isFollowingAudio: Bool = true
    private var hasCachedPlaybackDuration: Bool = false

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.preferredWidth, height: NSView.noIntrinsicMetric)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        copyResetWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    static func shouldPinToBottom(visibleMaxY: CGFloat, documentHeight: CGFloat, tolerance: CGFloat = 24) -> Bool {
        documentHeight - visibleMaxY <= tolerance
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        updateBackgroundColor()

        // Allow drawer to compress down to its subview constraints/minWidth without intrinsic preferredWidth forcing fittingSize >= 392.
        setContentHuggingPriority(.init(1), for: .horizontal)
        setContentCompressionResistancePriority(.init(1), for: .horizontal)

        // Left hairline divider
        leftBorderView.wantsLayer = true
        leftBorderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(leftBorderView)

        // Header
        headerView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerView)

        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let copyConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        copyButton.isBordered = false
        copyButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: L10n.tr("transcript.copy_accessibility"))?
            .withSymbolConfiguration(copyConfig)
        copyButton.contentTintColor = .secondaryLabelColor
        copyButton.toolTip = L10n.tr("common.copy")
        copyButton.setAccessibilityLabel(L10n.tr("common.copy"))
        copyButton.target = self
        copyButton.action = #selector(handleCopy)
        copyButton.translatesAutoresizingMaskIntoConstraints = false
        copyButton.wantsLayer = true
        copyButton.layer?.cornerRadius = 6
        copyButton.appliesDefaultHoverFill = true
        copyButton.onHoverAppearance = { [weak copyButton] hovered in
            copyButton?.contentTintColor = hovered ? .labelColor : .secondaryLabelColor
        }

        headerView.addSubview(liveDotViewImpl)
        headerView.addSubview(titleLabel)
        headerView.addSubview(copyButton)

        engineContainer.orientation = .vertical
        engineContainer.alignment = .leading
        engineContainer.spacing = 6
        engineContainer.translatesAutoresizingMaskIntoConstraints = false
        engineContainer.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        engineContainer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerView.addSubview(engineContainer)

        engineStack.orientation = .horizontal
        engineStack.alignment = .centerY
        engineStack.spacing = 6
        engineStack.translatesAutoresizingMaskIntoConstraints = false

        retranscribeActionsRow.orientation = .horizontal
        retranscribeActionsRow.alignment = .centerY
        retranscribeActionsRow.spacing = 6
        retranscribeActionsRow.translatesAutoresizingMaskIntoConstraints = false
        retranscribeActionsRow.isHidden = true

        engineContainer.addArrangedSubview(engineStack)
        engineContainer.addArrangedSubview(retranscribeActionsRow)
        engineStack.widthAnchor.constraint(equalTo: engineContainer.widthAnchor).isActive = true

        engineInUseLabel.font = .systemFont(ofSize: 11, weight: .medium)
        engineInUseLabel.textColor = .secondaryLabelColor
        engineInUseLabel.lineBreakMode = .byTruncatingTail
        engineInUseLabel.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        engineInUseLabel.isHidden = true

        modelUsedLabel.font = .systemFont(ofSize: 11, weight: .medium)
        modelUsedLabel.textColor = .secondaryLabelColor
        modelUsedLabel.lineBreakMode = .byTruncatingTail
        modelUsedLabel.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        modelUsedLabel.isHidden = true

        engineStack.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        engineStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        configureHeaderChip(retranscribeButton, title: L10n.tr("transcript.retranscribe"), action: #selector(handleRetranscribeClicked))
        configureHeaderChip(confirmRetranscribeButton, title: L10n.tr("transcript.transcribe"), action: #selector(handleConfirmRetranscribe))
        configureHeaderChip(cancelRetranscribeButton, title: L10n.tr("common.cancel"), action: #selector(handleCancelRetranscribe))
        retranscribeButton.toolTip = L10n.tr("transcript.retranscribe")
        confirmRetranscribeButton.toolTip = L10n.tr("transcript.transcribe")
        cancelRetranscribeButton.toolTip = L10n.tr("common.cancel")
        retranscribeButton.setAccessibilityLabel(L10n.tr("transcript.retranscribe"))
        confirmRetranscribeButton.setAccessibilityLabel(L10n.tr("transcript.transcribe"))
        cancelRetranscribeButton.setAccessibilityLabel(L10n.tr("common.cancel"))
        retranscribeButton.isHidden = true
        confirmRetranscribeButton.isHidden = true
        cancelRetranscribeButton.isHidden = true

        engineStack.addArrangedSubview(engineInUseLabel)
        engineStack.addArrangedSubview(modelUsedLabel)
        engineStack.addArrangedSubview(retranscribeButton)
        engineStack.addArrangedSubview(confirmRetranscribeButton)
        engineStack.addArrangedSubview(cancelRetranscribeButton)

        headerBottomBorderView.wantsLayer = true
        headerBottomBorderView.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(headerBottomBorderView)

        // Scrollable read-only text view
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 14, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.font = .systemFont(ofSize: 12.5)
        textView.textColor = .labelColor
        playbackTextView.onClickCharacterIndex = { [weak self] charIndex in
            self?.handleTranscriptClick(atUTF16Index: charIndex)
        }

        scrollView.documentView = textView
        addSubview(scrollView)

        // Floating "Latest ↓" capsule pill
        latestButtonImpl.textTitle = L10n.tr("transcript.latest")
        latestButtonImpl.buttonFont = .systemFont(ofSize: 11.5, weight: .semibold)
        latestButtonImpl.backgroundColorToken = MainWindowTheme.bgChipActive
        latestButtonImpl.foregroundColorToken = .labelColor
        latestButtonImpl.borderColorToken = MainWindowTheme.borderSubtle
        latestButtonImpl.fixedHeight = 26
        latestButtonImpl.horizontalPadding = 10
        latestButtonImpl.isHidden = true
        latestButtonImpl.target = self
        latestButtonImpl.action = #selector(handleLatestClicked)
        latestButtonImpl.translatesAutoresizingMaskIntoConstraints = false

        let pillShadow = NSShadow()
        pillShadow.shadowColor = NSColor.black.withAlphaComponent(0.14)
        pillShadow.shadowBlurRadius = 8
        pillShadow.shadowOffset = NSSize(width: 0, height: -2)
        latestButtonImpl.shadow = pillShadow
        addSubview(latestButtonImpl)

        let minWidthConstraint = widthAnchor.constraint(greaterThanOrEqualToConstant: 200)
        minWidthConstraint.priority = .defaultHigh

        NSLayoutConstraint.activate([
            minWidthConstraint,

            leftBorderView.leadingAnchor.constraint(equalTo: leadingAnchor),
            leftBorderView.topAnchor.constraint(equalTo: topAnchor),
            leftBorderView.bottomAnchor.constraint(equalTo: bottomAnchor),
            leftBorderView.widthAnchor.constraint(equalToConstant: 1),

            headerView.leadingAnchor.constraint(equalTo: leftBorderView.trailingAnchor),
            headerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerView.topAnchor.constraint(equalTo: topAnchor),

            liveDotView.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 14),

            titleLabel.leadingAnchor.constraint(equalTo: liveDotView.trailingAnchor, constant: 8),

            copyButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -10),
            copyButton.widthAnchor.constraint(equalToConstant: 26),
            copyButton.heightAnchor.constraint(equalToConstant: 26),

            headerBottomBorderView.leadingAnchor.constraint(equalTo: headerView.leadingAnchor),
            headerBottomBorderView.trailingAnchor.constraint(equalTo: headerView.trailingAnchor),
            headerBottomBorderView.bottomAnchor.constraint(equalTo: headerView.bottomAnchor),
            headerBottomBorderView.heightAnchor.constraint(equalToConstant: 1),

            scrollView.leadingAnchor.constraint(equalTo: leftBorderView.trailingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            latestButton.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            latestButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
        ])

        headerHeightConstraint = headerView.heightAnchor.constraint(equalToConstant: 40)
        liveDotCenterYConstraint = liveDotView.centerYAnchor.constraint(equalTo: headerView.centerYAnchor)
        liveDotTopConstraint = liveDotView.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 12)
        titleCenterYConstraint = titleLabel.centerYAnchor.constraint(equalTo: liveDotView.centerYAnchor)
        titleTopConstraint = titleLabel.centerYAnchor.constraint(equalTo: liveDotView.centerYAnchor)
        copyCenterYConstraint = copyButton.centerYAnchor.constraint(equalTo: liveDotView.centerYAnchor)
        copyTopConstraint = copyButton.centerYAnchor.constraint(equalTo: liveDotView.centerYAnchor)
        engineCenterYConstraint = engineContainer.centerYAnchor.constraint(equalTo: headerView.centerYAnchor)
        engineTopConstraint = engineContainer.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6)
        engineLeadingToTitleConstraint = engineContainer.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8)
        engineLeadingToHeaderConstraint = engineContainer.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 14)
        engineTrailingToCopyConstraint = engineContainer.trailingAnchor.constraint(equalTo: copyButton.leadingAnchor, constant: -6)
        engineTrailingToHeaderConstraint = engineContainer.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -10)
        titleTrailingToEngineConstraint = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: engineContainer.leadingAnchor, constant: -8)
        titleTrailingToCopyConstraint = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: copyButton.leadingAnchor, constant: -8)
        NSLayoutConstraint.activate([
            headerHeightConstraint,
            liveDotCenterYConstraint,
            titleCenterYConstraint,
            copyCenterYConstraint,
            engineCenterYConstraint,
            engineLeadingToTitleConstraint,
            engineTrailingToCopyConstraint,
            titleTrailingToEngineConstraint,
        ])

        applyEngineHeaderVisibility()

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScrollBoundsChanged),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppLanguageDidChange),
            name: .appLanguageDidChange,
            object: nil
        )
    }

    private func updateHeaderLayoutForWidth() {
        let shouldStack = bounds.width > 0 && bounds.width < 520
        let availableEngineWidth = bounds.width - 1 - 14 - 10
        let confirmW = ceil(confirmRetranscribeButton.intrinsicContentSize.width)
        let cancelW = ceil(cancelRetranscribeButton.intrinsicContentSize.width)
        let neededSingleRowWidth = 56 + 6 + 56 + 6 + confirmW + 6 + cancelW
        let shouldWrapRetranscribe = isChoosingRetranscribe
            && bounds.width > 0
            && availableEngineWidth < neededSingleRowWidth

        if shouldWrapRetranscribe != usesWrappedRetranscribeActions {
            usesWrappedRetranscribeActions = shouldWrapRetranscribe
            applyRetranscribeActionPlacement(wrapped: shouldWrapRetranscribe)
        }

        headerHeightConstraint.constant = shouldWrapRetranscribe ? 94 : (shouldStack ? 68 : 40)

        guard shouldStack != usesStackedHeader else { return }
        usesStackedHeader = shouldStack
        if shouldStack {
            liveDotCenterYConstraint.isActive = false
            engineCenterYConstraint.isActive = false
            engineLeadingToTitleConstraint.isActive = false
            engineTrailingToCopyConstraint.isActive = false
            titleTrailingToEngineConstraint.isActive = false

            liveDotTopConstraint.isActive = true
            titleCenterYConstraint.isActive = true
            copyCenterYConstraint.isActive = true
            engineTopConstraint.isActive = true
            engineLeadingToHeaderConstraint.isActive = true
            engineTrailingToHeaderConstraint.isActive = true
            titleTrailingToCopyConstraint.isActive = true
        } else {
            liveDotTopConstraint.isActive = false
            engineTopConstraint.isActive = false
            engineLeadingToHeaderConstraint.isActive = false
            engineTrailingToHeaderConstraint.isActive = false
            titleTrailingToCopyConstraint.isActive = false

            liveDotCenterYConstraint.isActive = true
            titleCenterYConstraint.isActive = true
            copyCenterYConstraint.isActive = true
            engineCenterYConstraint.isActive = true
            engineLeadingToTitleConstraint.isActive = true
            engineTrailingToCopyConstraint.isActive = true
            titleTrailingToEngineConstraint.isActive = true
        }
    }

    private func applyRetranscribeActionPlacement(wrapped: Bool) {
        let buttons = [confirmRetranscribeButton, cancelRetranscribeButton]
        if wrapped {
            for btn in buttons {
                if btn.superview === engineStack {
                    engineStack.removeArrangedSubview(btn)
                    btn.removeFromSuperview()
                }
                if btn.superview !== retranscribeActionsRow {
                    retranscribeActionsRow.addArrangedSubview(btn)
                }
            }
            retranscribeActionsRow.isHidden = !isChoosingRetranscribe
        } else {
            for btn in buttons {
                if btn.superview === retranscribeActionsRow {
                    retranscribeActionsRow.removeArrangedSubview(btn)
                    btn.removeFromSuperview()
                }
                if btn.superview !== engineStack {
                    engineStack.addArrangedSubview(btn)
                }
            }
            retranscribeActionsRow.isHidden = true
        }
    }

    @objc private func handleAppLanguageDidChange() {
        refreshLocalization()
    }

    func refreshLocalization() {
        copyButton.toolTip = L10n.tr("common.copy")
        copyButton.setAccessibilityLabel(L10n.tr("common.copy"))
        retranscribeButton.title = L10n.tr("transcript.retranscribe")
        retranscribeButton.toolTip = L10n.tr("transcript.retranscribe")
        retranscribeButton.setAccessibilityLabel(L10n.tr("transcript.retranscribe"))
        confirmRetranscribeButton.title = L10n.tr("transcript.transcribe")
        confirmRetranscribeButton.toolTip = L10n.tr("transcript.transcribe")
        confirmRetranscribeButton.setAccessibilityLabel(L10n.tr("transcript.transcribe"))
        cancelRetranscribeButton.title = L10n.tr("common.cancel")
        cancelRetranscribeButton.toolTip = L10n.tr("common.cancel")
        cancelRetranscribeButton.setAccessibilityLabel(L10n.tr("common.cancel"))
        updateHeaderIndicator()
        updateFloatingPillVisibility()
        if bounds.width > 0 {
            updateHeaderLayoutForWidth()
        }
    }

    func installEngineControls(languagePopup: NSView, modelPopup: NSView) {
        self.languagePopup = languagePopup
        self.modelPopup = modelPopup
        languagePopup.translatesAutoresizingMaskIntoConstraints = false
        modelPopup.translatesAutoresizingMaskIntoConstraints = false
        languagePopup.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        modelPopup.setContentCompressionResistancePriority(.init(40), for: .horizontal)
        languagePopup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        modelPopup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let langMinW = languagePopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 56)
        langMinW.priority = .defaultHigh
        langMinW.isActive = true
        let modelMinW = modelPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 56)
        modelMinW.priority = .defaultHigh
        modelMinW.isActive = true
        if languagePopup.superview !== engineStack {
            engineStack.insertArrangedSubview(languagePopup, at: 0)
        }
        if modelPopup.superview !== engineStack {
            engineStack.insertArrangedSubview(modelPopup, at: 1)
        }
        applyEngineHeaderVisibility()
    }

    func setEngineHeader(
        state: MainWindowLayout.TranscriptEngineHeaderState,
        languageName: String,
        modelName: String
    ) {
        engineHeaderState = state
        currentLanguageName = languageName
        currentModelName = modelName
        if state != .finished {
            isChoosingRetranscribe = false
        }
        applyEngineHeaderVisibility()
    }

    private func configureHeaderChip(_ button: HoverAwareButton, title: String, action: Selector) {
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.setButtonType(.momentaryChange)
        button.focusRingType = .none
        button.title = title
        button.font = .systemFont(ofSize: 11, weight: .medium)
        button.contentTintColor = .secondaryLabelColor
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.appliesDefaultHoverFill = true
    }

    private func applyEngineHeaderVisibility() {
        let choosing = engineHeaderState == .choose || isChoosingRetranscribe
        languagePopup?.isHidden = !choosing
        modelPopup?.isHidden = !choosing

        switch engineHeaderState {
        case .choose:
            engineInUseLabel.isHidden = true
            modelUsedLabel.isHidden = true
            retranscribeButton.isHidden = true
            confirmRetranscribeButton.isHidden = true
            cancelRetranscribeButton.isHidden = true
        case .inUse:
            engineInUseLabel.stringValue = [currentLanguageName, currentModelName]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            engineInUseLabel.isHidden = engineInUseLabel.stringValue.isEmpty
            modelUsedLabel.isHidden = true
            retranscribeButton.isHidden = true
            confirmRetranscribeButton.isHidden = true
            cancelRetranscribeButton.isHidden = true
        case .finished:
            engineInUseLabel.isHidden = true
            if isChoosingRetranscribe {
                modelUsedLabel.isHidden = true
                retranscribeButton.isHidden = true
                confirmRetranscribeButton.isHidden = false
                cancelRetranscribeButton.isHidden = false
            } else {
                modelUsedLabel.stringValue = currentModelName
                modelUsedLabel.isHidden = currentModelName.isEmpty
                retranscribeButton.isHidden = false
                confirmRetranscribeButton.isHidden = true
                cancelRetranscribeButton.isHidden = true
            }
        }
        if usesWrappedRetranscribeActions {
            retranscribeActionsRow.isHidden = !isChoosingRetranscribe
        } else {
            retranscribeActionsRow.isHidden = true
        }
        if bounds.width > 0 {
            updateHeaderLayoutForWidth()
        }
    }

    @objc private func handleRetranscribeClicked() {
        guard engineHeaderState == .finished else { return }
        isChoosingRetranscribe = true
        applyEngineHeaderVisibility()
    }

    @objc private func handleConfirmRetranscribe() {
        guard engineHeaderState == .finished, isChoosingRetranscribe else { return }
        isChoosingRetranscribe = false
        applyEngineHeaderVisibility()
        onConfirmRetranscribe?()
    }

    @objc private func handleCancelRetranscribe() {
        isChoosingRetranscribe = false
        applyEngineHeaderVisibility()
    }

    func resetRetranscribeChooser() {
        isChoosingRetranscribe = false
        applyEngineHeaderVisibility()
    }

    func updateTranscript(_ text: String, isLive: Bool) {
        let wasLive = self.isLive
        self.isLive = isLive
        if !wasLive && isLive {
            isPinnedToBottom = true
        }
        cancelInFlightProgrammaticScroll()
        if isLive && (isHighlightActive || isAudioPlaying) {
            isHighlightActive = false
            isAudioPlaying = false
            isAligningAudio = false
            alignedWordTokens = nil
            currentPlaybackState = TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
            playbackWordTokens = []
            playbackTextView.setHighlightedWordRects([])
            isFollowingAudio = true
        }
        playbackTextView.isSeekClickEnabled = !isLive && !playbackWordTokens.isEmpty
        updateHeaderIndicator()

        if text != currentTranscript {
            currentTranscript = text
            alignedWordTokens = nil
            isAligningAudio = false
            rebuildCuesIfPossible()
            if playbackWordTokens.isEmpty && isHighlightActive {
                isHighlightActive = false
                currentPlaybackState = TranscriptPlaybackState(
                    spokenPrefixLength: 0,
                    activeWordIndex: nil,
                    scrollAnchorWordIndex: nil
                )
                playbackTextView.setHighlightedWordRects([])
            }
            playbackTextView.isSeekClickEnabled = !isLive && !playbackWordTokens.isEmpty
            applyBaseTranscriptAttributedString()
            if isHighlightActive {
                applyPlaybackHighlightStyling()
            }

            if isLive && isPinnedToBottom {
                scrollToBottom()
            } else if !isLive && !isHighlightActive {
                isProgrammaticScroll = true
                scrollView.contentView.scroll(to: .zero)
                scrollView.reflectScrolledClipView(scrollView.contentView)
                isProgrammaticScroll = false
                isPinnedToBottom = false
            }
            updateFloatingPillVisibility()
        } else if wasLive != isLive {
            applyBaseTranscriptAttributedString()
            if isHighlightActive {
                applyPlaybackHighlightStyling()
            }
            if isLive && isPinnedToBottom {
                scrollToBottom()
            }
            updateFloatingPillVisibility()
        }
    }

    func setTimedSegments(_ segments: [TranscriptTimedSegment]?) {
        timedSegments = segments
        rebuildCuesIfPossible()
        playbackTextView.isSeekClickEnabled = !isLive && !playbackWordTokens.isEmpty
        if isHighlightActive {
            currentPlaybackState = TranscriptPlaybackSync.playbackState(
                at: currentPlaybackTime,
                in: playbackWordTokens,
                totalUTF16Length: (currentTranscript as NSString).length
            )
            applyPlaybackHighlightStyling()
            updateFloatingPillVisibility()
        }
    }

    func setAlignedWordTokens(_ tokens: [TranscriptWordToken]?) {
        alignedWordTokens = (tokens?.isEmpty == false) ? tokens : nil
        rebuildCuesIfPossible()
        playbackTextView.isSeekClickEnabled = !isLive && !playbackWordTokens.isEmpty
        if isHighlightActive || isAudioPlaying {
            let shouldHighlight = !isLive && !playbackWordTokens.isEmpty && (isAudioPlaying || currentPlaybackTime > 0.05)
            isHighlightActive = shouldHighlight
            currentPlaybackState = shouldHighlight
                ? TranscriptPlaybackSync.playbackState(
                    at: currentPlaybackTime,
                    in: playbackWordTokens,
                    totalUTF16Length: (currentTranscript as NSString).length
                )
                : TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
            applyPlaybackHighlightStyling()
            if shouldHighlight && isFollowingAudio, let idx = currentPlaybackState.scrollAnchorWordIndex {
                scrollWordIntoView(at: idx)
            }
            updateFloatingPillVisibility()
        }
        updateHeaderIndicator()
    }

    func setAligningAudio(_ aligning: Bool) {
        guard isAligningAudio != aligning else { return }
        isAligningAudio = aligning
        updateHeaderIndicator()
    }

    func updatePlaybackPosition(currentTime: TimeInterval, duration: TimeInterval, isPlaying: Bool) {
        guard !isLive else { return }

        let safeTime = currentTime.isFinite ? max(0, currentTime) : 0
        let safeDuration = duration.isFinite ? max(0, duration) : 0
        let durationChanged = !hasCachedPlaybackDuration || abs(safeDuration - playbackDuration) > 0.5
        if durationChanged && safeDuration > 0 {
            playbackDuration = safeDuration
            hasCachedPlaybackDuration = true
            rebuildCuesIfPossible()
        } else if safeDuration <= 0 && !hasCachedPlaybackDuration {
            playbackDuration = 0
        }

        currentPlaybackTime = safeTime
        isAudioPlaying = isPlaying
        playbackTextView.isSeekClickEnabled = !playbackWordTokens.isEmpty

        let shouldHighlight = !playbackWordTokens.isEmpty && (isPlaying || safeTime > 0.05)
        let highlightToggled = shouldHighlight != isHighlightActive
        isHighlightActive = shouldHighlight

        let totalLen = (currentTranscript as NSString).length
        let nextState = shouldHighlight
            ? TranscriptPlaybackSync.playbackState(at: safeTime, in: playbackWordTokens, totalUTF16Length: totalLen)
            : TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
        let stateChanged = nextState != currentPlaybackState
        let scrollChanged = nextState.scrollAnchorWordIndex != currentPlaybackState.scrollAnchorWordIndex
        currentPlaybackState = nextState

        updateHeaderIndicator()

        if highlightToggled || stateChanged {
            applyPlaybackHighlightStyling()
            if shouldHighlight && isFollowingAudio && (highlightToggled || scrollChanged),
               let idx = nextState.scrollAnchorWordIndex {
                scrollWordIntoView(at: idx)
            }
        }
        updateFloatingPillVisibility()
    }

    func clearPlaybackHighlight() {
        let hadHighlight = isHighlightActive || isAudioPlaying || currentPlaybackState.activeWordIndex != nil || currentPlaybackState.spokenPrefixLength > 0
        cancelInFlightProgrammaticScroll()
        timedSegments = nil
        isHighlightActive = false
        isAudioPlaying = false
        isAligningAudio = false
        alignedWordTokens = nil
        currentPlaybackState = TranscriptPlaybackState(spokenPrefixLength: 0, activeWordIndex: nil, scrollAnchorWordIndex: nil)
        currentPlaybackTime = 0
        isFollowingAudio = true
        playbackDuration = 0
        hasCachedPlaybackDuration = false
        playbackCues = []
        playbackWordTokens = []
        playbackTextView.setHighlightedWordRects([])
        playbackTextView.isSeekClickEnabled = false
        updateHeaderIndicator()
        if hadHighlight {
            applyBaseTranscriptAttributedString()
        }
        updateFloatingPillVisibility()
    }

    private func cancelInFlightProgrammaticScroll() {
        programmaticScrollGeneration += 1
        if isProgrammaticScroll {
            let clipView = scrollView.contentView
            clipView.scroll(to: clipView.bounds.origin)
            scrollView.reflectScrolledClipView(clipView)
            isProgrammaticScroll = false
        }
    }

    private func rebuildCuesIfPossible() {
        guard !isLive else {
            playbackCues = []
            playbackWordTokens = []
            return
        }
        if MainWindowLayout.isPlaceholderTranscript(currentTranscript)
            || Self.isLocalizedPlaceholderTranscript(currentTranscript) {
            alignedWordTokens = nil
            playbackCues = []
            playbackWordTokens = []
            return
        }
        if let aligned = alignedWordTokens, !aligned.isEmpty {
            let maxUTF16 = (currentTranscript as NSString).length
            let valid = aligned.filter {
                $0.utf16Range.location >= 0 && $0.utf16Range.length > 0 && ($0.utf16Range.location + $0.utf16Range.length) <= maxUTF16
            }
            if !valid.isEmpty {
                playbackWordTokens = valid
                playbackCues = TranscriptPlaybackSync.buildCues(
                    transcript: currentTranscript,
                    segments: timedSegments,
                    duration: playbackDuration
                )
                return
            }
        }
        playbackCues = TranscriptPlaybackSync.buildCues(
            transcript: currentTranscript,
            segments: timedSegments,
            duration: playbackDuration
        )
        playbackWordTokens = TranscriptPlaybackSync.buildWordTokens(
            transcript: currentTranscript,
            cues: playbackCues
        )
    }

    private func applyBaseTranscriptAttributedString() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.44
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        textView.textStorage?.setAttributedString(NSAttributedString(string: currentTranscript, attributes: attrs))
    }

    private func applyPlaybackHighlightStyling() {
        guard let storage = textView.textStorage, storage.length > 0 else {
            playbackTextView.setHighlightedWordRects([])
            return
        }
        let fullRange = NSRange(location: 0, length: storage.length)
        var activeWordRangeForPill: NSRange?

        storage.beginEditing()
        storage.removeAttribute(.backgroundColor, range: fullRange)

        if isHighlightActive {
            let prefixLen = min(max(0, currentPlaybackState.spokenPrefixLength), storage.length)
            if let idx = currentPlaybackState.activeWordIndex,
               playbackWordTokens.indices.contains(idx) {
                let activeRange = playbackWordTokens[idx].utf16Range
                let activeEnd = activeRange.location + activeRange.length
                if activeRange.location >= 0 && activeEnd <= storage.length {
                    // Style A (Word-by-Word Karaoke Sweep): constant font size/weight prevents line-wrap jitter.
                    if activeRange.location > 0 {
                        storage.addAttribute(
                            .foregroundColor,
                            value: NSColor.labelColor,
                            range: NSRange(location: 0, length: activeRange.location)
                        )
                    }
                    storage.addAttribute(
                        .foregroundColor,
                        value: MainWindowTheme.accentLinkText,
                        range: activeRange
                    )
                    if activeEnd < storage.length {
                        storage.addAttribute(
                            .foregroundColor,
                            value: MainWindowTheme.textTranscriptUpcoming,
                            range: NSRange(location: activeEnd, length: storage.length - activeEnd)
                        )
                    }
                    activeWordRangeForPill = activeRange
                } else {
                    storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: fullRange)
                }
            } else {
                // Pause, leading silence, or past-end: show spoken prefix crisp, upcoming muted, zero glow pill.
                if prefixLen > 0 {
                    storage.addAttribute(
                        .foregroundColor,
                        value: NSColor.labelColor,
                        range: NSRange(location: 0, length: prefixLen)
                    )
                }
                if prefixLen < storage.length {
                    storage.addAttribute(
                        .foregroundColor,
                        value: MainWindowTheme.textTranscriptUpcoming,
                        range: NSRange(location: prefixLen, length: storage.length - prefixLen)
                    )
                }
            }
        } else {
            storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: fullRange)
        }
        storage.endEditing()

        // Compute glyph rects strictly after storage.endEditing() so NSLayoutManager never lays out mid-edit.
        if let activeRange = activeWordRangeForPill {
            playbackTextView.setHighlightedWordRects(enclosingRects(forUTF16Range: activeRange))
        } else {
            playbackTextView.setHighlightedWordRects([])
        }
    }

    private func enclosingRects(forUTF16Range range: NSRange) -> [NSRect] {
        guard !isHidden,
              textView.bounds.width > 1,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              textContainer.containerSize.width > 1,
              let storage = textView.textStorage,
              range.location >= 0,
              range.length > 0,
              range.location + range.length <= storage.length else {
            return []
        }
        layoutManager.ensureLayout(for: textContainer)
        let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        guard glyphRange.location != NSNotFound,
              glyphRange.length > 0,
              glyphRange.location + glyphRange.length <= layoutManager.numberOfGlyphs else {
            return []
        }

        let origin = textView.textContainerOrigin
        var rects: [NSRect] = []
        layoutManager.enumerateEnclosingRects(
            forGlyphRange: glyphRange,
            withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
            in: textContainer
        ) { rect, _ in
            guard rect.width > 0 && rect.height > 0 else { return }
            rects.append(rect.offsetBy(dx: origin.x, dy: origin.y))
        }
        return rects
    }

    private func scrollWordIntoView(at index: Int) {
        guard playbackWordTokens.indices.contains(index) else { return }
        let rects = enclosingRects(forUTF16Range: playbackWordTokens[index].utf16Range)
        guard let firstRect = rects.first else { return }
        let wordRect = rects.dropFirst().reduce(firstRect) { $0.union($1) }

        let clipView = scrollView.contentView
        let clipBounds = clipView.bounds
        let comfortInset = min(56, clipBounds.height * 0.22)
        let safeTop = clipBounds.minY + comfortInset
        let safeBottom = clipBounds.maxY - comfortInset
        guard wordRect.minY < safeTop || wordRect.maxY > safeBottom else { return }

        let docHeight = scrollView.documentView?.bounds.height ?? textView.bounds.height
        let maxOriginY = max(0, docHeight - clipBounds.height)
        let desiredY = min(max(0, wordRect.midY - clipBounds.height * 0.42), maxOriginY)
        guard abs(desiredY - clipBounds.origin.y) > 1.0 else { return }

        programmaticScrollGeneration += 1
        let generation = programmaticScrollGeneration
        isProgrammaticScroll = true

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            clipView.animator().setBoundsOrigin(NSPoint(x: 0, y: desiredY))
        }, completionHandler: { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.programmaticScrollGeneration == generation else { return }
                self.scrollView.reflectScrolledClipView(self.scrollView.contentView)
                self.isProgrammaticScroll = false
            }
        })
    }

    private func isWordVisibleInViewport(at index: Int) -> Bool {
        guard playbackWordTokens.indices.contains(index) else { return true }
        let rects = enclosingRects(forUTF16Range: playbackWordTokens[index].utf16Range)
        guard let firstRect = rects.first else { return true }
        let wordRect = rects.dropFirst().reduce(firstRect) { $0.union($1) }
        return scrollView.contentView.bounds.intersects(wordRect)
    }

    private func handleTranscriptClick(atUTF16Index charIndex: Int) {
        guard !isLive else { return }
        if let token = TranscriptPlaybackSync.wordToken(atUTF16Index: charIndex, in: playbackWordTokens) {
            isFollowingAudio = true
            onSeekToTime?(token.start)
            return
        }
        if let cue = TranscriptPlaybackSync.cue(atUTF16Index: charIndex, in: playbackCues) {
            isFollowingAudio = true
            onSeekToTime?(cue.start)
        }
    }

    static func isLocalizedPlaceholderTranscript(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return true
        }
        let localizedPlaceholders = [
            L10n.tr("transcript.placeholder.idle"),
            L10n.tr("transcript.placeholder.no_saved"),
            L10n.tr("transcript.placeholder.unavailable"),
            L10n.tr("transcript.placeholder.recording_in_progress"),
            L10n.tr("transcript.placeholder.live_off"),
            L10n.tr("transcript.placeholder.listening"),
            L10n.tr("transcript.placeholder.model_loading"),
            L10n.tr("transcript.placeholder.no_speech"),
        ]
        return localizedPlaceholders.contains(trimmed)
    }

    private func updateHeaderIndicator() {
        if isLive {
            liveDotViewImpl.dotColor = MainWindowTheme.stateRecording
            titleLabel.stringValue = L10n.tr("transcript.live_title")
        } else if isAudioPlaying {
            liveDotViewImpl.dotColor = NSColor.controlAccentColor
            titleLabel.stringValue = L10n.tr("transcript.title_with_time", Self.formatCompactTime(currentPlaybackTime, total: playbackDuration))
        } else if isHighlightActive {
            liveDotViewImpl.dotColor = NSColor.controlAccentColor.withAlphaComponent(0.55)
            titleLabel.stringValue = L10n.tr("transcript.title_with_time", Self.formatCompactTime(currentPlaybackTime, total: playbackDuration))
        } else if isAligningAudio {
            liveDotViewImpl.dotColor = NSColor.controlAccentColor.withAlphaComponent(0.45)
            titleLabel.stringValue = L10n.tr("transcript.title_syncing")
        } else {
            liveDotViewImpl.dotColor = .tertiaryLabelColor
            titleLabel.stringValue = L10n.tr("pane.transcript")
        }
    }

    private static func formatCompactTime(_ seconds: TimeInterval, total: TimeInterval) -> String {
        let safe: Int
        if seconds.isFinite && seconds > 0 {
            safe = Int(min(seconds.rounded(.towardZero), Double(Int.max / 2)))
        } else {
            safe = 0
        }
        let hours = safe / 3600
        let mins = (safe % 3600) / 60
        let secs = safe % 60
        if (total.isFinite && total >= 3600) || hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    private func scrollToBottom() {
        let len = textView.string.utf16.count
        guard len > 0 else {
            latestButton.isHidden = true
            return
        }
        isProgrammaticScroll = true
        textView.scrollRangeToVisible(NSRange(location: len - 1, length: 1))
        isProgrammaticScroll = false
        isPinnedToBottom = true
        latestButton.isHidden = true
    }

    private func updateFloatingPillVisibility() {
        if !isLive && isHighlightActive {
            if !isFollowingAudio {
                latestButtonImpl.textTitle = L10n.tr("transcript.follow_audio")
                latestButtonImpl.backgroundColorToken = NSColor.controlAccentColor
                latestButtonImpl.foregroundColorToken = .white
                latestButtonImpl.borderColorToken = NSColor.controlAccentColor
                latestButton.isHidden = false
            } else {
                latestButton.isHidden = true
            }
            return
        }

        latestButtonImpl.textTitle = L10n.tr("transcript.latest")
        latestButtonImpl.backgroundColorToken = MainWindowTheme.bgChipActive
        latestButtonImpl.foregroundColorToken = .labelColor
        latestButtonImpl.borderColorToken = MainWindowTheme.borderSubtle

        guard isLive, let docView = scrollView.documentView else {
            latestButton.isHidden = true
            return
        }
        let visibleMaxY = scrollView.contentView.bounds.maxY
        let docHeight = docView.bounds.height
        let pinned = Self.shouldPinToBottom(visibleMaxY: visibleMaxY, documentHeight: docHeight)
        isPinnedToBottom = pinned
        latestButton.isHidden = pinned || docHeight <= scrollView.contentView.bounds.height + 4
    }

    private func updateBackgroundColor() {
        layer?.backgroundColor = MainWindowTheme.resolvedCGColor(MainWindowTheme.bgDrawer, for: self)
    }

    override func layout() {
        // Update header height/constraints before AppKit sizes headerView and its subviews,
        // otherwise changing headerHeightConstraint after super.layout() leaves copyButton
        // offset against a stale headerView frame height.
        updateHeaderLayoutForWidth()
        super.layout()
        if isHighlightActive,
           let idx = currentPlaybackState.activeWordIndex,
           playbackWordTokens.indices.contains(idx) {
            playbackTextView.setHighlightedWordRects(enclosingRects(forUTF16Range: playbackWordTokens[idx].utf16Range))
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackgroundColor()
        if isHighlightActive {
            applyPlaybackHighlightStyling()
            playbackTextView.needsDisplay = true
        }
    }

    @objc private func handleScrollBoundsChanged() {
        guard !isProgrammaticScroll else { return }
        if !isLive && isHighlightActive {
            if let idx = currentPlaybackState.scrollAnchorWordIndex, !isWordVisibleInViewport(at: idx) {
                isFollowingAudio = false
                updateFloatingPillVisibility()
            }
            return
        }
        updateFloatingPillVisibility()
    }

    @objc private func handleLatestClicked() {
        if !isLive && isHighlightActive {
            isFollowingAudio = true
            updateFloatingPillVisibility()
            if let idx = currentPlaybackState.scrollAnchorWordIndex {
                scrollWordIntoView(at: idx)
            }
            return
        }
        scrollToBottom()
    }

    @objc private func handleCopy() {
        guard !currentTranscript.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(currentTranscript, forType: .string)

        copyResetWorkItem?.cancel()
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        copyButton.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Copied")?
            .withSymbolConfiguration(config)
        copyButton.contentTintColor = MainWindowTheme.stateSaved

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let defaultConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
            self.copyButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: L10n.tr("transcript.copy_accessibility"))?
                .withSymbolConfiguration(defaultConfig)
            self.copyButton.contentTintColor = self.copyButton.isPointerHovered ? .labelColor : .secondaryLabelColor
        }
        copyResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}
