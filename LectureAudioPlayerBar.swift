import AppKit
import AVFoundation

/// Inline audio playback bar with skip controls, smooth scrubbing, timecode, and playback rate chip.
final class LectureAudioPlayerBar: NSView {
    static let barHeight: CGFloat = 40

    private static let supportedRates: [Float] = [1.0, 1.25, 1.5, 2.0]
    private static let cornerRadius: CGFloat = 10
    private static let playButtonSize: CGFloat = 26
    private static let skipInterval: TimeInterval = 15

    // Self-contained dynamic colors matching Option 1 Figma so this file compiles independently.
    private static func dynamicColor(light: UInt32, dark: UInt32, name: String) -> NSColor {
        NSColor(name: NSColor.Name(name)) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
        }
    }

    private static let barBackgroundColor = dynamicColor(light: 0xF6F6F7, dark: 0x242427, name: "AudioPlayerBar.bg")
    private static let barBorderColor = dynamicColor(light: 0xE5E5EA, dark: 0x36363A, name: "AudioPlayerBar.border")
    private static let chipBackgroundColor = dynamicColor(light: 0xECECEF, dark: 0x313136, name: "AudioPlayerBar.chipBg")
    private static let chipBorderColor = dynamicColor(light: 0xDCDEE3, dark: 0x43434A, name: "AudioPlayerBar.chipBorder")

    private final class HoverChromeButton: NSButton {
        private var hoverTrackingArea: NSTrackingArea?
        private(set) var isPointerHovered = false
        var onHoverChanged: ((Bool) -> Void)?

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
        }

        override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            setHovered(isEnabled)
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            setHovered(false)
        }

        override var isEnabled: Bool {
            didSet {
                if !isEnabled { setHovered(false) }
            }
        }

        private func setHovered(_ hovered: Bool) {
            guard isPointerHovered != hovered else { return }
            isPointerHovered = hovered
            onHoverChanged?(hovered)
        }
    }

    private final class ScrubSlider: NSSlider {
        var onTrackingChanged: ((_ isTracking: Bool, _ value: Double) -> Void)?

        override func mouseDown(with event: NSEvent) {
            guard isEnabled else {
                super.mouseDown(with: event)
                return
            }
            onTrackingChanged?(true, doubleValue)
            super.mouseDown(with: event)
            onTrackingChanged?(false, doubleValue)
        }
    }

    var onPlaybackError: ((String) -> Void)?
    var onPlaybackProgress: ((_ currentTime: TimeInterval, _ duration: TimeInterval, _ isPlaying: Bool) -> Void)?

    private(set) var currentAudioURL: URL?
    private(set) var isPlaying: Bool = false
    private(set) var playbackRate: Float = 1.0
    private(set) var durationSeconds: TimeInterval = 0
    private(set) var currentTimeSeconds: TimeInterval = 0

    var hasActivePlayer: Bool { player != nil }

    private var currentAsset: AVURLAsset?
    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var languageChangeObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var durationLoadTask: Task<Void, Never>?
    private var loadGeneration: Int = 0
    private var seekGeneration: Int = 0
    private var isSeeking: Bool = false

    private var isScrubbing: Bool = false
    private var wasPlayingBeforeScrub: Bool = false
    private var isPlaybackDisabled: Bool = false
    private var disabledReason: String?

    private let playPauseButton = HoverChromeButton()
    private let skipBackButton = HoverChromeButton()
    private let skipForwardButton = HoverChromeButton()
    private let scrubSlider = ScrubSlider()
    private let timeLabel = NSTextField(labelWithString: "00:00 / 00:00")
    private let speedButton = HoverChromeButton()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
    }

    deinit {
        durationLoadTask?.cancel()
        if let token = timeObserverToken, let player = player {
            player.removeTimeObserver(token)
        }
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        statusObservation?.invalidate()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.barHeight)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearanceColors()
    }

    // MARK: - Public Controls

    func load(audioURL: URL?, durationHint: TimeInterval = 0) {
        guard let audioURL = audioURL else {
            stopAndClear()
            return
        }

        let normalizedHint = durationHint.isFinite ? max(0, durationHint) : 0
        if currentAudioURL == audioURL {
            let hasReusableState = player == nil || (player?.currentItem != nil && player?.currentItem?.status != .failed)
            if hasReusableState {
                if durationSeconds <= 0 && normalizedHint > 0 {
                    durationSeconds = normalizedHint
                    updateTimelineUI()
                }
                return
            }
        }

        teardownPlayer()
        currentAudioURL = audioURL
        isPlaying = false
        currentTimeSeconds = 0
        durationSeconds = normalizedHint

        // Defer AVPlayer creation until playback starts so idle lectures do not hold an unused AudioQueue.
        let asset = AVURLAsset(url: audioURL)
        currentAsset = asset

        updateControlsEnabled()
        updatePlayPauseAppearance()
        updateTimelineUI()

        loadGeneration += 1
        let generation = loadGeneration
        durationLoadTask = Task { [weak self] in
            do {
                let loadedDuration = try await asset.load(.duration)
                let seconds = loadedDuration.seconds
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self = self, self.loadGeneration == generation else { return }
                    if seconds.isFinite && seconds > 0 {
                        self.durationSeconds = seconds
                        self.updateTimelineUI()
                        self.notifyPlaybackProgress()
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self = self, self.loadGeneration == generation else { return }
                    if self.durationSeconds <= 0 {
                        self.onPlaybackError?(error.localizedDescription)
                    }
                }
            }
        }
    }

    func seek(to seconds: TimeInterval, autoPlay: Bool = true) {
        guard currentAudioURL != nil else { return }

        let targetSeconds = clampedSeekTarget(seconds)
        currentTimeSeconds = targetSeconds
        updateTimelineUI()
        notifyPlaybackProgress()

        let activePlayer: AVPlayer?
        if let existing = player, existing.currentItem != nil && existing.currentItem?.status != .failed {
            activePlayer = existing
        } else if autoPlay && !isPlaybackDisabled {
            activePlayer = ensurePlayer()
        } else {
            activePlayer = nil
        }

        guard let activePlayer else { return }

        seekGeneration += 1
        let loadGen = loadGeneration
        let seekGen = seekGeneration
        isSeeking = true

        let cmTime = CMTime(seconds: targetSeconds, preferredTimescale: 600)
        activePlayer.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self = self,
                      self.loadGeneration == loadGen,
                      self.seekGeneration == seekGen else { return }
                self.isSeeking = false
                if finished && autoPlay && !self.isPlaybackDisabled {
                    self.startPlayback()
                }
            }
        }
    }

    func togglePlayPause() {
        guard !isPlaybackDisabled, currentAudioURL != nil else { return }
        if isPlaying {
            pause()
        } else if durationSeconds > 0 && currentTimeSeconds >= durationSeconds - 0.15 {
            seek(to: 0, autoPlay: true)
        } else if player == nil && currentTimeSeconds > 0 {
            seek(to: currentTimeSeconds, autoPlay: true)
        } else {
            startPlayback()
        }
    }

    func skip(by deltaSeconds: TimeInterval) {
        guard currentAudioURL != nil else { return }
        let wasPlaying = isPlaying
        seek(to: currentTimeSeconds + deltaSeconds, autoPlay: wasPlaying)
    }

    func pause() {
        seekGeneration += 1
        isSeeking = false
        player?.pause()
        isPlaying = false
        updatePlayPauseAppearance()
        notifyPlaybackProgress()
    }

    func stopAndClear() {
        seekGeneration += 1
        isSeeking = false
        wasPlayingBeforeScrub = false
        teardownPlayer()
        currentAudioURL = nil
        isPlaying = false
        durationSeconds = 0
        currentTimeSeconds = 0
        isScrubbing = false
        updatePlayPauseAppearance()
        updateControlsEnabled()
        updateTimelineUI()
        notifyPlaybackProgress()
    }

    func setPlaybackDisabled(_ disabled: Bool, reason: String? = nil) {
        isPlaybackDisabled = disabled
        disabledReason = disabled ? reason : nil
        if disabled && isPlaying {
            pause()
        }
        toolTip = disabledReason
        updateControlsEnabled()
    }

    func cyclePlaybackRate() {
        let nextIndex: Int
        if let currentIndex = Self.supportedRates.firstIndex(of: playbackRate) {
            nextIndex = (currentIndex + 1) % Self.supportedRates.count
        } else {
            nextIndex = 0
        }
        playbackRate = Self.supportedRates[nextIndex]
        updateSpeedTitle()
        if isPlaying {
            player?.rate = playbackRate
        }
    }

    // MARK: - Formatting

    static func formatRate(_ rate: Float) -> String {
        guard rate.isFinite, rate > 0 else { return "1x" }
        if rate == 1.0 { return "1x" }
        if rate == 1.25 { return "1.25x" }
        if rate == 1.5 { return "1.5x" }
        if rate == 2.0 { return "2x" }
        if rate.rounded() == rate, rate <= Float(Int.max / 2) {
            return "\(Int(rate))x"
        }
        return String(format: "%gx", rate)
    }

    static func formatTime(_ seconds: TimeInterval, forceHours: Bool = false) -> String {
        let safeSeconds: Int
        if seconds.isFinite && seconds > 0 {
            safeSeconds = Int(min(seconds.rounded(.towardZero), Double(Int.max / 2)))
        } else {
            safeSeconds = 0
        }
        let hours = safeSeconds / 3600
        let minutes = (safeSeconds % 3600) / 60
        let secs = safeSeconds % 60
        if forceHours || hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    // MARK: - Setup & Layout

    private func configureView() {
        wantsLayer = true
        layer?.cornerRadius = Self.cornerRadius
        layer?.borderWidth = 1

        configurePlayPauseButton()
        configureSkipButton(skipBackButton, symbolName: "gobackward.15", toolTip: L10n.tr("audio.back_15s"), action: #selector(handleSkipBack))
        configureSkipButton(skipForwardButton, symbolName: "goforward.15", toolTip: L10n.tr("audio.forward_15s"), action: #selector(handleSkipForward))
        configureSlider()
        configureTimeLabel()
        configureSpeedButton()

        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }

        let stack = NSStackView(views: [
            playPauseButton,
            skipBackButton,
            skipForwardButton,
            scrubSlider,
            timeLabel,
            speedButton
        ])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.barHeight),

            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),

            playPauseButton.widthAnchor.constraint(equalToConstant: Self.playButtonSize),
            playPauseButton.heightAnchor.constraint(equalToConstant: Self.playButtonSize),

            skipBackButton.widthAnchor.constraint(equalToConstant: 24),
            skipBackButton.heightAnchor.constraint(equalToConstant: 24),

            skipForwardButton.widthAnchor.constraint(equalToConstant: 24),
            skipForwardButton.heightAnchor.constraint(equalToConstant: 24),

            scrubSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 80),

            speedButton.heightAnchor.constraint(equalToConstant: 22),
            speedButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        scrubSlider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        scrubSlider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        speedButton.setContentHuggingPriority(.required, for: .horizontal)
        speedButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        refreshAppearanceColors()
        updateSpeedTitle()
        updateControlsEnabled()
        updateTimelineUI()
    }

    private func configurePlayPauseButton() {
        playPauseButton.wantsLayer = true
        playPauseButton.isBordered = false
        playPauseButton.bezelStyle = .shadowlessSquare
        playPauseButton.title = ""
        playPauseButton.imagePosition = .imageOnly
        playPauseButton.contentTintColor = .white
        playPauseButton.layer?.cornerRadius = Self.playButtonSize / 2
        playPauseButton.target = self
        playPauseButton.action = #selector(handlePlayPause)
        playPauseButton.setAccessibilityLabel(L10n.tr("audio.play_or_pause"))
        playPauseButton.toolTip = L10n.tr("audio.play")
        playPauseButton.onHoverChanged = { [weak self] _ in
            self?.refreshAppearanceColors()
        }
        updatePlayPauseAppearance()
    }

    private func configureSkipButton(_ button: NSButton, symbolName: String, toolTip: String, action: Selector) {
        button.isBordered = false
        button.bezelStyle = .shadowlessSquare
        button.title = ""
        button.imagePosition = .imageOnly
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?.withSymbolConfiguration(config)
        button.contentTintColor = .secondaryLabelColor
        button.target = self
        button.action = action
        button.toolTip = toolTip
        button.setAccessibilityLabel(toolTip)
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        if let hoverButton = button as? HoverChromeButton {
            hoverButton.onHoverChanged = { [weak self, weak hoverButton] hovered in
                hoverButton?.contentTintColor = hovered ? .labelColor : .secondaryLabelColor
                self?.refreshAppearanceColors()
            }
        }
    }

    private func configureSlider() {
        scrubSlider.minValue = 0
        scrubSlider.maxValue = 1
        scrubSlider.doubleValue = 0
        scrubSlider.isContinuous = true
        scrubSlider.controlSize = .small
        scrubSlider.target = self
        scrubSlider.action = #selector(handleSliderChanged)
        scrubSlider.setAccessibilityLabel(L10n.tr("audio.playback_position"))
        scrubSlider.onTrackingChanged = { [weak self] isTracking, value in
            guard let self = self else { return }
            self.isScrubbing = isTracking
            if isTracking {
                self.wasPlayingBeforeScrub = self.isPlaying
                if self.isPlaying {
                    self.pause()
                }
                self.currentTimeSeconds = self.clampedSeekTarget(value)
                self.updateTimeLabel()
                self.notifyPlaybackProgress()
            } else {
                let shouldResume = self.wasPlayingBeforeScrub
                self.wasPlayingBeforeScrub = false
                self.seek(to: value, autoPlay: shouldResume)
            }
        }
    }

    private func configureTimeLabel() {
        timeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        timeLabel.textColor = .secondaryLabelColor
        timeLabel.alignment = .right
    }

    private func configureSpeedButton() {
        speedButton.wantsLayer = true
        speedButton.isBordered = false
        speedButton.bezelStyle = .shadowlessSquare
        speedButton.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        speedButton.contentTintColor = .labelColor
        speedButton.layer?.cornerRadius = 11
        speedButton.layer?.borderWidth = 1
        speedButton.target = self
        speedButton.action = #selector(handleSpeedCycle)
        speedButton.toolTip = L10n.tr("audio.speed")
        speedButton.setAccessibilityLabel(L10n.tr("audio.playback_speed"))
        speedButton.onHoverChanged = { [weak self] _ in
            self?.refreshAppearanceColors()
        }
    }

    private func refreshAppearanceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Self.barBackgroundColor.cgColor
            layer?.borderColor = Self.barBorderColor.cgColor
            let playFill = playPauseButton.isPointerHovered && playPauseButton.isEnabled
                ? (NSColor.controlAccentColor.blended(withFraction: 0.18, of: .white) ?? NSColor.controlAccentColor)
                : NSColor.controlAccentColor
            playPauseButton.layer?.backgroundColor = playFill.cgColor
            skipBackButton.layer?.backgroundColor = (skipBackButton.isPointerHovered && skipBackButton.isEnabled)
                ? Self.chipBackgroundColor.cgColor
                : NSColor.clear.cgColor
            skipForwardButton.layer?.backgroundColor = (skipForwardButton.isPointerHovered && skipForwardButton.isEnabled)
                ? Self.chipBackgroundColor.cgColor
                : NSColor.clear.cgColor
            let speedFill = speedButton.isPointerHovered && speedButton.isEnabled
                ? Self.chipBorderColor
                : Self.chipBackgroundColor
            speedButton.layer?.backgroundColor = speedFill.cgColor
            speedButton.layer?.borderColor = Self.chipBorderColor.cgColor
        }
    }

    // MARK: - Actions

    @objc private func handlePlayPause() {
        togglePlayPause()
    }

    @objc private func handleSkipBack() {
        skip(by: -Self.skipInterval)
    }

    @objc private func handleSkipForward() {
        skip(by: Self.skipInterval)
    }

    @objc private func handleSpeedCycle() {
        cyclePlaybackRate()
    }

    @objc private func handleSliderChanged() {
        guard currentAudioURL != nil else { return }
        if isScrubbing {
            currentTimeSeconds = clampedSeekTarget(scrubSlider.doubleValue)
            updateTimeLabel()
            notifyPlaybackProgress()
        } else {
            // Keyboard or accessibility adjustments arrive outside mouseDown tracking.
            let wasPlaying = isPlaying
            seek(to: scrubSlider.doubleValue, autoPlay: wasPlaying)
        }
    }

    // MARK: - Player Lifecycle

    @discardableResult
    private func ensurePlayer() -> AVPlayer? {
        if let existing = player {
            if existing.currentItem != nil && existing.currentItem?.status != .failed {
                return existing
            }
            releasePlayer()
        }
        guard let audioURL = currentAudioURL else { return nil }
        let asset = currentAsset ?? AVURLAsset(url: audioURL)
        currentAsset = asset
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .pause
        player = newPlayer
        attachObservers(to: newPlayer, item: item)
        return newPlayer
    }

    private func startPlayback() {
        guard !isPlaybackDisabled,
              let player = ensurePlayer(),
              player.currentItem?.status != .failed else { return }
        player.playImmediately(atRate: playbackRate)
        isPlaying = true
        updatePlayPauseAppearance()
        notifyPlaybackProgress()
    }

    private func notifyPlaybackProgress() {
        onPlaybackProgress?(currentTimeSeconds, durationSeconds, isPlaying)
    }

    private func attachObservers(to player: AVPlayer, item: AVPlayerItem) {
        let interval = CMTime(seconds: 0.05, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self, !self.isScrubbing, !self.isSeeking else { return }
            let seconds = time.seconds
            if seconds.isFinite && seconds >= 0 {
                self.currentTimeSeconds = seconds
                self.updateTimelineUI()
                self.notifyPlaybackProgress()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, !self.isScrubbing else { return }
            self.seekGeneration += 1
            self.isSeeking = false
            self.isPlaying = false
            self.currentTimeSeconds = 0
            self.player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            self.updatePlayPauseAppearance()
            self.updateTimelineUI()
            self.notifyPlaybackProgress()
        }

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            guard observedItem.status == .failed else { return }
            let message = observedItem.error?.localizedDescription ?? L10n.tr("audio.error.unable_to_play")
            Task { @MainActor [weak self] in
                guard let self = self, self.player?.currentItem === observedItem else { return }
                self.isPlaying = false
                self.updatePlayPauseAppearance()
                self.onPlaybackError?(message)
            }
        }
    }

    private func releasePlayer() {
        if let token = timeObserverToken, let player = player {
            player.removeTimeObserver(token)
        }
        timeObserverToken = nil

        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        endObserver = nil

        statusObservation?.invalidate()
        statusObservation = nil

        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }

    private func teardownPlayer() {
        durationLoadTask?.cancel()
        durationLoadTask = nil
        currentAsset = nil
        loadGeneration += 1
        seekGeneration += 1
        isSeeking = false
        releasePlayer()
    }

    // MARK: - UI Sync

    private func clampedSeekTarget(_ seconds: TimeInterval) -> TimeInterval {
        let nonNegative = seconds.isFinite ? max(0, seconds) : 0
        if durationSeconds > 0 {
            return min(nonNegative, durationSeconds)
        }
        return min(nonNegative, 86400 * 365)
    }

    func refreshLocalization() {
        playPauseButton.setAccessibilityLabel(L10n.tr("audio.play_or_pause"))
        updatePlayPauseAppearance()
        let backTip = L10n.tr("audio.back_15s")
        skipBackButton.toolTip = backTip
        skipBackButton.setAccessibilityLabel(backTip)
        let fwdTip = L10n.tr("audio.forward_15s")
        skipForwardButton.toolTip = fwdTip
        skipForwardButton.setAccessibilityLabel(fwdTip)
        scrubSlider.setAccessibilityLabel(L10n.tr("audio.playback_position"))
        speedButton.toolTip = L10n.tr("audio.speed")
        speedButton.setAccessibilityLabel(L10n.tr("audio.playback_speed"))
    }

    private func updatePlayPauseAppearance() {
        let symbolName = isPlaying ? "pause.fill" : "play.fill"
        let desc = isPlaying ? L10n.tr("common.pause") : L10n.tr("audio.play")
        let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
        playPauseButton.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: desc)?
            .withSymbolConfiguration(config)
        playPauseButton.toolTip = desc
    }

    private func updateSpeedTitle() {
        speedButton.title = Self.formatRate(playbackRate)
    }

    private func updateControlsEnabled() {
        let canControl = currentAudioURL != nil && !isPlaybackDisabled
        playPauseButton.isEnabled = canControl
        skipBackButton.isEnabled = canControl
        skipForwardButton.isEnabled = canControl
        scrubSlider.isEnabled = canControl
        speedButton.isEnabled = canControl
        alphaValue = isPlaybackDisabled ? 0.55 : 1.0
    }

    private func updateTimelineUI() {
        scrubSlider.maxValue = durationSeconds > 0 ? durationSeconds : 1
        if !isScrubbing {
            scrubSlider.doubleValue = durationSeconds > 0 ? min(currentTimeSeconds, durationSeconds) : 0
        }
        updateTimeLabel()
    }

    private func updateTimeLabel() {
        let showHours = durationSeconds >= 3600 || currentTimeSeconds >= 3600
        let elapsed = Self.formatTime(currentTimeSeconds, forceHours: showHours)
        let total = Self.formatTime(durationSeconds, forceHours: showHours)
        let formatted = "\(elapsed) / \(total)"
        if timeLabel.stringValue != formatted {
            timeLabel.stringValue = formatted
        }
    }
}

/// Editable `NSTextView` that triggers audio seeking when the user ⌘-clicks a `[MM:SS]` / `[H:MM:SS]` timestamp.
class TimestampAwareNotesTextView: NSTextView {
    var onTimestampSeek: ((TimeInterval) -> Void)?

    private var hoverTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            let viewPoint = convert(event.locationInWindow, from: nil)
            if let seconds = timestampAt(viewPoint: viewPoint) {
                onTimestampSeek?(seconds)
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
        if event.modifierFlags.contains(.command),
           timestampAt(viewPoint: convert(event.locationInWindow, from: nil)) != nil {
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
        if event.modifierFlags.contains(.command), timestampAt(viewPoint: viewPoint) != nil {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.iBeam.set()
        }
    }

    func timestampAt(viewPoint point: NSPoint) -> TimeInterval? {
        guard let layoutManager = layoutManager,
              let textContainer = textContainer,
              !string.isEmpty else {
            return nil
        }

        let containerPoint = NSPoint(
            x: point.x - textContainerOrigin.x,
            y: point.y - textContainerOrigin.y
        )
        let glyphCount = layoutManager.numberOfGlyphs
        guard glyphCount > 0 else { return nil }

        let glyphIndex = layoutManager.glyphIndex(for: containerPoint, in: textContainer)
        guard glyphIndex < glyphCount else { return nil }

        let glyphRect = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyphIndex, length: 1),
            in: textContainer
        )
        guard glyphRect.insetBy(dx: -2, dy: -2).contains(containerPoint) else {
            return nil
        }

        let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
        return MarkdownSummaryRenderer.timestampToken(at: charIndex, in: string)
    }
}
