import AppKit
import CoreGraphics
import Foundation

// MARK: - Permission Environment & Logic

struct ScreenRecordingPermissionEnvironment {
    var isGranted: () -> Bool
    var requestAccess: () -> Bool
    var openSystemSettings: () -> Void

    static let live = ScreenRecordingPermissionEnvironment(
        isGranted: { CGPreflightScreenCaptureAccess() },
        requestAccess: { CGRequestScreenCaptureAccess() },
        openSystemSettings: {
            guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
                return
            }
            NSWorkspace.shared.open(url)
        }
    )
}

enum SetupGuideMode: Equatable {
    case firstRunWelcome
    case recordingPermissionRequired(startRecordingAfterGrant: Bool)
}

enum SetupGuideStep: Equatable {
    case permission
    case notesFolder(permissionConfirmed: Bool)
}

enum SetupGuideResult: Equatable {
    case completedFirstRun(notesFolderPath: String)
    case chooseCustomNotesFolder
    case permissionGranted(shouldStartRecording: Bool)
    case dismissed
}

enum SetupGuideLogic {
    static let testEnvironmentKeys: [String] = [
        "LECTURE_NOTES_TEST_SHORTCUT",
        "LECTURE_NOTES_TEST_PAUSE",
        "LECTURE_NOTES_TEST_SEARCH",
        "LECTURE_NOTES_TEST_SUMMARY",
        "LECTURE_NOTES_TEST_SELECT_LECTURE",
        "LECTURE_NOTES_TEST_PANE_MODE",
        "LECTURE_NOTES_TEST_MAKE_NOTE",
    ]

    static func shouldSuppressFirstRun(environment: [String: String]) -> Bool {
        #if WONDERNOTES_RELEASE
        return false
        #else
        if environment["LECTURE_NOTES_AUTOSTART"] == "1" {
            return true
        }
        return testEnvironmentKeys.contains { environment[$0] != nil }
        #endif
    }

    static func initialStep(for mode: SetupGuideMode, permissionGranted: Bool) -> SetupGuideStep {
        switch mode {
        case .firstRunWelcome:
            return permissionGranted ? .notesFolder(permissionConfirmed: true) : .permission
        case .recordingPermissionRequired:
            return .permission
        }
    }

    static func permissionBadgeText(granted: Bool) -> String {
        granted ? L10n.tr("permission.badge.allowed") : L10n.tr("setup.permission_needed")
    }

    static func primaryPermissionButtonTitle(granted: Bool) -> String {
        granted ? L10n.tr("common.continue") : L10n.tr("setup.allow_open_settings")
    }

    static func preferredCloudFolder(from detected: [DetectedCloudFolder]) -> DetectedCloudFolder? {
        detected.first(where: { $0.provider == .googleDrive })
            ?? detected.first(where: { $0.provider == .iCloudDrive })
    }
}

// MARK: - Local Themed Views

private func setupGuideResolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
    var resolved = color.cgColor
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.cgColor
    }
    return resolved
}

private final class SetupGuideSurfaceView: NSView {
    private let fillColor: NSColor
    private let borderColor: NSColor?

    init(fillColor: NSColor, borderColor: NSColor? = nil, cornerRadius: CGFloat = 10) {
        self.fillColor = fillColor
        self.borderColor = borderColor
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

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColors() {
        layer?.backgroundColor = setupGuideResolvedCGColor(fillColor, for: self)
        if let borderColor {
            layer?.borderColor = setupGuideResolvedCGColor(borderColor, for: self)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

private final class SetupGuideBadgeView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var bgColorToken: NSColor
    private var fgColorToken: NSColor
    private var borderColorToken: NSColor?

    init(text: String, background: NSColor, foreground: NSColor, border: NSColor? = nil) {
        self.bgColorToken = background
        self.fgColorToken = foreground
        self.borderColorToken = border
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous

        label.stringValue = text
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, background: NSColor, foreground: NSColor, border: NSColor? = nil) {
        label.stringValue = text
        bgColorToken = background
        fgColorToken = foreground
        borderColorToken = border
        updateColors()
    }

    private func updateColors() {
        layer?.backgroundColor = setupGuideResolvedCGColor(bgColorToken, for: self)
        if let border = borderColorToken {
            layer?.borderWidth = 0.75
            layer?.borderColor = setupGuideResolvedCGColor(border, for: self)
        } else {
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }
        var fg = fgColorToken
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fg = fgColorToken.usingColorSpace(.sRGB) ?? fgColorToken
        }
        label.textColor = fg
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

// MARK: - Sheet Controller

final class SetupGuideSheetController: NSWindowController {
    let mode: SetupGuideMode
    private let permissionEnv: ScreenRecordingPermissionEnvironment
    private let defaultNotesFolderPath: String
    private let detectedCloudFolder: DetectedCloudFolder?
    private let onComplete: (SetupGuideResult) -> Void

    private(set) var currentStep: SetupGuideStep
    private(set) var isPermissionGranted: Bool

    private var didComplete = false
    private var appActivationObserver: NSObjectProtocol?
    private var languageChangeObserver: NSObjectProtocol?
    private var lastFeedbackMessage: String?
    private var contentContainer = NSView()
    private var contentWidthConstraint: NSLayoutConstraint?
    private var permissionBadge: SetupGuideBadgeView?
    private var statusFeedbackLabel: NSTextField?

    init(
        mode: SetupGuideMode,
        permissionEnv: ScreenRecordingPermissionEnvironment = .live,
        defaultNotesFolderPath: String = NotesDestination.defaultFolderPath,
        detectedCloudFolder: DetectedCloudFolder? = SetupGuideLogic.preferredCloudFolder(
            from: NotesDestination.detectedCloudFolders()
        ),
        onComplete: @escaping (SetupGuideResult) -> Void
    ) {
        self.mode = mode
        self.permissionEnv = permissionEnv
        self.defaultNotesFolderPath = defaultNotesFolderPath
        self.detectedCloudFolder = detectedCloudFolder
        self.onComplete = onComplete

        let granted = permissionEnv.isGranted()
        self.isPermissionGranted = granted
        self.currentStep = SetupGuideLogic.initialStep(for: mode, permissionGranted: granted)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 390),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.tr("setup.window.title")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = MainWindowTheme.bgCanvas

        super.init(window: window)

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = contentContainer
        let widthConstraint = contentContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 520)
        widthConstraint.isActive = true
        contentWidthConstraint = widthConstraint
        renderCurrentStep(feedbackMessage: nil)

        appActivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleAppDidBecomeActive()
        }
        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalization()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observer = appActivationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refreshLocalization() {
        window?.title = L10n.tr("setup.window.title")
        renderCurrentStep(feedbackMessage: lastFeedbackMessage)
    }

    // MARK: - Actions & Testable Entry Points

    func triggerAllowAndOpenSettings() {
        if !permissionEnv.requestAccess() {
            permissionEnv.openSystemSettings()
        }
        refreshPermissionStatus(userInitiated: false)
    }

    func triggerCheckAgain() {
        refreshPermissionStatus(userInitiated: true)
    }

    func triggerSkipOrCancel() {
        switch currentStep {
        case .permission:
            switch mode {
            case .firstRunWelcome:
                currentStep = .notesFolder(permissionConfirmed: isPermissionGranted)
                renderCurrentStep(feedbackMessage: nil)
            case .recordingPermissionRequired:
                finish(with: .dismissed)
            }
        case .notesFolder:
            finish(with: .dismissed)
        }
    }

    func triggerChooseDefaultFolder() {
        finish(with: .completedFirstRun(notesFolderPath: defaultNotesFolderPath))
    }

    func triggerChooseCloudFolder() {
        guard let cloud = detectedCloudFolder else { return }
        let path = NotesDestination.suggestedNotesFolder(in: cloud.url).path
        finish(with: .completedFirstRun(notesFolderPath: path))
    }

    func triggerChooseCustomFolder() {
        finish(with: .chooseCustomNotesFolder)
    }

    func handleAppDidBecomeActiveForTesting() {
        handleAppDidBecomeActive()
    }

    private func handleAppDidBecomeActive() {
        guard !didComplete, case .permission = currentStep else { return }
        refreshPermissionStatus(userInitiated: false)
    }

    private func refreshPermissionStatus(userInitiated: Bool) {
        guard !didComplete else { return }
        let granted = permissionEnv.isGranted()
        isPermissionGranted = granted

        if granted {
            switch mode {
            case .firstRunWelcome:
                currentStep = .notesFolder(permissionConfirmed: true)
                renderCurrentStep(feedbackMessage: nil)
            case .recordingPermissionRequired(let shouldStart):
                if shouldStart {
                    finish(with: .permissionGranted(shouldStartRecording: true))
                } else {
                    renderCurrentStep(feedbackMessage: nil)
                }
            }
            return
        }

        updateBadge(for: permissionBadge, granted: false)
        if userInitiated {
            let msg = L10n.tr("setup.permission.not_enabled_feedback")
            lastFeedbackMessage = msg
            statusFeedbackLabel?.stringValue = msg
            statusFeedbackLabel?.isHidden = false
        }
    }

    private func finish(with result: SetupGuideResult) {
        guard !didComplete else { return }
        didComplete = true
        if let sheet = window {
            if let parent = sheet.sheetParent {
                parent.endSheet(sheet)
            } else {
                sheet.orderOut(nil)
            }
        }
        onComplete(result)
    }

    // MARK: - Objective-C Action Wiring

    @objc private func handleAllowAndOpenSettingsClick() {
        triggerAllowAndOpenSettings()
    }

    @objc private func handleCheckAgainClick() {
        triggerCheckAgain()
    }

    @objc private func handleSkipOrCancelClick() {
        triggerSkipOrCancel()
    }

    @objc private func handleOpenSettingsOnlyClick() {
        permissionEnv.openSystemSettings()
    }

    @objc private func handleDoneClick() {
        finish(with: .dismissed)
    }

    @objc private func handleUseDefaultFolderClick() {
        triggerChooseDefaultFolder()
    }

    @objc private func handleUseCloudFolderClick() {
        triggerChooseCloudFolder()
    }

    @objc private func handleChooseCustomFolderClick() {
        triggerChooseCustomFolder()
    }

    // MARK: - Rendering

    private func renderCurrentStep(feedbackMessage: String?) {
        lastFeedbackMessage = feedbackMessage
        contentContainer.subviews.forEach { $0.removeFromSuperview() }
        permissionBadge = nil
        statusFeedbackLabel = nil

        let rootStack = NSStackView()
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 14
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(rootStack)

        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 26),
            rootStack.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -26),
            rootStack.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 24),
            rootStack.bottomAnchor.constraint(lessThanOrEqualTo: contentContainer.bottomAnchor, constant: -22),
        ])

        switch currentStep {
        case .permission:
            buildPermissionStep(into: rootStack, feedbackMessage: feedbackMessage)
        case .notesFolder(let permissionConfirmed):
            buildNotesFolderStep(into: rootStack, permissionConfirmed: permissionConfirmed)
        }

        if let window {
            let fitting = contentContainer.fittingSize
            let targetWidth = max(520, ceil(fitting.width))
            let targetHeight = max(390, ceil(fitting.height))
            window.setContentSize(NSSize(width: targetWidth, height: targetHeight))
            window.layoutIfNeeded()
        }
    }

    private func buildPermissionStep(into rootStack: NSStackView, feedbackMessage: String?) {
        let isWelcome: Bool
        let startsRecordingOnGrant: Bool
        switch mode {
        case .firstRunWelcome:
            isWelcome = true
            startsRecordingOnGrant = false
        case .recordingPermissionRequired(let shouldStart):
            isWelcome = false
            startsRecordingOnGrant = shouldStart
        }

        let showAlreadyGrantedState = isPermissionGranted && !isWelcome && !startsRecordingOnGrant

        // Top header row
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .firstBaseline
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        let headerTitle = NSTextField(labelWithString: isWelcome ? L10n.tr("setup.welcome") : L10n.tr("setup.allow_mac_audio"))
        headerTitle.font = .systemFont(ofSize: 18, weight: .semibold)
        headerTitle.textColor = .labelColor
        headerRow.addArrangedSubview(headerTitle)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerRow.addArrangedSubview(spacer)

        if isWelcome {
            let stepLabel = NSTextField(labelWithString: L10n.tr("setup.step_1_of_2"))
            stepLabel.font = .systemFont(ofSize: 12, weight: .medium)
            stepLabel.textColor = .secondaryLabelColor
            headerRow.addArrangedSubview(stepLabel)
        }

        rootStack.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        // Subheading + badge row
        let statusRow = NSStackView()
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.spacing = 10
        statusRow.translatesAutoresizingMaskIntoConstraints = false

        let subTitle: NSTextField
        if isWelcome {
            subTitle = NSTextField(labelWithString: L10n.tr("setup.allow_mac_audio"))
            subTitle.font = .systemFont(ofSize: 14, weight: .semibold)
            subTitle.textColor = .labelColor
        } else {
            subTitle = NSTextField(
                labelWithString: showAlreadyGrantedState ? L10n.tr("setup.mac_audio_ready") : L10n.tr("setup.permission_required_before_recording")
            )
            subTitle.font = .systemFont(ofSize: 13.5, weight: .medium)
            subTitle.textColor = .secondaryLabelColor
        }
        subTitle.lineBreakMode = .byTruncatingTail
        subTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusRow.addArrangedSubview(subTitle)

        let badge = makePermissionBadge(granted: isPermissionGranted)
        permissionBadge = badge
        statusRow.addArrangedSubview(badge)
        rootStack.addArrangedSubview(statusRow)
        statusRow.widthAnchor.constraint(lessThanOrEqualTo: rootStack.widthAnchor).isActive = true

        // Plain-language explanation
        let bodyCopy = showAlreadyGrantedState
            ? L10n.tr("setup.permission.body_granted")
            : L10n.tr("setup.permission.body_needed")
        let bodyLabel = makeWrappingLabel(bodyCopy, fontSize: 12.5, color: .secondaryLabelColor)
        rootStack.addArrangedSubview(bodyLabel)
        bodyLabel.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        if !showAlreadyGrantedState {
            // Steps card
            let card = SetupGuideSurfaceView(
                fillColor: MainWindowTheme.bgDrawer,
                borderColor: MainWindowTheme.borderSubtle,
                cornerRadius: 10
            )
            let stepsStack = NSStackView()
            stepsStack.orientation = .vertical
            stepsStack.alignment = .leading
            stepsStack.spacing = 9
            stepsStack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(stepsStack)

            NSLayoutConstraint.activate([
                stepsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                stepsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                stepsStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                stepsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            ])

            let steps: [String] = [
                L10n.tr("setup.permission.step1"),
                L10n.tr("setup.permission.step2"),
                L10n.tr("setup.permission.step3"),
            ]
            for step in steps {
                let rowLabel = makeWrappingLabel(step, fontSize: 12.5, color: .labelColor)
                stepsStack.addArrangedSubview(rowLabel)
                rowLabel.widthAnchor.constraint(equalTo: stepsStack.widthAnchor).isActive = true
            }

            rootStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

            // Secondary tip
            let tipText = isWelcome
                ? L10n.tr("setup.permission.tip_welcome")
                : L10n.tr("setup.permission.tip_update")
            let tipLabel = makeWrappingLabel(tipText, fontSize: 11.5, color: .tertiaryLabelColor)
            rootStack.addArrangedSubview(tipLabel)
            tipLabel.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

            // Transient inline feedback
            let feedback = makeWrappingLabel(feedbackMessage ?? "", fontSize: 11.5, color: MainWindowTheme.stateWarning)
            feedback.isHidden = (feedbackMessage ?? "").isEmpty
            statusFeedbackLabel = feedback
            rootStack.addArrangedSubview(feedback)
            feedback.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
        }

        // Bottom button bar
        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 8
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        if showAlreadyGrantedState {
            let spacer = NSView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
            buttonRow.addArrangedSubview(spacer)

            let openBtn = makeButton(title: L10n.tr("settings.general.open_system_settings"), action: #selector(handleOpenSettingsOnlyClick))
            buttonRow.addArrangedSubview(openBtn)

            let doneBtn = makeButton(title: L10n.tr("common.done"), action: #selector(handleDoneClick), isPrimary: true)
            buttonRow.addArrangedSubview(doneBtn)
        } else {
            let skipBtn = makeButton(
                title: isWelcome ? L10n.tr("setup.skip_for_now") : L10n.tr("setup.not_now"),
                action: #selector(handleSkipOrCancelClick)
            )
            buttonRow.addArrangedSubview(skipBtn)

            let spacer = NSView()
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
            buttonRow.addArrangedSubview(spacer)

            let checkBtn = makeButton(title: L10n.tr("setup.check_again"), action: #selector(handleCheckAgainClick))
            buttonRow.addArrangedSubview(checkBtn)

            let primaryBtn = makeButton(
                title: SetupGuideLogic.primaryPermissionButtonTitle(granted: isPermissionGranted),
                action: #selector(handleAllowAndOpenSettingsClick),
                isPrimary: true
            )
            buttonRow.addArrangedSubview(primaryBtn)
        }

        if let lastView = rootStack.arrangedSubviews.last {
            rootStack.setCustomSpacing(18, after: lastView)
        }
        rootStack.addArrangedSubview(buttonRow)
        buttonRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    private func buildNotesFolderStep(into rootStack: NSStackView, permissionConfirmed: Bool) {
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .firstBaseline
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        let headerTitle = NSTextField(labelWithString: L10n.tr("setup.welcome"))
        headerTitle.font = .systemFont(ofSize: 18, weight: .semibold)
        headerTitle.textColor = .labelColor
        headerRow.addArrangedSubview(headerTitle)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerRow.addArrangedSubview(spacer)

        let stepLabel = NSTextField(labelWithString: L10n.tr("setup.step_2_of_2"))
        stepLabel.font = .systemFont(ofSize: 12, weight: .medium)
        stepLabel.textColor = .secondaryLabelColor
        headerRow.addArrangedSubview(stepLabel)

        rootStack.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        if permissionConfirmed {
            let confirmBadge = SetupGuideBadgeView(
                text: L10n.tr("setup.mac_audio_ready_check"),
                background: MainWindowTheme.stateSaved.withAlphaComponent(0.14),
                foreground: MainWindowTheme.stateSaved,
                border: MainWindowTheme.stateSaved.withAlphaComponent(0.32)
            )
            rootStack.addArrangedSubview(confirmBadge)
        }

        let heading = NSTextField(labelWithString: L10n.tr("setup.folder.heading"))
        heading.font = .systemFont(ofSize: 14.5, weight: .semibold)
        heading.textColor = .labelColor
        rootStack.addArrangedSubview(heading)

        let subtitle = makeWrappingLabel(
            L10n.tr("setup.folder.subtitle"),
            fontSize: 12.5,
            color: .secondaryLabelColor
        )
        rootStack.addArrangedSubview(subtitle)
        subtitle.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true

        // Folder choice buttons card
        let card = SetupGuideSurfaceView(
            fillColor: MainWindowTheme.bgDrawer,
            borderColor: MainWindowTheme.borderSubtle,
            cornerRadius: 10
        )
        let choicesStack = NSStackView()
        choicesStack.orientation = .vertical
        choicesStack.alignment = .leading
        choicesStack.spacing = 10
        choicesStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(choicesStack)

        NSLayoutConstraint.activate([
            choicesStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            choicesStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            choicesStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            choicesStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
        ])

        let defaultBtn = makeButton(
            title: L10n.tr("setup.folder.use_default"),
            action: #selector(handleUseDefaultFolderClick),
            isPrimary: true
        )
        choicesStack.addArrangedSubview(defaultBtn)
        defaultBtn.widthAnchor.constraint(equalTo: choicesStack.widthAnchor).isActive = true

        if let cloud = detectedCloudFolder {
            let cloudBtn = makeButton(
                title: L10n.tr("setup.folder.use_cloud", cloud.provider.displayName),
                action: #selector(handleUseCloudFolderClick)
            )
            choicesStack.addArrangedSubview(cloudBtn)
            cloudBtn.widthAnchor.constraint(equalTo: choicesStack.widthAnchor).isActive = true
        }

        let customBtn = makeButton(
            title: L10n.tr("setup.folder.choose_another"),
            action: #selector(handleChooseCustomFolderClick)
        )
        choicesStack.addArrangedSubview(customBtn)
        customBtn.widthAnchor.constraint(equalTo: choicesStack.widthAnchor).isActive = true

        rootStack.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: rootStack.widthAnchor).isActive = true
    }

    private func makePermissionBadge(granted: Bool) -> SetupGuideBadgeView {
        let badge = SetupGuideBadgeView(text: "", background: .clear, foreground: .labelColor)
        updateBadge(for: badge, granted: granted)
        return badge
    }

    private func updateBadge(for badge: SetupGuideBadgeView?, granted: Bool) {
        guard let badge else { return }
        if granted {
            badge.update(
                text: SetupGuideLogic.permissionBadgeText(granted: true),
                background: MainWindowTheme.stateSaved.withAlphaComponent(0.14),
                foreground: MainWindowTheme.stateSaved,
                border: MainWindowTheme.stateSaved.withAlphaComponent(0.32)
            )
        } else {
            badge.update(
                text: SetupGuideLogic.permissionBadgeText(granted: false),
                background: MainWindowTheme.stateWarning.withAlphaComponent(0.14),
                foreground: MainWindowTheme.stateWarning,
                border: MainWindowTheme.stateWarning.withAlphaComponent(0.32)
            )
        }
    }

    private func makeWrappingLabel(_ text: String, fontSize: CGFloat, color: NSColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: fontSize, weight: .regular)
        label.textColor = color
        label.maximumNumberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private func makeButton(title: String, action: Selector, isPrimary: Bool = false) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .regular
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        if isPrimary {
            button.keyEquivalent = "\r"
        }
        return button
    }
}
