import AppKit
import Carbon
import CoreGraphics
import Foundation

// MARK: - Public API

enum SettingsSection: String, CaseIterable {
    case general
    case recording
    case notesStorage
    case editingToolbar
    case markdownGuide
    case shortcuts
    case engines

    var title: String {
        switch self {
        case .general: return L10n.tr("settings.section.general")
        case .recording: return L10n.tr("settings.section.recording")
        case .notesStorage: return L10n.tr("settings.section.notes_storage")
        case .editingToolbar: return L10n.tr("settings.section.editing_toolbar")
        case .markdownGuide: return L10n.tr("settings.section.markdown_guide")
        case .shortcuts: return L10n.tr("settings.section.shortcuts")
        case .engines: return L10n.tr("settings.section.engines")
        }
    }

    var sfSymbolName: String {
        switch self {
        case .general: return "gearshape"
        case .recording: return "waveform"
        case .notesStorage: return "folder"
        case .editingToolbar: return "slider.horizontal.3"
        case .markdownGuide: return "doc.richtext"
        case .shortcuts: return "command"
        case .engines: return "cpu"
        }
    }

    fileprivate var headerTitle: String {
        switch self {
        case .general: return L10n.tr("settings.header.general")
        case .recording: return L10n.tr("settings.header.recording")
        case .notesStorage: return L10n.tr("settings.header.notes_storage")
        case .editingToolbar: return L10n.tr("settings.header.editing_toolbar")
        case .markdownGuide: return L10n.tr("settings.header.markdown_guide")
        case .shortcuts: return L10n.tr("settings.header.shortcuts")
        case .engines: return L10n.tr("settings.header.engines")
        }
    }

    fileprivate var headerSubtitle: String {
        switch self {
        case .general: return L10n.tr("settings.subtitle.general")
        case .recording: return L10n.tr("settings.subtitle.recording")
        case .notesStorage: return L10n.tr("settings.subtitle.notes_storage")
        case .editingToolbar: return L10n.tr("settings.subtitle.editing_toolbar")
        case .markdownGuide: return L10n.tr("settings.subtitle.markdown_guide")
        case .shortcuts: return L10n.tr("settings.subtitle.shortcuts")
        case .engines: return L10n.tr("settings.subtitle.engines")
        }
    }
}

struct SettingsSearchItem: Equatable {
    let section: SettingsSection
    let title: String
    let subtitle: String
    let keywords: [String]

    func matches(_ query: String) -> Bool {
        SettingsSearchIndex.matches(query: query, fields: [section.title, section.headerTitle, title, subtitle] + keywords)
    }
}

enum SettingsSearchIndex {
    static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func matches(query: String, fields: [String]) -> Bool {
        let tokens = normalized(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return true }
        let haystack = fields.joined(separator: " ").lowercased()
        return tokens.allSatisfy { haystack.contains($0) }
    }

    static func catalog() -> [SettingsSearchItem] {
        var items: [SettingsSearchItem] = [
            .init(section: .general, title: L10n.tr("settings.general.app_language.title"), subtitle: L10n.tr("settings.general.app_language.subtitle"), keywords: ["language", "app language", "interface", "ui", "locale", "localization", "語言", "语言", "言語", "언어", "idioma", "langue"]),
            .init(section: .general, title: L10n.tr("settings.general.appearance.title"), subtitle: L10n.tr("settings.general.appearance.subtitle"), keywords: ["appearance", "theme", "dark mode", "light mode"]),
            .init(section: .general, title: L10n.tr("settings.general.launch_at_login.title"), subtitle: L10n.tr("settings.general.launch_at_login.subtitle"), keywords: ["startup", "login"]),
            .init(section: .general, title: L10n.tr("settings.general.floating_pill.title"), subtitle: L10n.tr("settings.general.floating_pill.subtitle"), keywords: ["hud", "pill"]),
            .init(section: .general, title: L10n.tr("settings.general.notify_silence.title"), subtitle: L10n.tr("settings.general.notify_silence.subtitle"), keywords: ["notify", "silence"]),
            .init(section: .general, title: L10n.tr("settings.general.notify_saved.title"), subtitle: L10n.tr("settings.general.notify_saved.subtitle"), keywords: ["notify", "saved"]),
            .init(section: .general, title: L10n.tr("settings.general.screen_permission.title"), subtitle: L10n.tr("settings.general.screen_permission.subtitle"), keywords: ["permission", "privacy", "tcc", "audio", "recording", "allow", "setup"]),
            .init(section: .recording, title: L10n.tr("settings.recording.default_language.title"), subtitle: L10n.tr("settings.recording.default_language.subtitle"), keywords: ["locale", "cantonese", "english", "transcription", "language"]),
            .init(section: .recording, title: L10n.tr("settings.recording.live_transcript.title"), subtitle: L10n.tr("settings.recording.live_transcript.subtitle"), keywords: ["captions", "live"]),
            .init(section: .recording, title: L10n.tr("settings.recording.chunk_interval.title"), subtitle: L10n.tr("settings.recording.chunk_interval.subtitle"), keywords: ["captions"]),
            .init(section: .recording, title: L10n.tr("settings.recording.silence_alert.title"), subtitle: L10n.tr("settings.recording.silence_alert.subtitle"), keywords: ["quiet", "volume"]),
            .init(section: .recording, title: L10n.tr("settings.recording.silence_threshold.title"), subtitle: L10n.tr("settings.recording.silence_threshold.subtitle"), keywords: ["quiet"]),
            .init(section: .recording, title: L10n.tr("settings.recording.summary_default.title"), subtitle: L10n.tr("settings.recording.summary_default.subtitle"), keywords: ["summary", "inspector"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.folder.title"), subtitle: L10n.tr("settings.notes.folder.search_subtitle"), keywords: ["folder", "markdown", "icloud", "google drive", "dropbox"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.obsidian_vault.title"), subtitle: L10n.tr("settings.notes.obsidian_vault.search_subtitle"), keywords: ["obsidian", "vault"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.default_template.title"), subtitle: L10n.tr("settings.notes.default_template.subtitle"), keywords: ["template", "summary"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.custom_templates.title"), subtitle: L10n.tr("settings.notes.custom_templates.subtitle"), keywords: ["template"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.saved_audio.title"), subtitle: L10n.tr("settings.notes.saved_audio.search_subtitle"), keywords: ["recordings", "disk", "trash"]),
            .init(section: .notesStorage, title: L10n.tr("settings.notes.cleanup_policy.title"), subtitle: L10n.tr("settings.notes.cleanup_policy.search_subtitle"), keywords: ["trash", "delete"]),
            .init(section: .notesStorage, title: L10n.tr("settings.section.editing_toolbar"), subtitle: L10n.tr("settings.notes.editing_toolbar.subtitle"), keywords: ["markdown", "format"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.position.title"), subtitle: L10n.tr("settings.toolbar.position.search_subtitle"), keywords: ["top bar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.floating_on_selection.title"), subtitle: L10n.tr("settings.toolbar.floating_on_selection.subtitle"), keywords: ["selection"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.default_highlight.title"), subtitle: L10n.tr("settings.toolbar.default_highlight.subtitle"), keywords: ["highlight"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.group.undo_redo.title"), subtitle: L10n.tr("settings.toolbar.group.undo_redo.subtitle"), keywords: ["toolbar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.group.headings.title"), subtitle: L10n.tr("settings.toolbar.group.headings.subtitle"), keywords: ["toolbar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.group.inline.title"), subtitle: L10n.tr("settings.toolbar.group.inline.subtitle"), keywords: ["toolbar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.group.lists.title"), subtitle: L10n.tr("settings.toolbar.group.lists.subtitle"), keywords: ["toolbar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.group.blocks.title"), subtitle: L10n.tr("settings.toolbar.group.blocks.subtitle"), keywords: ["toolbar"]),
            .init(section: .editingToolbar, title: L10n.tr("settings.toolbar.reset.title"), subtitle: L10n.tr("settings.toolbar.reset.subtitle"), keywords: ["reset"]),
            .init(section: .markdownGuide, title: "Live Preview", subtitle: "Hides syntax markers off the active line and reveals them as soon as your cursor enters.", keywords: ["markdown"]),
            .init(section: .markdownGuide, title: "Source Mode", subtitle: "Shows all raw Markdown syntax while keeping colors and typography styled.", keywords: ["markdown"]),
            .init(section: .markdownGuide, title: "Slash Commands", subtitle: "Type / at line start or after a space to insert headings, callouts, tables, math, code, or timestamps.", keywords: ["markdown"]),
            .init(section: .markdownGuide, title: "Wikilink Autocomplete", subtitle: "Type [[ to search and link any existing lecture note in your library.", keywords: ["markdown", "wikilink"]),
            .init(section: .markdownGuide, title: "Callouts (13 Types)", subtitle: "Obsidian callout blocks.", keywords: ["markdown"]),
            .init(section: .markdownGuide, title: "Pipe Tables", subtitle: "Markdown tables with alignment.", keywords: ["markdown"]),
            .init(section: .markdownGuide, title: "Audio Timestamps", subtitle: "Clickable [MM:SS] timestamps in notes.", keywords: ["markdown", "seek"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.floating_scratchpad.title"), subtitle: L10n.tr("settings.shortcuts.floating_scratchpad.subtitle"), keywords: ["hotkey", "shortcut", "global"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.pause_resume.title"), subtitle: L10n.tr("settings.shortcuts.active_while_recording"), keywords: ["hotkey", "shortcut"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.stop_recording.title"), subtitle: L10n.tr("settings.shortcuts.active_while_recording"), keywords: ["hotkey", "shortcut"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.reset_defaults"), subtitle: L10n.tr("settings.shortcuts.reset_defaults.search_subtitle"), keywords: ["hotkey"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.in_app.search_title"), subtitle: L10n.tr("settings.shortcuts.in_app.search_subtitle"), keywords: ["keyboard"]),
            .init(section: .shortcuts, title: L10n.tr("settings.shortcuts.markdown.search_title"), subtitle: L10n.tr("settings.shortcuts.markdown.search_subtitle"), keywords: ["keyboard"]),
            .init(section: .engines, title: L10n.tr("settings.engines.active_local.search_title"), subtitle: L10n.tr("settings.engines.idle_subtitle"), keywords: ["llama", "server", "ram"]),
            .init(section: .engines, title: L10n.tr("settings.engines.stop_servers"), subtitle: L10n.tr("settings.engines.stop_servers.search_subtitle"), keywords: ["llama"]),
            .init(section: .engines, title: L10n.tr("settings.engines.stop_on_quit.title"), subtitle: L10n.tr("settings.engines.stop_on_quit.subtitle"), keywords: ["quit"]),
            .init(section: .engines, title: L10n.tr("settings.engines.idle_auto_stop.title"), subtitle: L10n.tr("settings.engines.idle_auto_stop.subtitle"), keywords: ["timeout"]),
            .init(section: .engines, title: L10n.tr("settings.engines.per_language.search_title"), subtitle: L10n.tr("settings.engines.per_language.search_subtitle"), keywords: ["asr", "model"]),
            .init(section: .engines, title: L10n.tr("settings.engines.manage_languages.search_title"), subtitle: L10n.tr("settings.engines.manage_languages.search_subtitle"), keywords: ["language"]),
            .init(section: .engines, title: L10n.tr("settings.engines.fast_live.title"), subtitle: L10n.tr("settings.engines.fast_live.subtitle"), keywords: ["live preview"]),
            .init(section: .engines, title: L10n.tr("settings.engines.fast_model.title"), subtitle: L10n.tr("settings.engines.fast_model.subtitle"), keywords: ["live preview"]),
            .init(section: .engines, title: L10n.tr("settings.engines.local_models.search_title"), subtitle: L10n.tr("settings.engines.local_models.search_subtitle"), keywords: ["download", "gguf", "whisper", "granite", "qwen"]),
            .init(section: .engines, title: L10n.tr("settings.engines.add_hf.search_title"), subtitle: L10n.tr("settings.engines.add_hf.search_subtitle"), keywords: ["huggingface", "hf"]),
            .init(section: .engines, title: L10n.tr("settings.engines.cloud_keys.search_title"), subtitle: L10n.tr("settings.engines.cloud_keys.search_subtitle"), keywords: ["api", "key", "byok", "cloud"]),
        ]

        for model in ASRModelCatalog.shared.models {
            items.append(
                SettingsSearchItem(
                    section: .engines,
                    title: model.name,
                    subtitle: model.summary,
                    keywords: [model.id, model.shortName, model.kind.rawValue, "model", "asr"]
                )
            )
        }
        for provider in CloudASRProvider.allCases {
            items.append(
                SettingsSearchItem(
                    section: .engines,
                    title: L10n.tr("settings.engines.cloud_key.search_title", provider.displayName),
                    subtitle: L10n.tr("settings.engines.cloud_key.search_subtitle", provider.displayName),
                    keywords: [provider.rawValue, "api", "key", "cloud"]
                )
            )
        }
        return items
    }

    static func results(for query: String) -> [SettingsSearchItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return catalog().filter { $0.matches(trimmed) }
    }
}

struct SettingsLanguageChoice: Equatable {
    let title: String
    let localeIdentifier: String
}

struct HotKeyConflictState: Equatable {
    var scratchpadConflict: Bool
    var pauseConflict: Bool
    var stopConflict: Bool
}

struct SettingsViewState: Equatable {
    var languages: [SettingsLanguageChoice]
    var allLanguages: [ASRLanguageSpec]
    var pinnedLanguageIDs: [String]
    var availableModels: [ASRModelSpec]
    var appleSupportedLocales: Set<String>
    var modelDownloadStates: [String: ModelDownloadProgress]
    var configuredCloudProviders: Set<CloudASRProvider>
    var templates: [NoteTemplate]
    var engineState: EnginePopoverState
    var storageStats: RecordingsStorageStats
    var hotKeyConflicts: HotKeyConflictState
    var isRecordingActive: Bool
}

struct SettingsActions {
    var onAppearanceChanged: (AppAppearance) -> Void
    var onFloatingPillDefaultChanged: (Bool) -> Void
    var onLanguageChanged: (String) -> Void
    var onModelChangedForLanguage: (String, String) -> Void
    var onPinnedLanguagesChanged: ([String]) -> Void
    var onStartModelDownload: (String) -> Void
    var onCancelModelDownload: (String) -> Void
    var onDeleteModel: (String) -> Void
    var onAddCustomModel: (ASRModelSpec) -> Void
    var onSaveCloudKey: (CloudASRProvider, String) -> Bool
    var onDeleteCloudKey: (CloudASRProvider) -> Void
    var onTestCloudProvider: (CloudASRProvider, String, String, String, @escaping (Bool, String) -> Void) -> Void
    var onTemplateChanged: (String) -> Void
    var onEditingToolbarPreferencesChanged: (EditingToolbarPreferences) -> Void
    var onOpenTemplatesFolder: () -> Void
    var onVaultPathChanged: (String) -> Void
    var onRecordingsChanged: () -> Void
    var onHotKeysChanged: () -> Void
    var onStopServers: () -> Void
    var onStopOnQuitChanged: (Bool) -> Void
    var onSettingsChanged: () -> Void
    var activeRecordingURLProvider: () -> URL?
}

// MARK: - Helpers & Styled Views

private func resolvedCGColor(_ color: NSColor, for view: NSView) -> CGColor {
    var resolved = color.cgColor
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.cgColor
    }
    return resolved
}

private final class SettingsThemedSurfaceView: NSView {
    var fillColorToken: NSColor? {
        didSet { updateColors() }
    }
    var borderColorToken: NSColor? {
        didSet { updateColors() }
    }
    var borderWidth: CGFloat = 0 {
        didSet { updateColors() }
    }
    var cornerRadius: CGFloat = 0 {
        didSet { layer?.cornerRadius = cornerRadius }
    }

    init(
        fill: NSColor? = nil,
        border: NSColor? = nil,
        borderWidth: CGFloat = 0,
        cornerRadius: CGFloat = 0
    ) {
        self.fillColorToken = fill
        self.borderColorToken = border
        self.borderWidth = borderWidth
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.masksToBounds = cornerRadius > 0
        translatesAutoresizingMaskIntoConstraints = false
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColors() {
        layer?.backgroundColor = fillColorToken.map { resolvedCGColor($0, for: self) } ?? NSColor.clear.cgColor
        if let border = borderColorToken, borderWidth > 0 {
            layer?.borderWidth = borderWidth
            layer?.borderColor = resolvedCGColor(border, for: self)
        } else {
            layer?.borderWidth = 0
            layer?.borderColor = nil
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
}

private final class SettingsHairlineView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        updateColor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColor() {
        layer?.backgroundColor = resolvedCGColor(MainWindowTheme.borderSubtle, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }
}

private final class SettingsStatusDotView: NSView {
    var dotColor: NSColor {
        didSet { updateColor() }
    }

    init(diameter: CGFloat = 8, color: NSColor) {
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
        fatalError("init(coder:) has not been implemented")
    }

    private func updateColor() {
        layer?.backgroundColor = resolvedCGColor(dotColor, for: self)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColor()
    }
}

private final class SettingsFlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class SettingsDragAreaView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
}

private final class SettingsSidebarButton: NSButton {
    let section: SettingsSection
    var isSelectedItem: Bool = false {
        didSet { updateAppearance() }
    }

    private var isHovered: Bool = false {
        didSet { updateAppearance() }
    }
    private var trackingArea: NSTrackingArea?

    init(section: SettingsSection) {
        self.section = section
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        alignment = .left
        imagePosition = .imageLeading
        imageHugsTitle = true
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    func refreshLocalization() {
        updateAppearance()
    }

    private func updateAppearance() {
        let bgToken: NSColor?
        if isSelectedItem {
            bgToken = MainWindowTheme.bgChipActive
        } else if isHovered {
            bgToken = MainWindowTheme.bgChip
        } else {
            bgToken = nil
        }
        layer?.backgroundColor = bgToken.map { resolvedCGColor($0, for: self) } ?? NSColor.clear.cgColor

        let fgToken: NSColor = isSelectedItem ? .labelColor : .secondaryLabelColor
        var resolvedFG = fgToken
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolvedFG = fgToken.usingColorSpace(.sRGB) ?? fgToken
        }

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: isSelectedItem ? .semibold : .medium)
        let img = NSImage(systemSymbolName: section.sfSymbolName, accessibilityDescription: section.title)?
            .withSymbolConfiguration(symbolConfig)
        img?.isTemplate = true
        image = img
        contentTintColor = resolvedFG

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: resolvedFG,
            .paragraphStyle: paragraph,
        ]
        attributedTitle = NSAttributedString(string: "  " + section.title, attributes: attrs)
    }
}

private final class SettingsSearchResultButton: NSButton {
    let item: SettingsSearchItem
    private var isHovered = false {
        didSet { updateAppearance() }
    }
    private var trackingArea: NSTrackingArea?

    init(item: SettingsSearchItem) {
        self.item = item
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        alignment = .left
        wantsLayer = true
        layer?.cornerRadius = 8
        translatesAutoresizingMaskIntoConstraints = false
        cell?.wraps = true
        cell?.lineBreakMode = .byWordWrapping
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    func refreshLocalization() {
        updateAppearance()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: max(48, super.intrinsicContentSize.height))
    }

    override func layout() {
        super.layout()
        cell?.wraps = true
        cell?.lineBreakMode = .byWordWrapping
    }

    private func updateAppearance() {
        layer?.backgroundColor = isHovered
            ? resolvedCGColor(MainWindowTheme.bgChip, for: self)
            : NSColor.clear.cgColor

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.labelColor,
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let text = NSMutableAttributedString(string: item.title, attributes: titleAttrs)
        text.append(NSAttributedString(string: "\n\(item.section.title)  ·  \(item.subtitle)", attributes: subtitleAttrs))
        attributedTitle = text
        alignment = .left
    }
}

private final class SettingsBadgeView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var bgColorToken: NSColor
    private var fgColorToken: NSColor
    private var borderColorToken: NSColor?

    init(text: String, background: NSColor, foreground: NSColor, border: NSColor? = nil, monospaced: Bool = false) {
        self.bgColorToken = background
        self.fgColorToken = foreground
        self.borderColorToken = border
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = text
        label.font = monospaced
            ? .monospacedSystemFont(ofSize: 11, weight: .medium)
            : .systemFont(ofSize: 10.5, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 2.5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.5),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        updateColors()
    }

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
        layer?.backgroundColor = resolvedCGColor(bgColorToken, for: self)
        if let border = borderColorToken {
            layer?.borderWidth = 0.75
            layer?.borderColor = resolvedCGColor(border, for: self)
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

// MARK: - HotKey Recorder Control

enum HotKeySlot: Equatable {
    case scratchpad
    case pause
    case stop
}

enum HotKeyValidationResult: Equatable {
    case accepted(HotKeyBinding)
    case cancelled
    case invalidModifiers
    case duplicate
}

final class HotKeyRecorderControl: HoverAwareButton {
    var binding: HotKeyBinding {
        didSet { updateAppearance() }
    }
    var onWillBeginRecording: (() -> Void)?
    var onCaptured: ((HotKeyBinding) -> Void)?
    var onValidationFailure: ((HotKeyValidationResult) -> Void)?
    var isDuplicateProvider: ((HotKeyBinding) -> Bool)?

    private(set) var isRecordingShortcut = false {
        didSet { updateAppearance() }
    }
    private var keyMonitor: Any?
    private var outsideClickMonitor: Any?

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        let minWidth: CGFloat = isRecordingShortcut ? 116 : 80
        return NSSize(width: max(minWidth, ceil(base.width) + 16), height: 26)
    }

    init(binding: HotKeyBinding) {
        self.binding = binding
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        heightAnchor.constraint(equalToConstant: 26).isActive = true
        target = self
        action = #selector(handleClicked)
        appliesDefaultHoverFill = false
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        removeMonitors()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if window != nil && newWindow == nil {
            stopRecording()
        }
    }

    static func isDuplicate(candidate: HotKeyBinding, against others: [HotKeyBinding]) -> Bool {
        let signature = candidate.conflictsKeySignature
        return others.contains { $0.conflictsKeySignature == signature }
    }

    static func isDuplicate(binding: HotKeyBinding, for slot: HotKeySlot, in settings: AppSettings) -> Bool {
        let others: [HotKeyBinding]
        switch slot {
        case .scratchpad:
            others = [settings.pauseHotKey, settings.stopHotKey]
        case .pause:
            others = [settings.scratchpadHotKey, settings.stopHotKey]
        case .stop:
            others = [settings.scratchpadHotKey, settings.pauseHotKey]
        }
        return isDuplicate(candidate: binding, against: others)
    }

    func validate(keyCode: UInt32, modifierFlags: NSEvent.ModifierFlags) -> HotKeyValidationResult {
        if keyCode == UInt32(kVK_Escape) {
            return .cancelled
        }
        let carbonMods = HotKeyBinding.carbonModifiers(from: modifierFlags)
        guard HotKeyBinding.isValid(keyCode: keyCode, carbonModifiers: carbonMods) else {
            return .invalidModifiers
        }
        let candidate = HotKeyBinding(keyCode: keyCode, carbonModifiers: carbonMods, enabled: binding.enabled)
        if let isDuplicateProvider, isDuplicateProvider(candidate) {
            return .duplicate
        }
        return .accepted(candidate)
    }

    func beginRecording() {
        guard !isRecordingShortcut else { return }
        onWillBeginRecording?()
        isRecordingShortcut = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.isARepeat {
                return nil
            }
            let result = self.validate(
                keyCode: UInt32(event.keyCode),
                modifierFlags: event.modifierFlags
            )
            switch result {
            case .cancelled:
                self.stopRecording()
                return nil
            case .invalidModifiers, .duplicate:
                self.onValidationFailure?(result)
                return nil
            case .accepted(let newBinding):
                self.binding = newBinding
                self.stopRecording()
                self.onCaptured?(newBinding)
                return nil
            }
        }
        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            guard let self else { return event }
            if event.window === self.window {
                let localPoint = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(localPoint) {
                    return event
                }
            }
            self.stopRecording()
            return event
        }
    }

    private func removeMonitors() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    func stopRecording() {
        removeMonitors()
        if isRecordingShortcut {
            isRecordingShortcut = false
        }
    }

    @objc private func handleClicked() {
        if isRecordingShortcut {
            stopRecording()
        } else {
            beginRecording()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    override func pointerHoverDidChange() {
        updateAppearance()
    }

    func refreshLocalization() {
        updateAppearance()
    }

    private func updateAppearance() {
        let idleFill = (isPointerHovered && isEnabled) ? MainWindowTheme.bgChipActive : MainWindowTheme.bgChip
        let bgToken = isRecordingShortcut ? NSColor.controlAccentColor.withAlphaComponent(0.14) : idleFill
        let borderToken = isRecordingShortcut ? NSColor.controlAccentColor : MainWindowTheme.borderSubtle
        layer?.backgroundColor = resolvedCGColor(bgToken, for: self)
        layer?.borderWidth = isRecordingShortcut ? 1.25 : 0.75
        layer?.borderColor = resolvedCGColor(borderToken, for: self)

        let text = isRecordingShortcut ? L10n.tr("settings.shortcuts.press_shortcut") : binding.displayString
        let font: NSFont = isRecordingShortcut
            ? .systemFont(ofSize: 11.5, weight: .medium)
            : .monospacedSystemFont(ofSize: 12, weight: .medium)
        let fgToken: NSColor = isRecordingShortcut ? .controlAccentColor : .labelColor
        var fg = fgToken
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fg = fgToken.usingColorSpace(.sRGB) ?? fgToken
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: fg,
                .paragraphStyle: paragraph,
            ]
        )
        invalidateIntrinsicContentSize()
    }

    static func isAnyShortcutRecording(in view: NSView?) -> Bool {
        guard let view else { return false }
        if let recorder = view as? HotKeyRecorderControl, recorder.isRecordingShortcut {
            return true
        }
        return view.subviews.contains { isAnyShortcutRecording(in: $0) }
    }
}

// MARK: - Settings Window Controller

final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSSearchFieldDelegate {
    private static let sidebarWidth: CGFloat = 196
    private static let defaultWindowSize = NSSize(width: 680, height: 500)
    private static let minWindowSize = NSSize(width: 620, height: 440)
    private static let contentHorizontalPadding: CGFloat = 24
    private static let rowHorizontalPadding: CGFloat = 14

    private static let chunkIntervalOptions: [Double] = [6, 10, 15]
    private static let silenceThresholdOptions: [Double] = [5, 10, 12, 20, 30, 60]
    private static var idleTimeoutOptions: [(title: String, seconds: Double)] {
        [
            (L10n.tr("settings.engines.idle_minutes", 5), 300),
            (L10n.tr("settings.engines.idle_minutes", 15), 900),
            (L10n.tr("settings.engines.idle_minutes", 30), 1800),
            (L10n.tr("settings.engines.idle_minutes", 60), 3600),
            (L10n.tr("settings.engines.idle_never"), 0),
        ]
    }

    private let settings: AppSettings
    private let actions: SettingsActions

    private(set) var currentSection: SettingsSection = .general
    private var pendingState: SettingsViewState?
    private(set) var currentState: SettingsViewState?
    private var hasCenteredOnce = false
    private var didBuildWindow = false
    private var selectedCleanupPolicy: RecordingsCleanupPolicy = .olderThan7Days
    private var shortcutWarningMessage: String?

    override var isWindowLoaded: Bool { didBuildWindow }

    // Shell views
    private var sidebarTitleLabel: NSTextField?
    private var sidebarButtons: [SettingsSection: SettingsSidebarButton] = [:]
    private let searchField = NSSearchField()
    private var searchQuery = ""
    private var windowWidthBeforeSearch: CGFloat?
    private let headerTitleLabel = NSTextField(labelWithString: "")
    private let headerSubtitleLabel = NSTextField(labelWithString: "")
    private let scrollView = NSScrollView()
    private let documentView = SettingsFlippedView()
    private let detailStack = NSStackView()

    // Dynamic control references refreshed by update(state:)
    private var appLanguagePopUp: NSPopUpButton?
    private var appearanceSegmented: NSSegmentedControl?
    private var floatingPillSwitch: NSSwitch?
    private var notifySilenceSwitch: NSSwitch?
    private var notifyNoteSavedSwitch: NSSwitch?
    private var screenPermissionBadge: SettingsBadgeView?
    private var appActivationObserver: NSObjectProtocol?
    private var languageChangeObserver: NSObjectProtocol?
    var screenRecordingPermissionProvider: () -> Bool = { CGPreflightScreenCaptureAccess() }
    private var liveTranscriptSwitch: NSSwitch?
    private var silenceAlertSwitch: NSSwitch?
    private var showSummaryDefaultSwitch: NSSwitch?
    private var languagePopUp: NSPopUpButton?
    private var chunkIntervalPopUp: NSPopUpButton?
    private var silenceThresholdPopUp: NSPopUpButton?
    private var templatePopUp: NSPopUpButton?
    private var editingToolbarModeSegmented: NSSegmentedControl?
    private var editingToolbarModeSubtitleLabel: NSTextField?
    private var editingToolbarFloatingInTopSwitch: NSSwitch?
    private var editingToolbarDefaultHighlightPopUp: NSPopUpButton?
    private var editingToolbarGroupSwitches: [Int: NSSwitch] = [:]
    private var vaultPathLabel: NSTextField?
    private var notesFolderHintLabel: NSTextField?
    private var obsidianVaultPathLabel: NSTextField?
    private var obsidianVaultHintLabel: NSTextField?
    private var obsidianRevealButton: NSButton?
    private var obsidianUseVaultButton: NSButton?
    private var recordingsStatsLabel: NSTextField?
    private var cleanupPolicyPopUp: NSPopUpButton?
    private var moveToTrashButton: NSButton?
    private var shortcutWarningLabel: NSTextField?
    private var hotKeyRecorders: [HotKeySlot: HotKeyRecorderControl] = [:]
    private var hotKeySwitches: [HotKeySlot: NSSwitch] = [:]
    private var hotKeyBadges: [HotKeySlot: SettingsBadgeView] = [:]
    private var engineStopButton: NSButton?
    private var engineStatusSubtitleLabel: NSTextField?
    private var engineRowsContainer: NSStackView?
    private var stopOnQuitSwitch: NSSwitch?
    private var languageModelsContainer: NSStackView?
    private var renderedPinnedLanguageIDs: [String] = []
    private var languageModelPopUps: [String: NSPopUpButton] = [:]
    private var languageModelRowViews: [String: LanguageModelRowViews] = [:]
    private var lastModelDownloadPhaseTokens: [String: String] = [:]
    private var lastInstalledLocalModelIDs: Set<String> = []
    private var lastConfiguredCloudProviders: Set<CloudASRProvider> = []
    private var lastCustomCloudSignature: String = ""
    private var fastLivePreviewSwitch: NSSwitch?
    private var fastLivePreviewPopUp: NSPopUpButton?
    private var localModelsContainer: NSStackView?
    private var renderedLocalModelIDs: [String] = []
    private var localModelRowViews: [String: LocalModelRowViews] = [:]
    private var cloudProviderRowViews: [CloudASRProvider: CloudProviderRowViews] = [:]
    private var cloudTestMessages: [CloudASRProvider: (ok: Bool, text: String)] = [:]
    private var inFlightCloudTests: Set<CloudASRProvider> = []
    private var cloudTestGenerations: [CloudASRProvider: UInt64] = [:]
    private var manageLanguagesSheet: NSWindow?
    private var manageLanguagesCheckboxes: [String: NSButton] = [:]
    private var manageLanguagesWarningLabel: NSTextField?
    private var hfSheet: NSWindow?
    private var hfFetchTask: Task<Void, Never>?
    private var hfFetchGeneration: Int = 0
    private var hfInspectionResult: HFRepoInspectionResult?
    private var hfRepoField: NSTextField?
    private var hfFetchButton: NSButton?
    private var hfSpinner: NSProgressIndicator?
    private var hfStatusLabel: NSTextField?
    private var hfWeightPopUp: NSPopUpButton?
    private var hfMMProjPopUp: NSPopUpButton?
    private var hfRuntimePopUp: NSPopUpButton?
    private var hfLanguagesPopUp: NSPopUpButton?
    private var hfDisplayNameField: NSTextField?
    private var hfDownloadButton: NSButton?

    private struct LanguageModelRowViews {
        let languageID: String
        let popup: NSPopUpButton
        let progressRow: NSStackView
        let progressBar: NSProgressIndicator
        let progressLabel: NSTextField
        let cancelButton: NSButton
        let errorLabel: NSTextField
    }

    private struct LocalModelRowViews {
        let model: ASRModelSpec
        let statusLabel: NSTextField
        let progressBar: NSProgressIndicator
        let progressLabel: NSTextField
        let progressRow: NSStackView
        let errorLabel: NSTextField
        let badge: SettingsBadgeView
        let downloadButton: NSButton
        let cancelButton: NSButton
        let deleteButton: NSButton
    }

    private struct CloudProviderRowViews {
        let provider: CloudASRProvider
        let statusBadge: SettingsBadgeView
        let keyField: NSSecureTextField
        let baseURLField: NSTextField?
        let modelIDField: NSTextField?
        let saveButton: NSButton
        let clearButton: NSButton
        let testButton: NSButton
        let resultLabel: NSTextField
    }

    init(settings: AppSettings, actions: SettingsActions) {
        self.settings = settings
        self.actions = actions
        super.init(window: nil)
        appActivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshScreenPermissionBadge()
        }
        languageChangeObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshLocalizedUI()
        }
    }

    deinit {
        hfFetchTask?.cancel()
        if let observer = appActivationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = languageChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadWindow() {
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultWindowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.tr("settings.window.title")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false
        win.minSize = Self.minWindowSize
        win.maxSize = NSSize(width: 10_000, height: 10_000)
        win.backgroundColor = MainWindowTheme.bgCanvas
        win.delegate = self

        let root = buildRootView()
        win.contentView = root
        self.window = win
        didBuildWindow = true

        renderCurrentSection()
        if let pending = pendingState {
            applyState(pending)
        }
    }

    func show(section: SettingsSection? = nil) {
        // Ensure window is loaded before selecting or displaying.
        _ = window
        if let section {
            selectSection(section)
        } else {
            renderCurrentSection()
        }
        refreshScreenPermissionBadge()
        if !hasCenteredOnce {
            window?.center()
            hasCenteredOnce = true
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func update(state: SettingsViewState) {
        currentState = state
        pendingState = state
        guard isWindowLoaded else { return }
        applyState(state)
    }

    func selectSection(_ section: SettingsSection) {
        stopActiveShortcutRecording()
        shortcutWarningMessage = nil
        currentSection = section
        if !searchQuery.isEmpty {
            clearSearch(rerender: false)
        }
        updateSidebarSelection()
        if isWindowLoaded {
            renderCurrentSection()
        }
    }

    func refreshLocalizedUI() {
        guard isWindowLoaded else { return }
        window?.title = L10n.tr("settings.window.title")
        sidebarTitleLabel?.stringValue = L10n.tr("settings.window.title")
        searchField.placeholderString = L10n.tr("settings.search.placeholder")
        searchField.setAccessibilityLabel(L10n.tr("settings.search.placeholder"))
        for button in sidebarButtons.values {
            button.refreshLocalization()
        }
        updateSidebarSelection()
        renderCurrentSection()
    }

    func focusSearchField() {
        _ = window
        window?.makeFirstResponder(searchField)
    }

    var isSearchActive: Bool {
        !searchQuery.isEmpty
    }

    func openManageLanguagesSheet() {
        show(section: .engines)
        presentManageLanguagesSheet()
    }

    func refreshEditingToolbarPreferences() {
        guard isWindowLoaded else { return }
        syncEditingToolbarControls()
    }

    // MARK: - Window Delegate

    func windowDidResignKey(_ notification: Notification) {
        stopActiveShortcutRecording()
    }

    func windowWillClose(_ notification: Notification) {
        stopActiveShortcutRecording()
    }

    // MARK: - Root Layout

    private func buildRootView() -> NSView {
        let root = SettingsThemedSurfaceView(fill: MainWindowTheme.bgCanvas)
        root.translatesAutoresizingMaskIntoConstraints = true
        root.frame = NSRect(origin: .zero, size: Self.defaultWindowSize)

        // Left Sidebar
        let sidebar = SettingsThemedSurfaceView(fill: MainWindowTheme.bgDrawer)
        let sidebarDivider = SettingsHairlineView()

        let dragArea = SettingsDragAreaView()
        dragArea.translatesAutoresizingMaskIntoConstraints = false

        let sidebarTitle = makeSingleLineLabel(
            L10n.tr("settings.window.title"),
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: .secondaryLabelColor
        )
        sidebarTitle.translatesAutoresizingMaskIntoConstraints = false
        sidebarTitleLabel = sidebarTitle
        dragArea.addSubview(sidebarTitle)

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = L10n.tr("settings.search.placeholder")
        searchField.sendsSearchStringImmediately = true
        searchField.sendsWholeSearchString = false
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(handleSearchFieldAction(_:))
        searchField.setAccessibilityLabel(L10n.tr("settings.search.placeholder"))

        let navStack = NSStackView()
        navStack.orientation = .vertical
        navStack.alignment = .leading
        navStack.spacing = 4
        navStack.translatesAutoresizingMaskIntoConstraints = false

        sidebarButtons.removeAll()
        for section in SettingsSection.allCases {
            let button = SettingsSidebarButton(section: section)
            button.target = self
            button.action = #selector(handleSidebarButtonClicked(_:))
            navStack.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: navStack.widthAnchor).isActive = true
            sidebarButtons[section] = button
        }

        sidebar.addSubview(dragArea)
        sidebar.addSubview(searchField)
        sidebar.addSubview(navStack)

        // Right Detail Area
        let detailPane = SettingsThemedSurfaceView(fill: MainWindowTheme.bgCanvas)

        let headerArea = SettingsDragAreaView()
        headerArea.translatesAutoresizingMaskIntoConstraints = false

        headerTitleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        headerTitleLabel.textColor = .labelColor
        headerTitleLabel.lineBreakMode = .byTruncatingTail
        headerTitleLabel.setContentHuggingPriority(.required, for: .vertical)
        headerTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        headerSubtitleLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        headerSubtitleLabel.textColor = .secondaryLabelColor
        headerSubtitleLabel.lineBreakMode = .byTruncatingTail
        headerSubtitleLabel.setContentHuggingPriority(.required, for: .vertical)
        headerSubtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        headerSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        let headerDivider = SettingsHairlineView()

        headerArea.addSubview(headerTitleLabel)
        headerArea.addSubview(headerSubtitleLabel)
        headerArea.addSubview(headerDivider)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        documentView.translatesAutoresizingMaskIntoConstraints = false

        detailStack.orientation = .vertical
        detailStack.alignment = .leading
        detailStack.spacing = 14
        detailStack.edgeInsets = NSEdgeInsets(
            top: 16,
            left: Self.contentHorizontalPadding,
            bottom: 24,
            right: Self.contentHorizontalPadding
        )
        detailStack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(detailStack)
        scrollView.documentView = documentView

        detailPane.addSubview(headerArea)
        detailPane.addSubview(scrollView)

        root.addSubview(sidebar)
        root.addSubview(sidebarDivider)
        root.addSubview(detailPane)

        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.sidebarWidth),

            dragArea.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            dragArea.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            dragArea.topAnchor.constraint(equalTo: sidebar.topAnchor),
            dragArea.heightAnchor.constraint(equalToConstant: 52),

            sidebarTitle.leadingAnchor.constraint(equalTo: dragArea.leadingAnchor, constant: 18),
            sidebarTitle.bottomAnchor.constraint(equalTo: dragArea.bottomAnchor, constant: -6),

            searchField.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -10),
            searchField.topAnchor.constraint(equalTo: dragArea.bottomAnchor, constant: 4),
            searchField.heightAnchor.constraint(equalToConstant: 24),

            navStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            navStack.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -10),
            navStack.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),

            sidebarDivider.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            sidebarDivider.topAnchor.constraint(equalTo: root.topAnchor),
            sidebarDivider.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebarDivider.widthAnchor.constraint(equalToConstant: 1),

            detailPane.leadingAnchor.constraint(equalTo: sidebarDivider.trailingAnchor),
            detailPane.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            detailPane.topAnchor.constraint(equalTo: root.topAnchor),
            detailPane.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            headerArea.leadingAnchor.constraint(equalTo: detailPane.leadingAnchor),
            headerArea.trailingAnchor.constraint(equalTo: detailPane.trailingAnchor),
            headerArea.topAnchor.constraint(equalTo: detailPane.topAnchor),

            headerTitleLabel.leadingAnchor.constraint(equalTo: headerArea.leadingAnchor, constant: Self.contentHorizontalPadding),
            headerTitleLabel.trailingAnchor.constraint(equalTo: headerArea.trailingAnchor, constant: -Self.contentHorizontalPadding),
            headerTitleLabel.topAnchor.constraint(equalTo: headerArea.topAnchor, constant: 22),

            headerSubtitleLabel.leadingAnchor.constraint(equalTo: headerArea.leadingAnchor, constant: Self.contentHorizontalPadding),
            headerSubtitleLabel.trailingAnchor.constraint(equalTo: headerArea.trailingAnchor, constant: -Self.contentHorizontalPadding),
            headerSubtitleLabel.topAnchor.constraint(equalTo: headerTitleLabel.bottomAnchor, constant: 3),
            headerSubtitleLabel.bottomAnchor.constraint(equalTo: headerArea.bottomAnchor, constant: -14),

            headerDivider.leadingAnchor.constraint(equalTo: headerArea.leadingAnchor),
            headerDivider.trailingAnchor.constraint(equalTo: headerArea.trailingAnchor),
            headerDivider.bottomAnchor.constraint(equalTo: headerArea.bottomAnchor),
            headerDivider.heightAnchor.constraint(equalToConstant: 1),

            scrollView.leadingAnchor.constraint(equalTo: detailPane.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: detailPane.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: headerArea.bottomAnchor),
            scrollView.bottomAnchor.constraint(equalTo: detailPane.bottomAnchor),

            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            documentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            detailStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            detailStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            detailStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            detailStack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
        ])

        updateSidebarSelection()
        return root
    }

    private func updateSidebarSelection() {
        let matching = searchQuery.isEmpty ? nil : Set(SettingsSearchIndex.results(for: searchQuery).map(\.section))
        for (section, button) in sidebarButtons {
            let visible = matching?.contains(section) ?? true
            button.isHidden = !visible
            button.isSelectedItem = visible && searchQuery.isEmpty && section == currentSection
        }
    }

    @objc private func handleSearchFieldAction(_ sender: NSSearchField) {
        applySearchQuery(sender.stringValue)
    }

    private func applySearchQuery(_ raw: String) {
        stopActiveShortcutRecording()
        let nextQuery = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if searchQuery.isEmpty, !nextQuery.isEmpty {
            windowWidthBeforeSearch = window?.frame.width
        }
        searchQuery = nextQuery
        updateSidebarSelection()
        if isWindowLoaded {
            renderCurrentSection()
        }
        restoreWindowWidthAfterSearchIfNeeded()
    }

    private func clearSearch(rerender: Bool) {
        searchQuery = ""
        if searchField.stringValue.isEmpty == false {
            searchField.stringValue = ""
        }
        updateSidebarSelection()
        if rerender, isWindowLoaded {
            renderCurrentSection()
        }
        restoreWindowWidthAfterSearchIfNeeded()
    }

    private func restoreWindowWidthAfterSearchIfNeeded() {
        guard let window else { return }
        let visibleWidth = (window.screen ?? NSScreen.main)?.visibleFrame.width ?? Self.defaultWindowSize.width
        window.maxSize = searchQuery.isEmpty
            ? NSSize(width: 10_000, height: 10_000)
            : NSSize(width: visibleWidth, height: 10_000)
        let targetWidth = min(windowWidthBeforeSearch ?? window.frame.width, visibleWidth)
        if searchQuery.isEmpty {
            windowWidthBeforeSearch = nil
        }
        guard abs(window.frame.width - targetWidth) > 0.5 else { return }
        var frame = window.frame
        frame.size.width = max(Self.minWindowSize.width, targetWidth)
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            if frame.maxX > visible.maxX {
                frame.origin.x = visible.maxX - frame.width
            }
            if frame.minX < visible.minX {
                frame.origin.x = visible.minX
            }
        }
        window.setFrame(frame, display: true)
    }

    func controlTextDidChange(_ obj: Notification) {
        if obj.object as? NSSearchField === searchField {
            applySearchQuery(searchField.stringValue)
            return
        }
        if let field = obj.object as? NSTextField, field === hfRepoField {
            if hfInspectionResult != nil {
                hfInspectionResult = nil
                hfWeightPopUp?.isEnabled = false
                hfMMProjPopUp?.isEnabled = false
                hfRuntimePopUp?.isEnabled = false
                hfLanguagesPopUp?.isEnabled = false
                hfDisplayNameField?.isEnabled = false
                hfDownloadButton?.isEnabled = false
            }
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField,
              let customViews = cloudProviderRowViews[.customOpenAI],
              field === customViews.baseURLField || field === customViews.modelIDField else {
            return
        }
        if persistCustomOpenAIFields() {
            actions.onSettingsChanged()
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if control === hfRepoField && commandSelector == #selector(NSResponder.insertNewline(_:)) {
            handleFetchHFRepoClicked()
            return true
        }
        guard control === searchField else { return false }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            if searchQuery.isEmpty {
                return false
            }
            clearSearch(rerender: true)
            return true
        }
        return false
    }

    // MARK: - Section Rendering

    private func clearDynamicRefs() {
        appLanguagePopUp = nil
        appearanceSegmented = nil
        floatingPillSwitch = nil
        notifySilenceSwitch = nil
        notifyNoteSavedSwitch = nil
        screenPermissionBadge = nil
        liveTranscriptSwitch = nil
        silenceAlertSwitch = nil
        showSummaryDefaultSwitch = nil
        languagePopUp = nil
        chunkIntervalPopUp = nil
        silenceThresholdPopUp = nil
        templatePopUp = nil
        editingToolbarModeSegmented = nil
        editingToolbarModeSubtitleLabel = nil
        editingToolbarFloatingInTopSwitch = nil
        editingToolbarDefaultHighlightPopUp = nil
        editingToolbarGroupSwitches.removeAll()
        vaultPathLabel = nil
        notesFolderHintLabel = nil
        obsidianVaultPathLabel = nil
        obsidianVaultHintLabel = nil
        obsidianRevealButton = nil
        obsidianUseVaultButton = nil
        recordingsStatsLabel = nil
        cleanupPolicyPopUp = nil
        moveToTrashButton = nil
        shortcutWarningLabel = nil
        hotKeyRecorders.removeAll()
        hotKeySwitches.removeAll()
        hotKeyBadges.removeAll()
        engineStopButton = nil
        engineStatusSubtitleLabel = nil
        engineRowsContainer = nil
        stopOnQuitSwitch = nil
        languageModelsContainer = nil
        renderedPinnedLanguageIDs.removeAll()
        languageModelPopUps.removeAll()
        languageModelRowViews.removeAll()
        fastLivePreviewSwitch = nil
        fastLivePreviewPopUp = nil
        localModelsContainer = nil
        renderedLocalModelIDs.removeAll()
        localModelRowViews.removeAll()
        cloudProviderRowViews.removeAll()
    }

    private func renderCurrentSection() {
        stopActiveShortcutRecording()
        if !searchQuery.isEmpty {
            renderSearchResults()
            return
        }

        headerTitleLabel.stringValue = currentSection.headerTitle
        headerSubtitleLabel.stringValue = currentSection.headerSubtitle

        for view in detailStack.arrangedSubviews {
            detailStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        clearDynamicRefs()

        let sectionViews: [NSView]
        switch currentSection {
        case .general:
            sectionViews = buildGeneralSection()
        case .recording:
            sectionViews = buildRecordingSection()
        case .notesStorage:
            sectionViews = buildNotesStorageSection()
        case .editingToolbar:
            sectionViews = buildEditingToolbarSection()
        case .markdownGuide:
            sectionViews = buildMarkdownGuideSection()
        case .shortcuts:
            sectionViews = buildShortcutsSection()
        case .engines:
            sectionViews = buildEnginesSection()
        }

        for view in sectionViews {
            detailStack.addArrangedSubview(view)
            view.widthAnchor.constraint(
                equalTo: detailStack.widthAnchor,
                constant: -(Self.contentHorizontalPadding * 2)
            ).isActive = true
        }

        if let state = currentState {
            applyState(state)
        }

        // Scroll back to top whenever switching sections.
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func renderSearchResults() {
        let results = SettingsSearchIndex.results(for: searchQuery)
        headerTitleLabel.stringValue = L10n.tr("settings.search.header")
        if results.isEmpty {
            headerSubtitleLabel.stringValue = L10n.tr("settings.search.no_results", searchQuery)
        } else if results.count == 1 {
            headerSubtitleLabel.stringValue = L10n.tr("settings.search.one_result", searchQuery)
        } else {
            headerSubtitleLabel.stringValue = L10n.tr("settings.search.many_results", results.count, searchQuery)
        }

        for view in detailStack.arrangedSubviews {
            detailStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        clearDynamicRefs()

        if results.isEmpty {
            let empty = NSTextField(wrappingLabelWithString: L10n.tr("settings.search.empty_hint"))
            empty.font = .systemFont(ofSize: 12.5, weight: .regular)
            empty.textColor = .secondaryLabelColor
            empty.lineBreakMode = .byWordWrapping
            empty.maximumNumberOfLines = 0
            empty.isSelectable = false
            empty.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            empty.translatesAutoresizingMaskIntoConstraints = false
            detailStack.addArrangedSubview(empty)
            empty.widthAnchor.constraint(
                equalTo: detailStack.widthAnchor,
                constant: -(Self.contentHorizontalPadding * 2)
            ).isActive = true
        } else {
            var currentGroup: SettingsSection?
            var groupRows: [NSView] = []

            func flushGroup() {
                guard !groupRows.isEmpty else { return }
                let card = makeCard(rows: groupRows)
                detailStack.addArrangedSubview(card)
                card.widthAnchor.constraint(
                    equalTo: detailStack.widthAnchor,
                    constant: -(Self.contentHorizontalPadding * 2)
                ).isActive = true
                groupRows.removeAll()
            }

            for item in results {
                if currentGroup != item.section {
                    flushGroup()
                    currentGroup = item.section
                    let caption = makeSectionCaption(item.section.headerTitle.uppercased())
                    detailStack.addArrangedSubview(caption)
                    caption.widthAnchor.constraint(
                        equalTo: detailStack.widthAnchor,
                        constant: -(Self.contentHorizontalPadding * 2)
                    ).isActive = true
                }
                let button = SettingsSearchResultButton(item: item)
                button.target = self
                button.action = #selector(handleSearchResultClicked(_:))
                let row = NSView()
                row.translatesAutoresizingMaskIntoConstraints = false
                row.addSubview(button)
                NSLayoutConstraint.activate([
                    button.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
                    button.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
                    button.topAnchor.constraint(equalTo: row.topAnchor, constant: 4),
                    button.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -4),
                ])
                groupRows.append(row)
            }
            flushGroup()
        }

        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    @objc private func handleSearchResultClicked(_ sender: SettingsSearchResultButton) {
        selectSection(sender.item.section)
    }

    // MARK: - General Section

    private func buildGeneralSection() -> [NSView] {
        // Appearance + App Language + Launch card
        let appearanceSeg = NSSegmentedControl(
            labels: AppAppearance.allCases.map(\.displayTitle),
            trackingMode: .selectOne,
            target: self,
            action: #selector(handleAppearanceChanged(_:))
        )
        appearanceSeg.controlSize = .regular
        appearanceSeg.selectedSegment = AppAppearance.allCases.firstIndex(of: settings.appearance) ?? 0
        appearanceSeg.setContentHuggingPriority(.required, for: .horizontal)
        appearanceSegmented = appearanceSeg

        let appLangPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        appLangPopup.controlSize = .regular
        appLangPopup.target = self
        appLangPopup.action = #selector(handleAppLanguageChanged(_:))
        appLangPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 170).isActive = true
        appLangPopup.setContentHuggingPriority(.required, for: .horizontal)
        appLanguagePopUp = appLangPopup
        populateAppLanguagePopUp(appLangPopup)

        let launchSupported = AppSettings.isLaunchAtLoginSupported
        let launchSwitch = makeSwitch(
            isOn: launchSupported && AppSettings.isLaunchAtLoginEnabled,
            action: #selector(handleLaunchAtLoginChanged(_:))
        )
        launchSwitch.isEnabled = launchSupported
        let launchSubtitle = launchSupported
            ? L10n.tr("settings.general.launch_at_login.subtitle")
            : L10n.tr("settings.general.launch_at_login.bundle_only")

        let pillSwitch = makeSwitch(
            isOn: settings.showFloatingPillOnLaunch,
            action: #selector(handleFloatingPillChanged(_:))
        )
        floatingPillSwitch = pillSwitch

        let mainCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.general.appearance.title"),
                subtitle: L10n.tr("settings.general.appearance.subtitle"),
                control: appearanceSeg
            ),
            makeRow(
                title: L10n.tr("settings.general.app_language.title"),
                subtitle: L10n.tr("settings.general.app_language.subtitle"),
                control: appLangPopup
            ),
            makeRow(
                title: L10n.tr("settings.general.launch_at_login.title"),
                subtitle: launchSubtitle,
                control: launchSwitch
            ),
            makeRow(
                title: L10n.tr("settings.general.floating_pill.title"),
                subtitle: L10n.tr("settings.general.floating_pill.subtitle"),
                control: pillSwitch
            ),
        ])

        // Notifications card
        let silenceNotifySwitch = makeSwitch(
            isOn: settings.notifySilenceDetected,
            action: #selector(handleNotifySilenceChanged(_:))
        )
        notifySilenceSwitch = silenceNotifySwitch
        let savedNotifySwitch = makeSwitch(
            isOn: settings.notifyNoteSaved,
            action: #selector(handleNotifyNoteSavedChanged(_:))
        )
        notifyNoteSavedSwitch = savedNotifySwitch
        let notificationsCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.general.notify_silence.title"),
                subtitle: L10n.tr("settings.general.notify_silence.subtitle"),
                control: silenceNotifySwitch
            ),
            makeRow(
                title: L10n.tr("settings.general.notify_saved.title"),
                subtitle: L10n.tr("settings.general.notify_saved.subtitle"),
                control: savedNotifySwitch
            ),
        ])

        // Permissions card
        let permissionBadge = SettingsBadgeView(
            text: "",
            background: .clear,
            foreground: .labelColor
        )
        screenPermissionBadge = permissionBadge
        refreshScreenPermissionBadge()
        let openSettingsBtn = makeActionButton(
            title: L10n.tr("settings.general.open_system_settings"),
            action: #selector(handleOpenScreenRecordingSettings)
        )
        let permissionControls = NSStackView(views: [permissionBadge, openSettingsBtn])
        permissionControls.orientation = .horizontal
        permissionControls.alignment = .centerY
        permissionControls.spacing = 8
        permissionControls.translatesAutoresizingMaskIntoConstraints = false
        let permissionsCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.general.screen_permission.title"),
                subtitle: L10n.tr("settings.general.screen_permission.subtitle"),
                control: permissionControls
            ),
        ])

        return [
            mainCard,
            makeSectionCaption(L10n.tr("settings.caption.notifications")),
            notificationsCard,
            makeSectionCaption(L10n.tr("settings.caption.permissions")),
            permissionsCard,
        ]
    }

    // MARK: - Recording Section

    private func buildRecordingSection() -> [NSView] {
        let langPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        langPopup.controlSize = .regular
        langPopup.target = self
        langPopup.action = #selector(handleLanguageChanged(_:))
        langPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 170).isActive = true
        langPopup.setContentHuggingPriority(.required, for: .horizontal)
        languagePopUp = langPopup
        populateLanguagePopUp(langPopup)

        let languageCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.recording.default_language.title"),
                subtitle: L10n.tr("settings.recording.default_language.subtitle"),
                control: langPopup
            ),
        ])

        let liveSwitch = makeSwitch(
            isOn: settings.liveTranscriptEnabled,
            action: #selector(handleLiveTranscriptChanged(_:))
        )
        liveTranscriptSwitch = liveSwitch
        let chunkPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        chunkPopup.controlSize = .regular
        chunkPopup.target = self
        chunkPopup.action = #selector(handleChunkIntervalChanged(_:))
        chunkPopup.setContentHuggingPriority(.required, for: .horizontal)
        for seconds in Self.chunkIntervalOptions {
            let item = NSMenuItem(title: "\(Int(seconds))s", action: nil, keyEquivalent: "")
            item.representedObject = seconds
            chunkPopup.menu?.addItem(item)
        }
        selectDoubleItem(in: chunkPopup, value: settings.liveTranscriptChunkSeconds)
        chunkPopup.isEnabled = chunkIntervalControlEnabled()
        chunkIntervalPopUp = chunkPopup

        let liveCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.recording.live_transcript.title"),
                subtitle: L10n.tr("settings.recording.live_transcript.subtitle"),
                control: liveSwitch
            ),
            makeRow(
                title: L10n.tr("settings.recording.chunk_interval.title"),
                subtitle: L10n.tr("settings.recording.chunk_interval.subtitle"),
                control: chunkPopup
            ),
        ])

        let silenceSwitch = makeSwitch(
            isOn: settings.silenceAlertEnabled,
            action: #selector(handleSilenceAlertChanged(_:))
        )
        silenceAlertSwitch = silenceSwitch
        let thresholdPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        thresholdPopup.controlSize = .regular
        thresholdPopup.target = self
        thresholdPopup.action = #selector(handleSilenceThresholdChanged(_:))
        thresholdPopup.setContentHuggingPriority(.required, for: .horizontal)
        for seconds in Self.silenceThresholdOptions {
            let item = NSMenuItem(title: "\(Int(seconds))s", action: nil, keyEquivalent: "")
            item.representedObject = seconds
            thresholdPopup.menu?.addItem(item)
        }
        selectDoubleItem(in: thresholdPopup, value: settings.silenceAlertSeconds)
        thresholdPopup.isEnabled = settings.silenceAlertEnabled
        silenceThresholdPopUp = thresholdPopup

        let summarySwitch = makeSwitch(
            isOn: settings.showSummaryInspectorByDefault,
            action: #selector(handleShowSummaryDefaultChanged(_:))
        )
        showSummaryDefaultSwitch = summarySwitch

        let detectionCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.recording.silence_alert.title"),
                subtitle: L10n.tr("settings.recording.silence_alert.subtitle"),
                control: silenceSwitch
            ),
            makeRow(
                title: L10n.tr("settings.recording.silence_threshold.title"),
                subtitle: L10n.tr("settings.recording.silence_threshold.subtitle"),
                control: thresholdPopup
            ),
            makeRow(
                title: L10n.tr("settings.recording.summary_default.title"),
                subtitle: L10n.tr("settings.recording.summary_default.subtitle"),
                control: summarySwitch
            ),
        ])

        return [
            languageCard,
            makeSectionCaption(L10n.tr("settings.caption.live_captions")),
            liveCard,
            makeSectionCaption(L10n.tr("settings.caption.monitoring_layout")),
            detectionCard,
        ]
    }

    // MARK: - Notes & Storage Section

    private func buildNotesStorageSection() -> [NSView] {
        let pathLabel = makeSingleLineLabel(
            settings.notesFolderPath,
            font: .monospacedSystemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        vaultPathLabel = pathLabel

        let hintLabel = makeSingleLineLabel(
            NotesDestination.hint(for: settings.notesFolderPath),
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        hintLabel.lineBreakMode = .byWordWrapping
        hintLabel.maximumNumberOfLines = 3
        notesFolderHintLabel = hintLabel

        let chooseBtn = makeActionButton(title: L10n.tr("settings.notes.choose_folder"), action: #selector(handleChooseVaultFolder))
        let revealBtn = makeActionButton(title: L10n.tr("common.reveal"), action: #selector(handleRevealVaultFolder))
        let resetBtn = makeActionButton(title: L10n.tr("common.reset"), action: #selector(handleResetVaultFolder))

        let vaultButtonStack = NSStackView(views: [chooseBtn, revealBtn, resetBtn])
        vaultButtonStack.orientation = .horizontal
        vaultButtonStack.alignment = .centerY
        vaultButtonStack.spacing = 6
        vaultButtonStack.setContentHuggingPriority(.required, for: .horizontal)

        let vaultRows: [NSView] = [
            makeVerticalBlockRow(
                title: L10n.tr("settings.notes.folder.title"),
                subtitleView: pathLabel,
                trailingView: vaultButtonStack
            ),
            makeVerticalBlockRow(
                title: L10n.tr("settings.notes.cloud_folders.title"),
                subtitleView: hintLabel,
                trailingView: makeCloudFolderButtons()
            ),
        ]
        let vaultCard = makeCard(rows: vaultRows)

        let obsidianPathLabel = makeSingleLineLabel(
            obsidianVaultDisplayPath(),
            font: .monospacedSystemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        obsidianPathLabel.lineBreakMode = .byTruncatingMiddle
        obsidianPathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        obsidianVaultPathLabel = obsidianPathLabel

        let obsidianHint = makeSingleLineLabel(
            obsidianVaultHintText(),
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        obsidianHint.lineBreakMode = .byWordWrapping
        obsidianHint.maximumNumberOfLines = 3
        obsidianVaultHintLabel = obsidianHint

        let chooseVaultBtn = makeActionButton(title: L10n.tr("settings.notes.choose_vault"), action: #selector(handleChooseObsidianVault))
        let revealVaultBtn = makeActionButton(title: L10n.tr("common.reveal"), action: #selector(handleRevealObsidianVault))
        let useVaultBtn = makeActionButton(title: L10n.tr("settings.notes.save_notes_here"), action: #selector(handleUseObsidianVaultForNotes))
        let hasVault = !settings.chosenObsidianVaultPath.isEmpty
        revealVaultBtn.isEnabled = hasVault
        useVaultBtn.isEnabled = hasVault
        obsidianRevealButton = revealVaultBtn
        obsidianUseVaultButton = useVaultBtn
        let vaultButtons = NSStackView(views: [chooseVaultBtn, revealVaultBtn, useVaultBtn])
        vaultButtons.orientation = .horizontal
        vaultButtons.alignment = .centerY
        vaultButtons.spacing = 6
        vaultButtons.setContentHuggingPriority(.required, for: .horizontal)

        let detectedVaults = NotesDestination.detectedObsidianVaults()
        var obsidianRows: [NSView] = [
            makeVerticalBlockRow(
                title: L10n.tr("settings.notes.obsidian_vault.title"),
                subtitleView: obsidianPathLabel,
                trailingView: vaultButtons
            ),
        ]
        if detectedVaults.isEmpty {
            obsidianRows.append(
                makeVerticalBlockRow(
                    title: L10n.tr("settings.notes.open_in_obsidian"),
                    subtitleView: obsidianHint,
                    trailingView: NSView()
                )
            )
        } else {
            obsidianRows.append(
                makeVerticalBlockRow(
                    title: L10n.tr("settings.notes.detected_vaults"),
                    subtitleView: obsidianHint,
                    trailingView: makeDetectedVaultButtons(detectedVaults)
                )
            )
        }
        let obsidianCard = makeCard(rows: obsidianRows)

        // Template card
        let tmplPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        tmplPopup.controlSize = .regular
        tmplPopup.target = self
        tmplPopup.action = #selector(handleTemplateChanged(_:))
        tmplPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
        tmplPopup.setContentHuggingPriority(.required, for: .horizontal)
        templatePopUp = tmplPopup
        populateTemplatePopUp(tmplPopup)

        let openTemplatesBtn = makeActionButton(
            title: L10n.tr("common.open_templates_folder"),
            action: #selector(handleOpenTemplatesFolder)
        )

        let templateCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.notes.default_template.title"),
                subtitle: L10n.tr("settings.notes.default_template.subtitle"),
                control: tmplPopup
            ),
            makeRow(
                title: L10n.tr("settings.notes.custom_templates.title"),
                subtitle: L10n.tr("settings.notes.custom_templates.subtitle"),
                control: openTemplatesBtn
            ),
        ])

        // Local Recordings card
        let statsLabel = makeSingleLineLabel(
            formatStorageStats(currentState?.storageStats ?? RecordingsStorageHelper.stats()),
            font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            color: .secondaryLabelColor
        )
        recordingsStatsLabel = statsLabel

        let revealRecordingsBtn = makeActionButton(
            title: L10n.tr("common.reveal_in_finder"),
            action: #selector(handleRevealRecordingsFolder)
        )

        let policyPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        policyPopup.controlSize = .regular
        policyPopup.target = self
        policyPopup.action = #selector(handleCleanupPolicyChanged(_:))
        policyPopup.setContentHuggingPriority(.required, for: .horizontal)
        for policy in RecordingsCleanupPolicy.allCases {
            let item = NSMenuItem(title: policy.displayTitle, action: nil, keyEquivalent: "")
            item.representedObject = policy.rawValue
            policyPopup.menu?.addItem(item)
        }
        if let idx = RecordingsCleanupPolicy.allCases.firstIndex(of: selectedCleanupPolicy) {
            policyPopup.selectItem(at: idx)
        }
        cleanupPolicyPopUp = policyPopup

        let trashBtn = makeActionButton(
            title: L10n.tr("common.move_to_trash_ellipsis"),
            action: #selector(handleMoveRecordingsToTrash)
        )
        trashBtn.contentTintColor = MainWindowTheme.stateRecording
        moveToTrashButton = trashBtn

        let cleanupTrailing = NSStackView(views: [policyPopup, trashBtn])
        cleanupTrailing.orientation = .horizontal
        cleanupTrailing.alignment = .centerY
        cleanupTrailing.spacing = 8
        cleanupTrailing.setContentHuggingPriority(.required, for: .horizontal)

        let cleanupSubtitle = makeSingleLineLabel(
            L10n.tr("settings.notes.cleanup_policy.subtitle"),
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )

        let recordingsCard = makeCard(rows: [
            makeRowWithSubtitleView(
                title: L10n.tr("settings.notes.saved_audio.title"),
                subtitleView: statsLabel,
                control: revealRecordingsBtn
            ),
            makeVerticalBlockRow(
                title: L10n.tr("settings.notes.cleanup_policy.title"),
                subtitleView: cleanupSubtitle,
                trailingView: cleanupTrailing
            ),
        ])

        let customizeToolbarButton = makeActionButton(
            title: L10n.tr("settings.notes.customize"),
            action: #selector(handleOpenEditingToolbarSection)
        )

        let editorCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.section.editing_toolbar"),
                subtitle: L10n.tr("settings.notes.editing_toolbar.subtitle"),
                control: customizeToolbarButton
            ),
        ])

        return [
            vaultCard,
            makeSectionCaption(L10n.tr("settings.caption.obsidian")),
            obsidianCard,
            makeSectionCaption(L10n.tr("settings.caption.editor")),
            editorCard,
            makeSectionCaption(L10n.tr("settings.caption.templates")),
            templateCard,
            makeSectionCaption(L10n.tr("settings.caption.local_recordings")),
            recordingsCard,
        ]
    }

    @objc private func handleOpenEditingToolbarSection() {
        selectSection(.editingToolbar)
    }

    // MARK: - Editing Toolbar Section

    private func buildEditingToolbarSection() -> [NSView] {
        let prefs = settings.editingToolbarPreferences

        let modeSeg = NSSegmentedControl(
            labels: EditingToolbarMode.allCases.map(\.displayTitle),
            trackingMode: .selectOne,
            target: self,
            action: #selector(handleEditingToolbarModeSegmentedChanged(_:))
        )
        modeSeg.controlSize = .regular
        modeSeg.setContentHuggingPriority(.required, for: .horizontal)
        editingToolbarModeSegmented = modeSeg

        let modeSubtitle = makeSingleLineLabel(
            prefs.mode.modeDescription,
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        editingToolbarModeSubtitleLabel = modeSubtitle

        let floatingInTopSwitch = makeSwitch(
            isOn: prefs.alsoShowFloatingOnSelection,
            action: #selector(handleEditingToolbarFloatingInTopChanged(_:))
        )
        editingToolbarFloatingInTopSwitch = floatingInTopSwitch

        let highlightPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        highlightPopUp.controlSize = .regular
        highlightPopUp.target = self
        highlightPopUp.action = #selector(handleEditingToolbarDefaultHighlightChanged(_:))
        highlightPopUp.widthAnchor.constraint(greaterThanOrEqualToConstant: 170).isActive = true
        highlightPopUp.setContentHuggingPriority(.required, for: .horizontal)
        for color in ObsidianMarkdownEngine.HighlightColor.allCases {
            let item = NSMenuItem(
                title: ToolbarHighlightSwatches.displayName(for: color),
                action: nil,
                keyEquivalent: ""
            )
            item.representedObject = color.rawValue
            item.image = ToolbarHighlightSwatches.swatchImage(color: ToolbarHighlightSwatches.color(for: color))
            highlightPopUp.menu?.addItem(item)
        }
        editingToolbarDefaultHighlightPopUp = highlightPopUp

        let behaviorCard = makeCard(rows: [
            makeRowWithSubtitleView(
                title: L10n.tr("settings.toolbar.position.title"),
                subtitleView: modeSubtitle,
                control: modeSeg
            ),
            makeRow(
                title: L10n.tr("settings.toolbar.floating_on_selection.title"),
                subtitle: L10n.tr("settings.toolbar.floating_on_selection.subtitle"),
                control: floatingInTopSwitch
            ),
            makeRow(
                title: L10n.tr("settings.toolbar.default_highlight.title"),
                subtitle: L10n.tr("settings.toolbar.default_highlight.subtitle"),
                control: highlightPopUp
            ),
        ])

        let groupSpecs: [(tag: Int, title: String, subtitle: String)] = [
            (0, L10n.tr("settings.toolbar.group.undo_redo.title"), L10n.tr("settings.toolbar.group.undo_redo.subtitle")),
            (1, L10n.tr("settings.toolbar.group.headings.title"), L10n.tr("settings.toolbar.group.headings.subtitle")),
            (2, L10n.tr("settings.toolbar.group.inline.title"), L10n.tr("settings.toolbar.group.inline.subtitle")),
            (3, L10n.tr("settings.toolbar.group.lists.title"), L10n.tr("settings.toolbar.group.lists.subtitle")),
            (4, L10n.tr("settings.toolbar.group.blocks.title"), L10n.tr("settings.toolbar.group.blocks.subtitle")),
        ]

        var groupRows: [NSView] = []
        for spec in groupSpecs {
            let toggle = makeSwitch(isOn: true, action: #selector(handleEditingToolbarGroupSwitchChanged(_:)))
            toggle.tag = spec.tag
            editingToolbarGroupSwitches[spec.tag] = toggle
            groupRows.append(makeRow(title: spec.title, subtitle: spec.subtitle, control: toggle))
        }
        let groupsCard = makeCard(rows: groupRows)

        let resetBtn = makeActionButton(
            title: L10n.tr("settings.shortcuts.reset_defaults"),
            action: #selector(handleResetEditingToolbarPreferences)
        )
        let defaultsCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.toolbar.reset.title"),
                subtitle: L10n.tr("settings.toolbar.reset.subtitle"),
                control: resetBtn
            ),
        ])

        syncEditingToolbarControls()

        return [
            makeSectionCaption(L10n.tr("settings.caption.position_behavior")),
            behaviorCard,
            makeSectionCaption(L10n.tr("settings.caption.visible_toolbar_groups")),
            groupsCard,
            makeSectionCaption(L10n.tr("settings.caption.defaults")),
            defaultsCard,
        ]
    }

    private func syncEditingToolbarControls() {
        let prefs = settings.editingToolbarPreferences
        if let idx = EditingToolbarMode.allCases.firstIndex(of: prefs.mode) {
            editingToolbarModeSegmented?.selectedSegment = idx
        }
        editingToolbarModeSubtitleLabel?.stringValue = prefs.mode.modeDescription
        editingToolbarFloatingInTopSwitch?.state = prefs.alsoShowFloatingOnSelection ? .on : .off
        editingToolbarFloatingInTopSwitch?.isEnabled = (prefs.mode == .top)
        if let idx = ObsidianMarkdownEngine.HighlightColor.allCases.firstIndex(where: { $0.rawValue == prefs.defaultHighlightColorRaw }) {
            editingToolbarDefaultHighlightPopUp?.selectItem(at: idx)
        }
        let values = [
            prefs.showUndoRedoGroup,
            prefs.showHeadingsGroup,
            prefs.showInlineFormatGroup,
            prefs.showListsGroup,
            prefs.showBlocksInsertGroup,
        ]
        for (index, value) in values.enumerated() {
            editingToolbarGroupSwitches[index]?.state = value ? .on : .off
        }
    }

    private func commitEditingToolbarPreferences(_ prefs: EditingToolbarPreferences) {
        settings.editingToolbarPreferences = prefs
        syncEditingToolbarControls()
        actions.onEditingToolbarPreferencesChanged(prefs)
    }

    @objc private func handleEditingToolbarModeSegmentedChanged(_ sender: NSSegmentedControl) {
        let modes = EditingToolbarMode.allCases
        let idx = sender.selectedSegment
        guard idx >= 0, idx < modes.count else { return }
        var prefs = settings.editingToolbarPreferences
        prefs.mode = modes[idx]
        commitEditingToolbarPreferences(prefs)
    }

    @objc private func handleEditingToolbarFloatingInTopChanged(_ sender: NSSwitch) {
        var prefs = settings.editingToolbarPreferences
        prefs.alsoShowFloatingOnSelection = (sender.state == .on)
        commitEditingToolbarPreferences(prefs)
    }

    @objc private func handleEditingToolbarDefaultHighlightChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String else { return }
        var prefs = settings.editingToolbarPreferences
        prefs.defaultHighlightColorRaw = raw
        commitEditingToolbarPreferences(prefs)
    }

    @objc private func handleEditingToolbarGroupSwitchChanged(_ sender: NSSwitch) {
        let isOn = (sender.state == .on)
        var prefs = settings.editingToolbarPreferences
        switch sender.tag {
        case 0: prefs.showUndoRedoGroup = isOn
        case 1: prefs.showHeadingsGroup = isOn
        case 2: prefs.showInlineFormatGroup = isOn
        case 3: prefs.showListsGroup = isOn
        case 4: prefs.showBlocksInsertGroup = isOn
        default: return
        }
        commitEditingToolbarPreferences(prefs)
    }

    @objc private func handleResetEditingToolbarPreferences() {
        commitEditingToolbarPreferences(EditingToolbarPreferences())
    }

    // MARK: - Markdown Guide Section

    private func buildMarkdownGuideSection() -> [NSView] {
        let modesCard = makeCard(rows: [
            makeGuideRow(
                title: "Live Preview",
                description: "Hides syntax markers off the active line and reveals them as soon as your cursor enters.",
                syntax: "Live"
            ),
            makeGuideRow(
                title: "Source Mode",
                description: "Shows all raw Markdown syntax while keeping colors and typography styled. Toggle via the chip or shortcut.",
                syntax: "⌘⇧M"
            ),
            makeGuideRow(
                title: "Slash Commands",
                description: "Type / at line start or after a space to insert headings, callouts, tables, math, code, or timestamps.",
                syntax: "/"
            ),
            makeGuideRow(
                title: "Wikilink Autocomplete",
                description: "Type [[ to search and link any existing lecture note in your library.",
                syntax: "[["
            ),
            makeGuideRow(
                title: "Editing Toolbar",
                description: "One-click formatting bar with Top Bar, Following Selection (floating pill), or Hidden modes.",
                syntax: "Settings"
            ),
        ])

        let inlineCard = makeCard(rows: [
            makeGuideRow(
                title: "Bold & Italic",
                description: "Wrap text with asterisks or underscores (⌘B / ⌘I). snake_case identifiers stay unstyled.",
                syntax: "**bold** *italic*"
            ),
            makeGuideRow(
                title: "Bold Italic & Strike",
                description: "Combine emphasis or strike through text (⌘⇧X).",
                syntax: "***both*** ~~del~~"
            ),
            makeGuideRow(
                title: "Highlights (6 Colors)",
                description: "Default yellow highlight (⌘⇧H), or add 🔴 🟠 🟡 🟢 🔵 🟣 right after == for color tints.",
                syntax: "==text=="
            ),
            makeGuideRow(
                title: "Inline Code",
                description: "Monospaced code pill (⌘E or ⌘`). Use double backticks to include a literal backtick.",
                syntax: "`code`"
            ),
            makeGuideRow(
                title: "Inline Math",
                description: "LaTeX math pill; underscores and asterisks inside $…$ never trigger italic.",
                syntax: "$x_i + y_j$"
            ),
            makeGuideRow(
                title: "Comments",
                description: "Muted note visible while editing; works inline or as a multi-line %% block.",
                syntax: "%%comment%%"
            ),
            makeGuideRow(
                title: "Escape Characters",
                description: "Prefix any Markdown symbol with a backslash to display it literally.",
                syntax: "\\* \\# \\_"
            ),
        ])

        let blocksCard = makeCard(rows: [
            makeGuideRow(
                title: "Headings",
                description: "Six levels from H1 (#) to H6 (######) with automatic spacing.",
                syntax: "# Heading"
            ),
            makeGuideRow(
                title: "Lists & Nesting",
                description: "Use -, *, + or 1. / 1). Enter continues, empty Enter exits, Tab/⇧Tab indents, ⇧Enter soft-breaks.",
                syntax: "- item · 1. item"
            ),
            makeGuideRow(
                title: "Task Checklists",
                description: "Click any box to toggle, or press ⌘L. Supports [ ], [x], [-], [?], [>], and [!].",
                syntax: "- [ ] task"
            ),
            makeGuideRow(
                title: "Callouts (13 Types)",
                description: "Supports note, tip, info, warning, question, success, danger, bug, example, quote, abstract, todo, and failure. Add + or - to fold; right-click to change type.",
                syntax: "> [!tip] Title"
            ),
            makeGuideRow(
                title: "Blockquotes & Dividers",
                description: "Indent quotes with > (nestable) and insert horizontal dividers with ---, ***, or ___.",
                syntax: "> quote · ---"
            ),
            makeGuideRow(
                title: "Code & Math Blocks",
                description: "Fenced code blocks (triple backtick auto-closes; supports language tags & nested fences) and display math.",
                syntax: "```swift · $$"
            ),
            makeGuideRow(
                title: "Pipe Tables",
                description: "Supports :-- / :---: / --: column alignment and \\| escaping. Tab/⇧Tab jumps cells and appends new rows.",
                syntax: "| A | B |"
            ),
            makeGuideRow(
                title: "YAML Frontmatter",
                description: "Start line 1 with --- … --- to display a clean Properties header block.",
                syntax: "---"
            ),
        ])

        let linksCard = makeCard(rows: [
            makeGuideRow(
                title: "Wikilinks & Embeds",
                description: "Link lectures or add custom aliases. ⌘-click opens the matching lecture or falls back to Obsidian.",
                syntax: "[[Note|Alias]]"
            ),
            makeGuideRow(
                title: "External Links & Smart Paste",
                description: "Press ⌘K to insert a link, or paste a URL directly over selected text to wrap it automatically.",
                syntax: "[text](url)"
            ),
            makeGuideRow(
                title: "Tags",
                description: "Single or nested tags (pure numbers like #1984 are ignored). ⌘-click filters the Spaces sidebar.",
                syntax: "#course/ml"
            ),
            makeGuideRow(
                title: "Footnotes",
                description: "Inline superscript reference paired with a definition line anywhere in the note.",
                syntax: "[^1] · [^1]:"
            ),
            makeGuideRow(
                title: "Audio Timestamps",
                description: "Press ⌘T while recording to drop a timestamp; ⌘-click any timestamp to seek audio playback.",
                syntax: "[04:12]"
            ),
        ])

        let smartTypingCard = makeCard(rows: [
            makeGuideRow(
                title: "Auto-Pair & Wrap Selection",
                description: "Typing *, `, ~, =, [, (, {, \", $ auto-pairs or wraps selected text; Backspace deletes empty pairs.",
                syntax: "() [] {}"
            ),
            makeGuideRow(
                title: "Line Operations",
                description: "Delete line (⌘⇧K), move lines up/down (⌥↑ / ⌥↓), or copy/cut current line with no selection (⌘C / ⌘X).",
                syntax: "⌘⇧K · ⌥↑↓"
            ),
            makeGuideRow(
                title: "Context Menu",
                description: "Right-click in Notes for Format, Insert, Change Callout Type, and Live/Source mode switching.",
                syntax: "Right-click"
            ),
        ])

        return [
            modesCard,
            makeSectionCaption("INLINE FORMATTING"),
            inlineCard,
            makeSectionCaption("BLOCKS & STRUCTURE"),
            blocksCard,
            makeSectionCaption("LINKS, TAGS & AUDIO"),
            linksCard,
            makeSectionCaption("SMART TYPING"),
            smartTypingCard,
        ]
    }

    private func makeGuideRow(
        title: String,
        description: String,
        syntax: String
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            title,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        let descLabel = NSTextField(wrappingLabelWithString: description)
        descLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        descLabel.textColor = .secondaryLabelColor
        descLabel.lineBreakMode = .byWordWrapping
        descLabel.isSelectable = false
        descLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        descLabel.translatesAutoresizingMaskIntoConstraints = false

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(descLabel)

        let badge = SettingsBadgeView(
            text: syntax,
            background: MainWindowTheme.bgChip,
            foreground: .labelColor,
            border: MainWindowTheme.borderSubtle,
            monospaced: true
        )
        badge.setContentHuggingPriority(.required, for: .horizontal)
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)
        badge.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(textStack)
        row.addSubview(badge)

        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -14),

            badge.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            badge.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    // MARK: - Shortcuts Section

    private func buildShortcutsSection() -> [NSView] {
        let conflicts = currentState?.hotKeyConflicts ?? HotKeyConflictState(
            scratchpadConflict: false,
            pauseConflict: false,
            stopConflict: false
        )

        let hotKeyRows: [NSView] = [
            makeHotKeyRow(
                slot: .scratchpad,
                title: L10n.tr("settings.shortcuts.floating_scratchpad.title"),
                subtitle: L10n.tr("settings.shortcuts.floating_scratchpad.subtitle"),
                binding: settings.scratchpadHotKey,
                conflict: conflicts.scratchpadConflict
            ),
            makeHotKeyRow(
                slot: .pause,
                title: L10n.tr("settings.shortcuts.pause_resume.title"),
                subtitle: L10n.tr("settings.shortcuts.active_while_recording"),
                binding: settings.pauseHotKey,
                conflict: conflicts.pauseConflict
            ),
            makeHotKeyRow(
                slot: .stop,
                title: L10n.tr("settings.shortcuts.stop_recording.title"),
                subtitle: L10n.tr("settings.shortcuts.active_while_recording"),
                binding: settings.stopHotKey,
                conflict: conflicts.stopConflict
            ),
        ]

        let globalCard = makeCard(rows: hotKeyRows)

        let warningLabel = makeSingleLineLabel(
            shortcutWarningMessage ?? "",
            font: .systemFont(ofSize: 11.5, weight: .medium),
            color: MainWindowTheme.stateWarning
        )
        warningLabel.isHidden = (shortcutWarningMessage == nil)
        shortcutWarningLabel = warningLabel

        let resetBtn = makeActionButton(
            title: L10n.tr("settings.shortcuts.reset_defaults"),
            action: #selector(handleResetHotKeys)
        )

        let footerRow = NSStackView()
        footerRow.orientation = .horizontal
        footerRow.alignment = .centerY
        footerRow.translatesAutoresizingMaskIntoConstraints = false
        footerRow.addArrangedSubview(warningLabel)
        footerRow.addArrangedSubview(NSView())
        footerRow.addArrangedSubview(resetBtn)

        let inAppShortcuts: [(title: String, keys: String)] = [
            (L10n.tr("menu.file.new_lecture"), "⌘N"),
            (L10n.tr("settings.shortcuts.in_app.export"), "⇧⌘E"),
            (L10n.tr("settings.shortcuts.in_app.find"), "⌘F"),
            (L10n.tr("menu.view.toggle_sidebar"), "⌘S"),
            (L10n.tr("menu.view.toggle_summary"), "⌥⌘T"),
            (L10n.tr("settings.shortcuts.pause_resume.title"), "⌘⇧P"),
            (L10n.tr("settings.shortcuts.stop_recording.title"), "⌘⇧S"),
            (L10n.tr("settings.shortcuts.in_app.insert_timestamp"), "⌘T"),
            (L10n.tr("settings.window.title"), "⌘,"),
            (L10n.tr("settings.shortcuts.in_app.hide_window"), "⌘W"),
            (L10n.tr("settings.shortcuts.in_app.quit"), "⌘Q"),
        ]

        let inAppRows = inAppShortcuts.map { item -> NSView in
            let badge = SettingsBadgeView(
                text: item.keys,
                background: MainWindowTheme.bgChip,
                foreground: .labelColor,
                border: MainWindowTheme.borderSubtle,
                monospaced: true
            )
            return makeRow(title: item.title, subtitle: nil, control: badge, compact: true)
        }
        let inAppCard = makeCard(rows: inAppRows)

        let markdownShortcuts: [(title: String, keys: String)] = [
            (L10n.tr("settings.shortcuts.md.toggle_mode"), "⌘⇧M"),
            (L10n.tr("settings.shortcuts.md.bold"), "⌘B"),
            (L10n.tr("settings.shortcuts.md.italic"), "⌘I"),
            (L10n.tr("settings.shortcuts.md.inline_code"), "⌘E / ⌘`"),
            (L10n.tr("settings.shortcuts.md.highlight"), "⌘⇧H"),
            (L10n.tr("settings.shortcuts.md.strikethrough"), "⌘⇧X"),
            (L10n.tr("settings.shortcuts.md.insert_link"), "⌘K"),
            (L10n.tr("settings.shortcuts.md.toggle_task"), "⌘L"),
            (L10n.tr("settings.shortcuts.md.delete_line"), "⌘⇧K"),
            (L10n.tr("settings.shortcuts.md.move_line"), "⌥↑ / ⌥↓"),
            (L10n.tr("settings.shortcuts.md.slash_wikilinks"), "/ · [["),
        ]

        let markdownRows = markdownShortcuts.map { item -> NSView in
            let badge = SettingsBadgeView(
                text: item.keys,
                background: MainWindowTheme.bgChip,
                foreground: .labelColor,
                border: MainWindowTheme.borderSubtle,
                monospaced: true
            )
            return makeRow(title: item.title, subtitle: nil, control: badge, compact: true)
        }
        let markdownCard = makeCard(rows: markdownRows)

        return [
            globalCard,
            footerRow,
            makeSectionCaption(L10n.tr("settings.caption.in_app_shortcuts")),
            inAppCard,
            makeSectionCaption(L10n.tr("settings.caption.markdown_editor")),
            markdownCard,
        ]
    }

    private func makeHotKeyRow(
        slot: HotKeySlot,
        title: String,
        subtitle: String,
        binding: HotKeyBinding,
        conflict: Bool
    ) -> NSView {
        let toggle = makeSwitch(isOn: binding.enabled, action: #selector(handleHotKeySwitchChanged(_:)))
        toggle.tag = slotTag(slot)
        hotKeySwitches[slot] = toggle

        let recorder = HotKeyRecorderControl(binding: binding)
        recorder.onWillBeginRecording = { [weak self, weak recorder] in
            guard let self else { return }
            for other in self.hotKeyRecorders.values where other !== recorder {
                other.stopRecording()
            }
        }
        recorder.isDuplicateProvider = { [weak self] candidate in
            guard let self else { return false }
            return HotKeyRecorderControl.isDuplicate(binding: candidate, for: slot, in: self.settings)
        }
        recorder.onCaptured = { [weak self] captured in
            self?.handleHotKeyCaptured(captured, for: slot)
        }
        recorder.onValidationFailure = { [weak self] failure in
            self?.handleHotKeyValidationFailure(failure)
        }
        hotKeyRecorders[slot] = recorder

        let status = hotKeyStatusPresentation(enabled: binding.enabled, conflict: conflict)
        let badge = SettingsBadgeView(
            text: status.text,
            background: status.background,
            foreground: status.foreground
        )
        hotKeyBadges[slot] = badge

        let controls = NSStackView(views: [badge, recorder, toggle])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.spacing = 6
        controls.setContentHuggingPriority(.required, for: .horizontal)

        return makeRow(title: title, subtitle: subtitle, control: controls)
    }

    // MARK: - Engines Section

    private func buildEnginesSection() -> [NSView] {
        // 1. Active Local Engine + Lifecycle
        let rowsContainer = NSStackView()
        rowsContainer.orientation = .vertical
        rowsContainer.alignment = .leading
        rowsContainer.spacing = 0
        rowsContainer.translatesAutoresizingMaskIntoConstraints = false
        engineRowsContainer = rowsContainer

        let serverCard = SettingsThemedSurfaceView(
            fill: MainWindowTheme.bgDrawer,
            border: MainWindowTheme.borderSubtle,
            borderWidth: 1,
            cornerRadius: 10
        )
        serverCard.addSubview(rowsContainer)
        NSLayoutConstraint.activate([
            rowsContainer.leadingAnchor.constraint(equalTo: serverCard.leadingAnchor),
            rowsContainer.trailingAnchor.constraint(equalTo: serverCard.trailingAnchor),
            rowsContainer.topAnchor.constraint(equalTo: serverCard.topAnchor),
            rowsContainer.bottomAnchor.constraint(equalTo: serverCard.bottomAnchor),
        ])

        populateEngineRows(in: rowsContainer, state: currentState?.engineState)

        let captionLabel = makeSingleLineLabel(
            engineCaptionText(for: currentState?.engineState),
            font: .systemFont(ofSize: 12, weight: .regular),
            color: .secondaryLabelColor
        )
        engineStatusSubtitleLabel = captionLabel

        let stopBtn = makeActionButton(title: L10n.tr("settings.engines.stop_servers"), action: #selector(handleStopServers))
        stopBtn.isEnabled = (currentState?.engineState.canStopServers ?? false)
            && !(currentState?.engineState.isStopping ?? false)
        engineStopButton = stopBtn

        let stopBar = NSStackView()
        stopBar.orientation = .horizontal
        stopBar.alignment = .centerY
        stopBar.translatesAutoresizingMaskIntoConstraints = false
        stopBar.addArrangedSubview(captionLabel)
        stopBar.addArrangedSubview(NSView())
        stopBar.addArrangedSubview(stopBtn)

        let quitSwitch = makeSwitch(
            isOn: currentState?.engineState.stopOnQuit ?? settings.stopServersOnQuit,
            action: #selector(handleStopOnQuitChanged(_:))
        )
        stopOnQuitSwitch = quitSwitch

        let idlePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        idlePopup.controlSize = .regular
        idlePopup.target = self
        idlePopup.action = #selector(handleIdleTimeoutChanged(_:))
        idlePopup.setContentHuggingPriority(.required, for: .horizontal)
        for option in Self.idleTimeoutOptions {
            let item = NSMenuItem(title: option.title, action: nil, keyEquivalent: "")
            item.representedObject = option.seconds
            idlePopup.menu?.addItem(item)
        }
        selectDoubleItem(in: idlePopup, value: settings.serverIdleTimeoutSeconds)

        let behaviorCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.engines.stop_on_quit.title"),
                subtitle: L10n.tr("settings.engines.stop_on_quit.subtitle"),
                control: quitSwitch
            ),
            makeRow(
                title: L10n.tr("settings.engines.idle_auto_stop.title"),
                subtitle: L10n.tr("settings.engines.idle_auto_stop.subtitle"),
                control: idlePopup
            ),
        ])

        // 2. Per-Language ASR Models
        let langModelsContainer = NSStackView()
        langModelsContainer.orientation = .vertical
        langModelsContainer.alignment = .leading
        langModelsContainer.spacing = 0
        langModelsContainer.translatesAutoresizingMaskIntoConstraints = false
        languageModelsContainer = langModelsContainer

        let langModelsCard = SettingsThemedSurfaceView(
            fill: MainWindowTheme.bgDrawer,
            border: MainWindowTheme.borderSubtle,
            borderWidth: 1,
            cornerRadius: 10
        )
        langModelsCard.addSubview(langModelsContainer)
        NSLayoutConstraint.activate([
            langModelsContainer.leadingAnchor.constraint(equalTo: langModelsCard.leadingAnchor),
            langModelsContainer.trailingAnchor.constraint(equalTo: langModelsCard.trailingAnchor),
            langModelsContainer.topAnchor.constraint(equalTo: langModelsCard.topAnchor),
            langModelsContainer.bottomAnchor.constraint(equalTo: langModelsCard.bottomAnchor),
        ])
        rebuildPerLanguageModelRows(in: langModelsContainer)

        let manageLangsBtn = makeActionButton(
            title: L10n.tr("settings.engines.manage_languages"),
            action: #selector(handleOpenManageLanguages)
        )
        let langHeaderBar = NSStackView()
        langHeaderBar.orientation = .horizontal
        langHeaderBar.alignment = .centerY
        langHeaderBar.translatesAutoresizingMaskIntoConstraints = false
        langHeaderBar.addArrangedSubview(makeSectionCaption(L10n.tr("settings.caption.per_language_asr")))
        langHeaderBar.addArrangedSubview(NSView())
        langHeaderBar.addArrangedSubview(manageLangsBtn)

        // 3. Live Preview
        let liveSwitch = makeSwitch(
            isOn: settings.useFastLocalModelForLivePreview,
            action: #selector(handleFastLivePreviewSwitchChanged(_:))
        )
        fastLivePreviewSwitch = liveSwitch

        let livePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        livePopup.controlSize = .regular
        livePopup.target = self
        livePopup.action = #selector(handleFastLivePreviewModelChanged(_:))
        livePopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 210).isActive = true
        livePopup.setContentHuggingPriority(.required, for: .horizontal)
        fastLivePreviewPopUp = livePopup
        populateFastLivePreviewPopUp(livePopup)
        livePopup.isEnabled = settings.useFastLocalModelForLivePreview

        let livePreviewCard = makeCard(rows: [
            makeRow(
                title: L10n.tr("settings.engines.fast_live.title"),
                subtitle: L10n.tr("settings.engines.fast_live.subtitle"),
                control: liveSwitch
            ),
            makeRow(
                title: L10n.tr("settings.engines.fast_model.title"),
                subtitle: L10n.tr("settings.engines.fast_model.subtitle"),
                control: livePopup
            ),
        ])

        // 4. Local Models
        let localModelsHeaderBar = NSStackView()
        localModelsHeaderBar.orientation = .horizontal
        localModelsHeaderBar.alignment = .centerY
        localModelsHeaderBar.translatesAutoresizingMaskIntoConstraints = false
        let addHFButton = makeActionButton(title: L10n.tr("settings.engines.add_hf"), action: #selector(handleOpenAddHuggingFaceModel))
        addHFButton.controlSize = .small
        localModelsHeaderBar.addArrangedSubview(makeSectionCaption(L10n.tr("settings.caption.local_models")))
        localModelsHeaderBar.addArrangedSubview(NSView())
        localModelsHeaderBar.addArrangedSubview(addHFButton)

        let localContainer = NSStackView()
        localContainer.orientation = .vertical
        localContainer.alignment = .leading
        localContainer.spacing = 0
        localContainer.translatesAutoresizingMaskIntoConstraints = false
        localModelsContainer = localContainer

        let localModelsCard = SettingsThemedSurfaceView(
            fill: MainWindowTheme.bgDrawer,
            border: MainWindowTheme.borderSubtle,
            borderWidth: 1,
            cornerRadius: 10
        )
        localModelsCard.addSubview(localContainer)
        NSLayoutConstraint.activate([
            localContainer.leadingAnchor.constraint(equalTo: localModelsCard.leadingAnchor),
            localContainer.trailingAnchor.constraint(equalTo: localModelsCard.trailingAnchor),
            localContainer.topAnchor.constraint(equalTo: localModelsCard.topAnchor),
            localContainer.bottomAnchor.constraint(equalTo: localModelsCard.bottomAnchor),
        ])
        rebuildLocalModelRows(in: localContainer)

        // 5. Cloud API Keys (BYOK)
        let cloudRows = CloudASRProvider.allCases.map { makeCloudProviderRow($0) }
        let cloudCard = makeCard(rows: cloudRows)

        return [
            makeSectionCaption(L10n.tr("settings.caption.active_local_engine")),
            serverCard,
            stopBar,
            behaviorCard,
            langHeaderBar,
            langModelsCard,
            makeSectionCaption(L10n.tr("settings.caption.live_preview")),
            livePreviewCard,
            localModelsHeaderBar,
            localModelsCard,
            makeSectionCaption(L10n.tr("settings.caption.cloud_api_keys")),
            cloudCard,
        ]
    }

    private func populateEngineRows(in container: NSStackView, state: EnginePopoverState?) {
        for view in container.arrangedSubviews {
            container.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let runningServers = state?.servers.filter(\.running) ?? []
        if runningServers.isEmpty {
            let dot = SettingsStatusDotView(diameter: 8, color: .tertiaryLabelColor)
            let badge = SettingsBadgeView(
                text: L10n.tr("settings.engines.badge.idle"),
                background: MainWindowTheme.bgChip,
                foreground: .secondaryLabelColor
            )
            let row = makeRowWithLeadingDot(
                dot: dot,
                title: L10n.tr("settings.engines.idle_title"),
                subtitle: L10n.tr("settings.engines.idle_subtitle"),
                control: badge
            )
            container.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
            return
        }

        for (idx, server) in runningServers.enumerated() {
            if idx > 0 {
                let divider = SettingsHairlineView()
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                container.addArrangedSubview(divider)
                divider.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
            }

            let dot = SettingsStatusDotView(diameter: 8, color: MainWindowTheme.stateSaved)
            let subtitle = L10n.tr("settings.engines.running_subtitle", server.port, Self.formatRAM(rssMB: server.rssMB))
            let badge = SettingsBadgeView(
                text: L10n.tr("settings.engines.badge.running"),
                background: MainWindowTheme.stateSaved.withAlphaComponent(0.16),
                foreground: MainWindowTheme.stateSaved
            )
            let row = makeRowWithLeadingDot(dot: dot, title: server.name, subtitle: subtitle, control: badge)
            container.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
        }
    }

    private func resolvedAllLanguages() -> [ASRLanguageSpec] {
        let langs = currentState?.allLanguages ?? []
        return langs.isEmpty ? ASRModelCatalog.shared.languages : langs
    }

    private func resolvedPinnedLanguageIDs() -> [String] {
        let pinned = currentState?.pinnedLanguageIDs ?? settings.pinnedLanguageIDs
        let all = resolvedAllLanguages()
        var result: [String] = []
        for raw in pinned {
            let norm = ASRModelCatalog.shared.normalizedLanguageID(raw)
            if all.contains(where: { $0.id == norm }), !result.contains(norm) {
                result.append(norm)
            }
        }
        if result.isEmpty, let first = all.first?.id {
            result.append(first)
        }
        return result
    }

    private func rebuildPerLanguageModelRows(in container: NSStackView) {
        for view in container.arrangedSubviews {
            container.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        languageModelPopUps.removeAll()
        languageModelRowViews.removeAll()

        let allLangs = resolvedAllLanguages()
        let pinnedIDs = resolvedPinnedLanguageIDs()
        renderedPinnedLanguageIDs = pinnedIDs

        for (idx, langID) in pinnedIDs.enumerated() {
            guard let lang = allLangs.first(where: { $0.id == langID }) else { continue }
            if idx > 0 {
                let divider = SettingsHairlineView()
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                container.addArrangedSubview(divider)
                divider.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
            }

            let popup = NSPopUpButton(frame: .zero, pullsDown: false)
            popup.controlSize = .regular
            popup.identifier = NSUserInterfaceItemIdentifier(lang.id)
            popup.target = self
            popup.action = #selector(handleModelChangedForLanguage(_:))
            popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 245).isActive = true
            popup.setContentHuggingPriority(.required, for: .horizontal)
            populateLanguageModelPopUp(popup, for: lang.id)
            languageModelPopUps[lang.id] = popup

            let subtitle = lang.id == "auto" ? "Automatic language detection" : lang.id.replacingOccurrences(of: "_", with: "-")
            let row = makeRow(title: lang.title, subtitle: subtitle, control: popup, compact: true)

            let progressBar = NSProgressIndicator()
            progressBar.style = .bar
            progressBar.isIndeterminate = false
            progressBar.minValue = 0
            progressBar.maxValue = 1
            progressBar.doubleValue = 0
            progressBar.controlSize = .small
            progressBar.translatesAutoresizingMaskIntoConstraints = false
            progressBar.widthAnchor.constraint(equalToConstant: 160).isActive = true

            let progressLabel = makeSingleLineLabel("", font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
            progressLabel.lineBreakMode = .byTruncatingMiddle

            let cancelButton = makeActionButton(title: L10n.tr("common.cancel"), action: #selector(handleCancelModelDownloadClicked(_:)))
            cancelButton.controlSize = .small
            cancelButton.setContentHuggingPriority(.required, for: .horizontal)

            let progressRow = NSStackView(views: [progressBar, progressLabel, NSView(), cancelButton])
            progressRow.orientation = .horizontal
            progressRow.alignment = .centerY
            progressRow.spacing = 8
            progressRow.translatesAutoresizingMaskIntoConstraints = false
            progressRow.edgeInsets = NSEdgeInsets(top: 0, left: Self.rowHorizontalPadding, bottom: 10, right: Self.rowHorizontalPadding)
            progressRow.isHidden = true

            let errorLabel = NSTextField(wrappingLabelWithString: "")
            errorLabel.font = .systemFont(ofSize: 11)
            errorLabel.textColor = MainWindowTheme.stateRecording
            errorLabel.translatesAutoresizingMaskIntoConstraints = false
            errorLabel.isHidden = true

            let errorContainer = NSStackView(views: [errorLabel])
            errorContainer.orientation = .horizontal
            errorContainer.alignment = .centerY
            errorContainer.translatesAutoresizingMaskIntoConstraints = false
            errorContainer.edgeInsets = NSEdgeInsets(top: 0, left: Self.rowHorizontalPadding, bottom: 8, right: Self.rowHorizontalPadding)
            errorContainer.isHidden = true

            let wrapper = NSStackView(views: [row, progressRow, errorContainer])
            wrapper.orientation = .vertical
            wrapper.alignment = .leading
            wrapper.spacing = 0
            wrapper.translatesAutoresizingMaskIntoConstraints = false
            container.addArrangedSubview(wrapper)

            NSLayoutConstraint.activate([
                wrapper.widthAnchor.constraint(equalTo: container.widthAnchor),
                row.widthAnchor.constraint(equalTo: wrapper.widthAnchor),
                progressRow.widthAnchor.constraint(equalTo: wrapper.widthAnchor),
                errorContainer.widthAnchor.constraint(equalTo: wrapper.widthAnchor),
            ])

            let views = LanguageModelRowViews(
                languageID: lang.id,
                popup: popup,
                progressRow: progressRow,
                progressBar: progressBar,
                progressLabel: progressLabel,
                cancelButton: cancelButton,
                errorLabel: errorLabel
            )
            languageModelRowViews[lang.id] = views
            updateLanguageModelRow(views, state: currentState)
        }
    }

    private func selectedModelIDForLanguageRow(_ languageID: String, appleLocales: Set<String>) -> String {
        settings.selectedModelID(for: languageID)
            ?? ASRModelCatalog.shared.language(id: languageID)?.defaultModelId
            ?? ASRModelCatalog.shared.resolveEffectiveFinalModel(
                for: languageID,
                settings: settings,
                appleSupportedLocales: appleLocales
            ).id
    }

    private func updateLanguageModelRow(_ views: LanguageModelRowViews, state: SettingsViewState?) {
        let appleLocales = state?.appleSupportedLocales ?? []
        let modelID = selectedModelIDForLanguageRow(views.languageID, appleLocales: appleLocales)
        let progress = state?.modelDownloadStates[modelID] ?? .idle(modelID: modelID)
        let errorContainer = views.errorLabel.superview

        switch progress.phase {
        case .downloading:
            views.progressRow.isHidden = false
            views.errorLabel.isHidden = true
            errorContainer?.isHidden = true
            views.progressBar.isIndeterminate = false
            views.progressBar.doubleValue = progress.fractionCompleted
            let pct = Int((progress.fractionCompleted * 100.0).rounded())
            if progress.totalBytes > 0 {
                let doneStr = ByteCountFormatter.string(fromByteCount: progress.bytesDownloaded, countStyle: .file)
                let totalStr = ByteCountFormatter.string(fromByteCount: progress.totalBytes, countStyle: .file)
                views.progressLabel.stringValue = "Downloading \(pct)% (\(doneStr) / \(totalStr))"
            } else {
                views.progressLabel.stringValue = "Downloading \(pct)%…"
            }
            views.cancelButton.identifier = NSUserInterfaceItemIdentifier(modelID)

        case .verifying:
            views.progressRow.isHidden = false
            views.errorLabel.isHidden = true
            errorContainer?.isHidden = true
            views.progressBar.isIndeterminate = false
            views.progressBar.doubleValue = 1.0
            views.progressLabel.stringValue = "Verifying SHA-256…"
            views.cancelButton.identifier = NSUserInterfaceItemIdentifier(modelID)

        case .failed(let message):
            views.progressRow.isHidden = true
            views.errorLabel.isHidden = false
            errorContainer?.isHidden = false
            views.errorLabel.stringValue = message

        case .idle, .completed, .cancelled:
            views.progressRow.isHidden = true
            views.errorLabel.isHidden = true
            errorContainer?.isHidden = true
        }
    }

    private func isCloudModelReady(_ model: ASRModelSpec, configuredProviders: Set<CloudASRProvider>) -> Bool {
        guard let provider = model.cloudProvider else {
            return false
        }
        if provider == .customOpenAI {
            let hasBase = !settings.customOpenAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasModel = !settings.customOpenAIModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasBase && hasModel
        }
        return configuredProviders.contains(provider)
    }

    private func populateLanguageModelPopUp(_ popup: NSPopUpButton, for languageID: String) {
        popup.autoenablesItems = false
        popup.menu?.autoenablesItems = false
        popup.removeAllItems()
        let appleLocales = currentState?.appleSupportedLocales ?? []
        let configuredProviders = currentState?.configuredCloudProviders ?? KeychainHelper.configuredProviders()
        let compatible = ASRModelCatalog.shared.models(compatibleWith: languageID, appleSupportedLocales: appleLocales)
        let localModels = compatible.filter(\.isLocal)
        let cloudModels = compatible.filter(\.isCloud)

        func addHeader(_ title: String) {
            popup.menu?.addItem(NSMenuItem.sectionHeader(title: title))
        }

        func addModelItem(_ model: ASRModelSpec) {
            let suffix: String
            var isItemEnabled = true
            if model.isCloud {
                let ready = isCloudModelReady(model, configuredProviders: configuredProviders)
                suffix = ready ? "" : " — API key needed"
                isItemEnabled = ready
            } else if model.runtime == "apple_speech" {
                suffix = " — Installed"
            } else if let dl = currentState?.modelDownloadStates[model.id], case .downloading = dl.phase {
                let pct = Int((dl.fractionCompleted * 100.0).rounded())
                suffix = " — Downloading \(pct)%"
            } else if let dl = currentState?.modelDownloadStates[model.id], case .verifying = dl.phase {
                suffix = " — Verifying…"
            } else if ASRModelCatalog.shared.isModelInstalled(model, appleSupportedLocales: appleLocales, localeID: languageID) {
                suffix = " — Installed"
            } else if model.downloadable {
                suffix = " — Download…"
            } else {
                suffix = " — Missing"
            }

            let item = NSMenuItem(title: "\(model.name)\(suffix)", action: nil, keyEquivalent: "")
            item.representedObject = model.id
            item.isEnabled = isItemEnabled
            popup.menu?.addItem(item)
        }

        if !localModels.isEmpty {
            addHeader("Local Models")
            for model in localModels {
                addModelItem(model)
            }
        }
        if !cloudModels.isEmpty {
            if !localModels.isEmpty {
                popup.menu?.addItem(.separator())
            }
            addHeader("Cloud Models (BYOK)")
            for model in cloudModels {
                addModelItem(model)
            }
        }

        let desiredID = settings.selectedModelID(for: languageID)
            ?? ASRModelCatalog.shared.language(id: languageID)?.defaultModelId
            ?? ASRModelCatalog.shared.resolveEffectiveFinalModel(
                for: languageID,
                settings: settings,
                appleSupportedLocales: appleLocales
            ).id

        if let match = popup.menu?.items.first(where: { ($0.representedObject as? String) == desiredID }) {
            popup.select(match)
        } else if let firstEnabled = popup.menu?.items.first(where: { $0.isEnabled && $0.representedObject is String }) {
            popup.select(firstEnabled)
        }
    }

    private func populateFastLivePreviewPopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let autoItem = NSMenuItem(
            title: "Auto (Apple Speech / Fast Local Model)",
            action: nil,
            keyEquivalent: ""
        )
        autoItem.representedObject = "auto"
        popup.menu?.addItem(autoItem)

        let appleLocales = currentState?.appleSupportedLocales ?? []
        let fastModels = ASRModelCatalog.shared.livePreviewChoices()
        for model in fastModels {
            let installed = model.runtime == "apple_speech"
                || ASRModelCatalog.shared.isModelInstalled(model, appleSupportedLocales: appleLocales)
            let suffix = installed ? "" : " (Download…)"
            let item = NSMenuItem(title: "\(model.name)\(suffix)", action: nil, keyEquivalent: "")
            item.representedObject = model.id
            popup.menu?.addItem(item)
        }

        let selectedID = settings.fastLivePreviewModelID
        if let match = popup.menu?.items.first(where: { ($0.representedObject as? String) == selectedID }) {
            popup.select(match)
        } else {
            popup.selectItem(at: 0)
        }
    }

    private func resolvedLocalFileModels() -> [ASRModelSpec] {
        (currentState?.availableModels ?? ASRModelCatalog.shared.models)
            .filter { $0.isLocal && !$0.files.isEmpty }
    }

    private func rebuildLocalModelRows(in container: NSStackView) {
        for view in container.arrangedSubviews {
            container.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        localModelRowViews.removeAll()

        let localModels = resolvedLocalFileModels()
        renderedLocalModelIDs = localModels.map(\.id)

        for (idx, model) in localModels.enumerated() {
            if idx > 0 {
                let divider = SettingsHairlineView()
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                container.addArrangedSubview(divider)
                divider.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
            }
            let row = makeLocalModelRow(model)
            container.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
        }
    }

    private func makeLocalModelRow(_ model: ASRModelSpec) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 3
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            model.name,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )

        let statusLabel = makeSingleLineLabel(
            "\(model.formattedDiskSize) · \(model.summary)",
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let progressBar = NSProgressIndicator()
        progressBar.style = .bar
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.doubleValue = 0
        progressBar.controlSize = .small
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.widthAnchor.constraint(greaterThanOrEqualToConstant: 180).isActive = true

        let progressLabel = makeSingleLineLabel(
            "",
            font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            color: .secondaryLabelColor
        )
        progressLabel.lineBreakMode = .byTruncatingMiddle

        let progressRow = NSStackView(views: [progressBar, progressLabel])
        progressRow.orientation = .horizontal
        progressRow.alignment = .centerY
        progressRow.spacing = 8
        progressRow.isHidden = true

        let errorLabel = makeSingleLineLabel(
            "",
            font: .systemFont(ofSize: 11, weight: .medium),
            color: MainWindowTheme.stateRecording
        )
        errorLabel.lineBreakMode = .byTruncatingTail
        errorLabel.isHidden = true

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(statusLabel)
        textStack.addArrangedSubview(progressRow)
        textStack.addArrangedSubview(errorLabel)

        let badge = SettingsBadgeView(
            text: L10n.tr("settings.engines.badge.installed"),
            background: MainWindowTheme.stateSaved.withAlphaComponent(0.16),
            foreground: MainWindowTheme.stateSaved
        )

        let downloadButton = makeActionButton(title: L10n.tr("common.download"), action: #selector(handleDownloadModelClicked(_:)))
        downloadButton.identifier = NSUserInterfaceItemIdentifier(model.id)
        downloadButton.controlSize = .small

        let cancelButton = makeActionButton(title: L10n.tr("common.cancel"), action: #selector(handleCancelModelDownloadClicked(_:)))
        cancelButton.identifier = NSUserInterfaceItemIdentifier(model.id)
        cancelButton.controlSize = .small

        let deleteButton = NSButton()
        deleteButton.identifier = NSUserInterfaceItemIdentifier(model.id)
        deleteButton.bezelStyle = .push
        deleteButton.controlSize = .small
        deleteButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete model")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium))
        deleteButton.imagePosition = .imageOnly
        deleteButton.toolTip = "Move \(model.name) files to Trash"
        deleteButton.contentTintColor = MainWindowTheme.stateRecording
        deleteButton.target = self
        deleteButton.action = #selector(handleDeleteModelClicked(_:))
        deleteButton.setContentHuggingPriority(.required, for: .horizontal)

        let controls = NSStackView(views: [badge, downloadButton, cancelButton, deleteButton])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.spacing = 6
        controls.translatesAutoresizingMaskIntoConstraints = false
        controls.setContentHuggingPriority(.required, for: .horizontal)

        row.addSubview(textStack)
        row.addSubview(controls)

        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: controls.leadingAnchor, constant: -12),

            controls.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            controls.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])

        let views = LocalModelRowViews(
            model: model,
            statusLabel: statusLabel,
            progressBar: progressBar,
            progressLabel: progressLabel,
            progressRow: progressRow,
            errorLabel: errorLabel,
            badge: badge,
            downloadButton: downloadButton,
            cancelButton: cancelButton,
            deleteButton: deleteButton
        )
        localModelRowViews[model.id] = views
        updateLocalModelRow(views, state: currentState)
        return row
    }

    private func updateLocalModelRow(_ views: LocalModelRowViews, state: SettingsViewState?) {
        let model = views.model
        let appleLocales = state?.appleSupportedLocales ?? []
        let installed = ASRModelCatalog.shared.isModelInstalled(model, appleSupportedLocales: appleLocales)
        let progress = state?.modelDownloadStates[model.id] ?? .idle(modelID: model.id)

        switch progress.phase {
        case .downloading:
            views.progressRow.isHidden = false
            views.errorLabel.isHidden = true
            views.progressBar.isIndeterminate = false
            views.progressBar.doubleValue = progress.fractionCompleted
            let pct = Int((progress.fractionCompleted * 100.0).rounded())
            let filePart = progress.currentFilename.map { " · \($0)" } ?? ""
            views.progressLabel.stringValue = "\(pct)%\(filePart)"
            views.badge.isHidden = true
            views.downloadButton.isHidden = true
            views.cancelButton.isHidden = false
            views.deleteButton.isHidden = true

        case .verifying:
            views.progressRow.isHidden = false
            views.errorLabel.isHidden = true
            views.progressBar.isIndeterminate = false
            views.progressBar.doubleValue = 1.0
            let filePart = progress.currentFilename.map { " \($0)" } ?? ""
            views.progressLabel.stringValue = "Verifying SHA-256\(filePart)…"
            views.badge.isHidden = true
            views.downloadButton.isHidden = true
            views.cancelButton.isHidden = false
            views.deleteButton.isHidden = true

        case .failed(let message):
            views.progressRow.isHidden = true
            views.errorLabel.isHidden = false
            views.errorLabel.stringValue = message
            views.badge.isHidden = true
            views.downloadButton.isHidden = !model.downloadable
            views.downloadButton.title = L10n.tr("common.retry")
            views.cancelButton.isHidden = true
            views.deleteButton.isHidden = true

        case .idle, .completed, .cancelled:
            views.progressRow.isHidden = true
            views.errorLabel.isHidden = true
            if installed {
                let bytes = ASRModelCatalog.shared.installedDiskBytes(for: model)
                let sizeStr = ByteCountFormatter.string(fromByteCount: bytes > 0 ? bytes : model.diskSizeBytes, countStyle: .file)
                views.badge.isHidden = false
                views.badge.update(
                    text: L10n.tr("settings.engines.badge.installed_size", sizeStr),
                    background: MainWindowTheme.stateSaved.withAlphaComponent(0.16),
                    foreground: MainWindowTheme.stateSaved
                )
                views.downloadButton.isHidden = true
                views.cancelButton.isHidden = true
                // Only show trash button for downloadable models to avoid accidental deletion of pre-installed assets.
                views.deleteButton.isHidden = !model.downloadable
            } else if model.downloadable {
                views.badge.isHidden = true
                views.downloadButton.isHidden = false
                views.downloadButton.title = L10n.tr("common.download")
                views.cancelButton.isHidden = true
                views.deleteButton.isHidden = true
            } else {
                views.badge.isHidden = false
                views.badge.update(
                    text: L10n.tr("settings.engines.badge.missing"),
                    background: MainWindowTheme.stateWarning.withAlphaComponent(0.16),
                    foreground: MainWindowTheme.stateWarning
                )
                views.downloadButton.isHidden = true
                views.cancelButton.isHidden = true
                views.deleteButton.isHidden = true
            }
        }
    }

    private func makeCloudProviderRow(_ provider: CloudASRProvider) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(root)

        let titleLabel = makeSingleLineLabel(
            provider.displayName,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        let statusBadge = SettingsBadgeView(
            text: "Not configured",
            background: MainWindowTheme.bgChip,
            foreground: .secondaryLabelColor
        )
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(NSView())
        headerRow.addArrangedSubview(statusBadge)
        root.addArrangedSubview(headerRow)
        headerRow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        var baseURLField: NSTextField?
        var modelIDField: NSTextField?
        if provider == .customOpenAI {
            let baseField = NSTextField(string: settings.customOpenAIBaseURL)
            baseField.placeholderString = "Base URL (e.g. https://api.groq.com/openai)"
            baseField.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
            baseField.controlSize = .small
            baseField.identifier = NSUserInterfaceItemIdentifier("custom_base_url")
            baseField.delegate = self
            baseField.target = self
            baseField.action = #selector(handleCustomOpenAIFieldsChanged(_:))
            baseField.translatesAutoresizingMaskIntoConstraints = false

            let modelField = NSTextField(string: settings.customOpenAIModelID)
            modelField.placeholderString = "Model ID (e.g. whisper-large-v3-turbo)"
            modelField.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
            modelField.controlSize = .small
            modelField.identifier = NSUserInterfaceItemIdentifier("custom_model_id")
            modelField.delegate = self
            modelField.target = self
            modelField.action = #selector(handleCustomOpenAIFieldsChanged(_:))
            modelField.translatesAutoresizingMaskIntoConstraints = false

            let fieldsStack = NSStackView(views: [baseField, modelField])
            fieldsStack.orientation = .horizontal
            fieldsStack.distribution = .fillEqually
            fieldsStack.spacing = 8
            fieldsStack.translatesAutoresizingMaskIntoConstraints = false
            root.addArrangedSubview(fieldsStack)
            fieldsStack.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

            baseURLField = baseField
            modelIDField = modelField
        }

        let keyField = NSSecureTextField()
        keyField.placeholderString = provider == .customOpenAI ? "API key (optional, stored in Keychain)" : "Paste API key (stored in Keychain)"
        keyField.controlSize = .small
        keyField.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        keyField.translatesAutoresizingMaskIntoConstraints = false
        keyField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let saveBtn = makeActionButton(title: L10n.tr("common.save"), action: #selector(handleSaveCloudKeyClicked(_:)))
        saveBtn.identifier = NSUserInterfaceItemIdentifier(provider.rawValue)
        saveBtn.controlSize = .small

        let clearBtn = makeActionButton(title: L10n.tr("common.clear"), action: #selector(handleDeleteCloudKeyClicked(_:)))
        clearBtn.identifier = NSUserInterfaceItemIdentifier(provider.rawValue)
        clearBtn.controlSize = .small

        let testBtn = makeActionButton(title: L10n.tr("common.test"), action: #selector(handleTestCloudKeyClicked(_:)))
        testBtn.identifier = NSUserInterfaceItemIdentifier(provider.rawValue)
        testBtn.controlSize = .small

        let inputRow = NSStackView(views: [keyField, saveBtn, clearBtn, testBtn])
        inputRow.orientation = .horizontal
        inputRow.alignment = .centerY
        inputRow.spacing = 6
        inputRow.translatesAutoresizingMaskIntoConstraints = false
        root.addArrangedSubview(inputRow)
        inputRow.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        let resultLabel = makeSingleLineLabel(
            "",
            font: .systemFont(ofSize: 11, weight: .regular),
            color: .secondaryLabelColor
        )
        resultLabel.lineBreakMode = .byTruncatingTail
        resultLabel.isHidden = true
        root.addArrangedSubview(resultLabel)
        resultLabel.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            root.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            root.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            root.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
        ])

        let views = CloudProviderRowViews(
            provider: provider,
            statusBadge: statusBadge,
            keyField: keyField,
            baseURLField: baseURLField,
            modelIDField: modelIDField,
            saveButton: saveBtn,
            clearButton: clearBtn,
            testButton: testBtn,
            resultLabel: resultLabel
        )
        cloudProviderRowViews[provider] = views
        updateCloudProviderRow(views, state: currentState)
        return row
    }

    private func updateCloudProviderRow(_ views: CloudProviderRowViews, state: SettingsViewState?) {
        let configured = state?.configuredCloudProviders ?? KeychainHelper.configuredProviders()
        let hasKey = configured.contains(views.provider)
        if hasKey {
            views.statusBadge.update(
                text: L10n.tr("settings.engines.keychain.saved"),
                background: MainWindowTheme.stateSaved.withAlphaComponent(0.16),
                foreground: MainWindowTheme.stateSaved
            )
            views.clearButton.isEnabled = true
        } else {
            views.statusBadge.update(
                text: L10n.tr("settings.engines.keychain.not_configured"),
                background: MainWindowTheme.bgChip,
                foreground: .secondaryLabelColor
            )
            views.clearButton.isEnabled = false
        }

        if inFlightCloudTests.contains(views.provider) {
            views.testButton.isEnabled = false
            views.resultLabel.isHidden = false
            views.resultLabel.stringValue = "Testing connection…"
            views.resultLabel.textColor = .secondaryLabelColor
        } else {
            views.testButton.isEnabled = true
            if let msg = cloudTestMessages[views.provider] {
                views.resultLabel.isHidden = false
                views.resultLabel.stringValue = msg.text
                views.resultLabel.textColor = msg.ok ? MainWindowTheme.stateSaved : MainWindowTheme.stateRecording
            } else {
                views.resultLabel.isHidden = true
            }
        }
    }

    // MARK: - Manage Languages Modal Sheet

    private func presentManageLanguagesSheet() {
        guard let parentWindow = self.window else { return }
        if manageLanguagesSheet != nil { return }

        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 420),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        sheet.title = L10n.tr("settings.manage_languages.title")
        sheet.isReleasedWhenClosed = false

        let root = NSView(frame: sheet.contentRect(forFrameRect: sheet.frame))
        root.translatesAutoresizingMaskIntoConstraints = true
        sheet.contentView = root

        let heading = makeSingleLineLabel(
            L10n.tr("settings.manage_languages.heading"),
            font: .systemFont(ofSize: 14, weight: .semibold),
            color: .labelColor
        )
        let subheading = makeSingleLineLabel(
            L10n.tr("settings.manage_languages.subheading"),
            font: .systemFont(ofSize: 12, weight: .regular),
            color: .secondaryLabelColor
        )

        let gridStack = NSStackView()
        gridStack.orientation = .vertical
        gridStack.alignment = .leading
        gridStack.spacing = 8
        gridStack.translatesAutoresizingMaskIntoConstraints = false

        let allLangs = resolvedAllLanguages()
        let pinnedSet = Set(resolvedPinnedLanguageIDs())
        manageLanguagesCheckboxes.removeAll()

        var idx = 0
        while idx < allLangs.count {
            let row = NSStackView()
            row.orientation = .horizontal
            row.distribution = .fillEqually
            row.spacing = 12
            row.translatesAutoresizingMaskIntoConstraints = false

            for offset in 0..<2 {
                if idx + offset < allLangs.count {
                    let lang = allLangs[idx + offset]
                    let checkbox = NSButton(checkboxWithTitle: lang.title, target: self, action: #selector(handleLanguageCheckboxChanged(_:)))
                    checkbox.identifier = NSUserInterfaceItemIdentifier(lang.id)
                    checkbox.state = pinnedSet.contains(lang.id) ? .on : .off
                    checkbox.font = .systemFont(ofSize: 12.5)
                    manageLanguagesCheckboxes[lang.id] = checkbox
                    row.addArrangedSubview(checkbox)
                } else {
                    row.addArrangedSubview(NSView())
                }
            }
            gridStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: gridStack.widthAnchor).isActive = true
            idx += 2
        }

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let doc = SettingsFlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(gridStack)
        scroll.documentView = doc

        let warningLabel = makeSingleLineLabel(
            "",
            font: .systemFont(ofSize: 11.5, weight: .medium),
            color: MainWindowTheme.stateWarning
        )
        warningLabel.isHidden = true
        manageLanguagesWarningLabel = warningLabel

        let cancelBtn = makeActionButton(title: L10n.tr("common.cancel"), action: #selector(handleCancelManageLanguages))
        cancelBtn.keyEquivalent = "\u{1b}"
        let saveBtn = makeActionButton(title: L10n.tr("common.save"), action: #selector(handleSaveManageLanguages))
        saveBtn.keyEquivalent = "\r"

        let footer = NSStackView(views: [warningLabel, NSView(), cancelBtn, saveBtn])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 8
        footer.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(heading)
        root.addSubview(subheading)
        root.addSubview(scroll)
        root.addSubview(footer)

        NSLayoutConstraint.activate([
            heading.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            heading.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            heading.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),

            subheading.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            subheading.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            subheading.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 3),

            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            scroll.topAnchor.constraint(equalTo: subheading.bottomAnchor, constant: 14),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -14),

            doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            doc.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),

            gridStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            gridStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            gridStack.topAnchor.constraint(equalTo: doc.topAnchor),
            gridStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),

            footer.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
        ])

        manageLanguagesSheet = sheet
        parentWindow.beginSheet(sheet) { [weak self] _ in
            self?.manageLanguagesSheet = nil
            self?.manageLanguagesCheckboxes.removeAll()
            self?.manageLanguagesWarningLabel = nil
        }
    }

    // MARK: - State Application

    private func applyState(_ state: SettingsViewState) {
        if let appLangPopup = appLanguagePopUp, !appLangPopup.isHighlighted {
            populateAppLanguagePopUp(appLangPopup)
        }
        if let appearanceSeg = appearanceSegmented {
            appearanceSeg.selectedSegment = AppAppearance.allCases.firstIndex(of: settings.appearance) ?? 0
        }
        if let pillSwitch = floatingPillSwitch {
            pillSwitch.state = settings.showFloatingPillOnLaunch ? .on : .off
        }
        if let silenceNotify = notifySilenceSwitch {
            silenceNotify.state = settings.notifySilenceDetected ? .on : .off
        }
        if let savedNotify = notifyNoteSavedSwitch {
            savedNotify.state = settings.notifyNoteSaved ? .on : .off
        }
        if let liveSwitch = liveTranscriptSwitch {
            liveSwitch.state = settings.liveTranscriptEnabled ? .on : .off
        }
        if let chunkPopup = chunkIntervalPopUp {
            selectDoubleItem(in: chunkPopup, value: settings.liveTranscriptChunkSeconds)
            chunkPopup.isEnabled = chunkIntervalControlEnabled()
        }
        if let silenceSwitch = silenceAlertSwitch {
            silenceSwitch.state = settings.silenceAlertEnabled ? .on : .off
        }
        if let thresholdPopup = silenceThresholdPopUp {
            selectDoubleItem(in: thresholdPopup, value: settings.silenceAlertSeconds)
            thresholdPopup.isEnabled = settings.silenceAlertEnabled
        }
        if let summarySwitch = showSummaryDefaultSwitch {
            summarySwitch.state = settings.showSummaryInspectorByDefault ? .on : .off
        }
        if let langPopup = languagePopUp, !langPopup.isHighlighted {
            populateLanguagePopUp(langPopup)
        }
        if let tmplPopup = templatePopUp, !tmplPopup.isHighlighted {
            populateTemplatePopUp(tmplPopup)
        }
        if let statsLabel = recordingsStatsLabel {
            statsLabel.stringValue = formatStorageStats(state.storageStats)
        }
        if let trashBtn = moveToTrashButton {
            trashBtn.isEnabled = state.storageStats.fileCount > 0
        }
        if let pathLabel = vaultPathLabel {
            pathLabel.stringValue = settings.notesFolderPath
        }
        if let hintLabel = notesFolderHintLabel {
            hintLabel.stringValue = NotesDestination.hint(for: settings.notesFolderPath)
        }
        refreshObsidianVaultLabels()
        updateHotKeyRow(slot: .scratchpad, binding: settings.scratchpadHotKey, conflict: state.hotKeyConflicts.scratchpadConflict)
        updateHotKeyRow(slot: .pause, binding: settings.pauseHotKey, conflict: state.hotKeyConflicts.pauseConflict)
        updateHotKeyRow(slot: .stop, binding: settings.stopHotKey, conflict: state.hotKeyConflicts.stopConflict)

        if let container = engineRowsContainer {
            populateEngineRows(in: container, state: state.engineState)
        }
        if let stopBtn = engineStopButton {
            stopBtn.title = state.engineState.isStopping ? L10n.tr("common.stopping") : L10n.tr("settings.engines.stop_servers")
            stopBtn.isEnabled = state.engineState.canStopServers && !state.engineState.isStopping
        }
        if let caption = engineStatusSubtitleLabel {
            caption.stringValue = engineCaptionText(for: state.engineState)
        }
        if let quitSwitch = stopOnQuitSwitch {
            quitSwitch.state = state.engineState.stopOnQuit ? .on : .off
        }
        var downloadPhaseChanged = false
        let prunedTokens = lastModelDownloadPhaseTokens.filter { state.modelDownloadStates[$0.key] != nil }
        if prunedTokens.count != lastModelDownloadPhaseTokens.count {
            lastModelDownloadPhaseTokens = prunedTokens
            downloadPhaseChanged = true
        }
        for (modelID, dl) in state.modelDownloadStates {
            let token: String
            switch dl.phase {
            case .idle: token = "idle"
            case .downloading:
                let pct = Int((dl.fractionCompleted * 100.0).rounded())
                token = "downloading:\(pct)"
            case .verifying: token = "verifying"
            case .completed: token = "completed"
            case .failed(let msg): token = "failed:\(msg)"
            case .cancelled: token = "cancelled"
            }
            if lastModelDownloadPhaseTokens[modelID] != token {
                lastModelDownloadPhaseTokens[modelID] = token
                downloadPhaseChanged = true
            }
        }
        let currentInstalledIDs = Set(
            state.availableModels
                .filter { $0.isLocal && ASRModelCatalog.shared.isModelInstalled($0, appleSupportedLocales: state.appleSupportedLocales) }
                .map(\.id)
        )
        let installedStateChanged = (currentInstalledIDs != lastInstalledLocalModelIDs)
        lastInstalledLocalModelIDs = currentInstalledIDs

        let customSignature = "\(settings.customOpenAIBaseURL)|\(settings.customOpenAIModelID)"
        let cloudStateChanged = (lastConfiguredCloudProviders != state.configuredCloudProviders)
            || (lastCustomCloudSignature != customSignature)
        lastConfiguredCloudProviders = state.configuredCloudProviders
        lastCustomCloudSignature = customSignature

        if let langContainer = languageModelsContainer {
            let currentPinned = resolvedPinnedLanguageIDs()
            if currentPinned != renderedPinnedLanguageIDs {
                rebuildPerLanguageModelRows(in: langContainer)
            } else {
                if downloadPhaseChanged || cloudStateChanged || installedStateChanged {
                    for (langID, popup) in languageModelPopUps where !popup.isHighlighted {
                        populateLanguageModelPopUp(popup, for: langID)
                    }
                }
                for views in languageModelRowViews.values {
                    updateLanguageModelRow(views, state: state)
                }
            }
        }
        if let liveSwitch = fastLivePreviewSwitch {
            liveSwitch.state = settings.useFastLocalModelForLivePreview ? .on : .off
        }
        if let livePopup = fastLivePreviewPopUp {
            if !livePopup.isHighlighted {
                populateFastLivePreviewPopUp(livePopup)
            }
            livePopup.isEnabled = settings.useFastLocalModelForLivePreview
        }
        var localModelsChanged = false
        if let localContainer = localModelsContainer {
            let currentLocalIDs = resolvedLocalFileModels().map(\.id)
            if currentLocalIDs != renderedLocalModelIDs {
                rebuildLocalModelRows(in: localContainer)
                localModelsChanged = true
            } else {
                for views in localModelRowViews.values {
                    updateLocalModelRow(views, state: state)
                }
            }
        }
        if localModelsChanged {
            for (langID, popup) in languageModelPopUps where !popup.isHighlighted {
                populateLanguageModelPopUp(popup, for: langID)
            }
        }
        for views in cloudProviderRowViews.values {
            updateCloudProviderRow(views, state: state)
        }
    }

    private func updateHotKeyRow(slot: HotKeySlot, binding: HotKeyBinding, conflict: Bool) {
        if let toggle = hotKeySwitches[slot] {
            toggle.state = binding.enabled ? .on : .off
        }
        if let recorder = hotKeyRecorders[slot], !recorder.isRecordingShortcut {
            recorder.binding = binding
        }
        if let badge = hotKeyBadges[slot] {
            let status = hotKeyStatusPresentation(enabled: binding.enabled, conflict: conflict)
            badge.update(text: status.text, background: status.background, foreground: status.foreground)
        }
    }

    // MARK: - PopUp Population Helpers

    private func populateAppLanguagePopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let selected = settings.appLanguage
        var selectedIndex = 0
        for (idx, language) in AppLanguage.allCases.enumerated() {
            let item = NSMenuItem(title: language.nativeName, action: nil, keyEquivalent: "")
            item.representedObject = language.rawValue
            popup.menu?.addItem(item)
            if language == selected {
                selectedIndex = idx
            }
        }
        popup.selectItem(at: selectedIndex)
    }

    private func populateLanguagePopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let choices = currentState?.languages ?? [
            SettingsLanguageChoice(title: "English (US)", localeIdentifier: "en_US"),
        ]
        var selectedIndex = 0
        for (idx, choice) in choices.enumerated() {
            let item = NSMenuItem(title: choice.title, action: nil, keyEquivalent: "")
            item.representedObject = choice.localeIdentifier
            popup.menu?.addItem(item)
            if choice.localeIdentifier == settings.defaultLocaleIdentifier {
                selectedIndex = idx
            }
        }
        if !choices.isEmpty {
            popup.selectItem(at: selectedIndex)
        }
    }

    private func populateTemplatePopUp(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let templates = currentState?.templates ?? TemplateStore.loadTemplates()
        var selectedIndex = 0
        for (idx, template) in templates.enumerated() {
            let item = NSMenuItem(title: template.name, action: nil, keyEquivalent: "")
            item.representedObject = template.id
            popup.menu?.addItem(item)
            if template.id == settings.defaultTemplateID {
                selectedIndex = idx
            }
        }
        if !templates.isEmpty {
            popup.selectItem(at: selectedIndex)
        }
    }

    private func selectDoubleItem(in popup: NSPopUpButton, value: Double) {
        guard let items = popup.menu?.items, !items.isEmpty else { return }
        if let matchIndex = items.firstIndex(where: { ($0.representedObject as? Double) == value }) {
            popup.selectItem(at: matchIndex)
            return
        }
        // Choose closest available option if a custom value was previously stored.
        let closestIndex = items.enumerated().min { lhs, rhs in
            let lv = (lhs.element.representedObject as? Double) ?? 0
            let rv = (rhs.element.representedObject as? Double) ?? 0
            return abs(lv - value) < abs(rv - value)
        }?.offset ?? 0
        popup.selectItem(at: closestIndex)
    }

    // MARK: - View Factory Helpers

    private func makeSectionCaption(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 10.5, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.attributedStringValue = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
                .kern: 0.7,
            ]
        )
        label.setContentHuggingPriority(.required, for: .vertical)
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func makeSingleLineLabel(_ text: String, font: NSFont, color: NSColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = font
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.setContentHuggingPriority(.required, for: .vertical)
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func makeSwitch(isOn: Bool, action: Selector) -> NSSwitch {
        let sw = NSSwitch()
        sw.controlSize = .small
        sw.state = isOn ? .on : .off
        sw.target = self
        sw.action = action
        sw.setContentHuggingPriority(.required, for: .horizontal)
        return sw
    }

    private func makeActionButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .push
        button.controlSize = .regular
        button.font = .systemFont(ofSize: 12.5, weight: .medium)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private func makeCard(rows: [NSView]) -> NSView {
        let card = SettingsThemedSurfaceView(
            fill: MainWindowTheme.bgDrawer,
            border: MainWindowTheme.borderSubtle,
            borderWidth: 1,
            cornerRadius: 10
        )

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])

        for (index, row) in rows.enumerated() {
            if index > 0 {
                let divider = SettingsHairlineView()
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                stack.addArrangedSubview(divider)
                divider.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        return card
    }

    private func makeRow(
        title: String,
        subtitle: String?,
        control: NSView,
        compact: Bool = false
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            title,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        textStack.addArrangedSubview(titleLabel)

        if let subtitle, !subtitle.isEmpty {
            let subLabel = makeSingleLineLabel(
                subtitle,
                font: .systemFont(ofSize: 11.5, weight: .regular),
                color: .secondaryLabelColor
            )
            subLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            textStack.addArrangedSubview(subLabel)
        }

        control.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(textStack)
        row.addSubview(control)

        let vPad: CGFloat = compact ? 9 : 11
        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: vPad),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -vPad),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func makeRowWithSubtitleView(
        title: String,
        subtitleView: NSView,
        control: NSView
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            title,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        subtitleView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleView)

        control.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(textStack)
        row.addSubview(control)

        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 11),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -11),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func makeRowWithLeadingDot(
        dot: SettingsStatusDotView,
        title: String,
        subtitle: String,
        control: NSView
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            title,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        let subLabel = makeSingleLineLabel(
            subtitle,
            font: .systemFont(ofSize: 11.5, weight: .regular),
            color: .secondaryLabelColor
        )
        subLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subLabel)

        control.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(dot)
        row.addSubview(textStack)
        row.addSubview(control)

        NSLayoutConstraint.activate([
            dot.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            dot.centerYAnchor.constraint(equalTo: row.centerYAnchor),

            textStack.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 10),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 11),
            textStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -11),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -14),

            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func makeVerticalBlockRow(
        title: String,
        subtitleView: NSView,
        trailingView: NSView
    ) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = makeSingleLineLabel(
            title,
            font: .systemFont(ofSize: 13, weight: .medium),
            color: .labelColor
        )
        subtitleView.translatesAutoresizingMaskIntoConstraints = false
        trailingView.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(titleLabel)
        row.addSubview(subtitleView)
        row.addSubview(trailingView)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            titleLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 12),

            subtitleView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            subtitleView.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -Self.rowHorizontalPadding),
            subtitleView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),

            trailingView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: Self.rowHorizontalPadding),
            trailingView.topAnchor.constraint(equalTo: subtitleView.bottomAnchor, constant: 10),
            trailingView.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -12),
        ])
        return row
    }

    // MARK: - Formatting Helpers

    private func formatStorageStats(_ stats: RecordingsStorageStats) -> String {
        if stats.fileCount == 1 {
            return L10n.tr("settings.notes.storage_stats.one", stats.fileCount, stats.formattedSize)
        }
        return L10n.tr("settings.notes.storage_stats.many", stats.fileCount, stats.formattedSize)
    }

    private func engineCaptionText(for state: EnginePopoverState?) -> String {
        if let msg = state?.statusMessage, !msg.isEmpty {
            return msg
        }
        if state?.isStopping == true {
            return L10n.tr("engine.stopping_servers")
        }
        let runningCount = state?.servers.filter(\.running).count ?? 0
        return runningCount > 0 ? L10n.tr("settings.engines.running_count", runningCount) : L10n.tr("settings.engines.all_idle")
    }

    private func hotKeyStatusPresentation(enabled: Bool, conflict: Bool) -> (text: String, background: NSColor, foreground: NSColor) {
        if !enabled {
            return (L10n.tr("settings.shortcuts.status.disabled"), MainWindowTheme.bgChip, .secondaryLabelColor)
        }
        if conflict {
            return (L10n.tr("settings.shortcuts.status.conflict"), MainWindowTheme.stateWarning.withAlphaComponent(0.16), MainWindowTheme.stateWarning)
        }
        return (L10n.tr("settings.shortcuts.status.active"), MainWindowTheme.stateSaved.withAlphaComponent(0.16), MainWindowTheme.stateSaved)
    }

    private static func formatRAM(rssMB: Double) -> String {
        if rssMB >= 1024 {
            return String(format: "%.1f GB RAM", rssMB / 1024.0)
        }
        return String(format: "%.0f MB RAM", max(0, rssMB))
    }

    private func slotTag(_ slot: HotKeySlot) -> Int {
        switch slot {
        case .scratchpad: return 0
        case .pause: return 1
        case .stop: return 2
        }
    }

    private func slot(forTag tag: Int) -> HotKeySlot? {
        switch tag {
        case 0: return .scratchpad
        case 1: return .pause
        case 2: return .stop
        default: return nil
        }
    }

    private func binding(for slot: HotKeySlot) -> HotKeyBinding {
        switch slot {
        case .scratchpad: return settings.scratchpadHotKey
        case .pause: return settings.pauseHotKey
        case .stop: return settings.stopHotKey
        }
    }

    private func setBinding(_ binding: HotKeyBinding, for slot: HotKeySlot) {
        switch slot {
        case .scratchpad: settings.scratchpadHotKey = binding
        case .pause: settings.pauseHotKey = binding
        case .stop: settings.stopHotKey = binding
        }
    }

    private func stopActiveShortcutRecording() {
        for recorder in hotKeyRecorders.values {
            recorder.stopRecording()
        }
    }

    private func showShortcutWarning(_ message: String?) {
        shortcutWarningMessage = message
        shortcutWarningLabel?.stringValue = message ?? ""
        shortcutWarningLabel?.isHidden = (message == nil)
    }

    // MARK: - Actions

    @objc private func handleSidebarButtonClicked(_ sender: SettingsSidebarButton) {
        if !searchQuery.isEmpty {
            clearSearch(rerender: false)
        }
        selectSection(sender.section)
    }

    @objc private func handleAppLanguageChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              let chosen = AppLanguage(rawValue: raw) else {
            return
        }
        settings.appLanguage = chosen
        actions.onSettingsChanged()
    }

    @objc private func handleAppearanceChanged(_ sender: NSSegmentedControl) {
        guard let appearance = AppAppearance.allCases[safe: sender.selectedSegment] else { return }
        settings.appearance = appearance
        actions.onAppearanceChanged(appearance)
        actions.onSettingsChanged()
    }

    @objc private func handleLaunchAtLoginChanged(_ sender: NSSwitch) {
        let desired = (sender.state == .on)
        let success = AppSettings.setLaunchAtLogin(desired)
        if !success {
            sender.state = AppSettings.isLaunchAtLoginEnabled ? .on : .off
        }
        actions.onSettingsChanged()
    }

    @objc private func handleFloatingPillChanged(_ sender: NSSwitch) {
        let enabled = (sender.state == .on)
        settings.showFloatingPillOnLaunch = enabled
        actions.onFloatingPillDefaultChanged(enabled)
        actions.onSettingsChanged()
    }

    @objc private func handleNotifySilenceChanged(_ sender: NSSwitch) {
        settings.notifySilenceDetected = (sender.state == .on)
        actions.onSettingsChanged()
    }

    @objc private func handleNotifyNoteSavedChanged(_ sender: NSSwitch) {
        settings.notifyNoteSaved = (sender.state == .on)
        actions.onSettingsChanged()
    }

    private func refreshScreenPermissionBadge() {
        guard let badge = screenPermissionBadge else { return }
        if screenRecordingPermissionProvider() {
            badge.update(
                text: L10n.tr("permission.badge.allowed"),
                background: MainWindowTheme.stateSaved.withAlphaComponent(0.14),
                foreground: MainWindowTheme.stateSaved,
                border: MainWindowTheme.stateSaved.withAlphaComponent(0.32)
            )
        } else {
            badge.update(
                text: L10n.tr("settings.general.permission_needed"),
                background: MainWindowTheme.stateWarning.withAlphaComponent(0.14),
                foreground: MainWindowTheme.stateWarning,
                border: MainWindowTheme.stateWarning.withAlphaComponent(0.32)
            )
        }
    }

    @objc private func handleOpenScreenRecordingSettings() {
        _ = CGRequestScreenCaptureAccess()
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    @objc private func handleLanguageChanged(_ sender: NSPopUpButton) {
        guard let locale = sender.selectedItem?.representedObject as? String else { return }
        settings.defaultLocaleIdentifier = locale
        actions.onLanguageChanged(locale)
        actions.onSettingsChanged()
    }

    @objc private func handleLiveTranscriptChanged(_ sender: NSSwitch) {
        let enabled = (sender.state == .on)
        settings.liveTranscriptEnabled = enabled
        chunkIntervalPopUp?.isEnabled = chunkIntervalControlEnabled()
        actions.onSettingsChanged()
    }

    private func chunkIntervalControlEnabled() -> Bool {
        guard settings.liveTranscriptEnabled else { return false }
        let locale = settings.defaultLocaleIdentifier
        let model = ASRModelCatalog.shared.resolveEffectiveLiveModel(
            for: locale,
            settings: settings,
            appleSupportedLocales: currentState?.appleSupportedLocales ?? []
        )
        return !model.isNativeStreaming
    }

    @objc private func handleChunkIntervalChanged(_ sender: NSPopUpButton) {
        guard let seconds = sender.selectedItem?.representedObject as? Double else { return }
        settings.liveTranscriptChunkSeconds = seconds
        actions.onSettingsChanged()
    }

    @objc private func handleSilenceAlertChanged(_ sender: NSSwitch) {
        let enabled = (sender.state == .on)
        settings.silenceAlertEnabled = enabled
        silenceThresholdPopUp?.isEnabled = enabled
        actions.onSettingsChanged()
    }

    @objc private func handleSilenceThresholdChanged(_ sender: NSPopUpButton) {
        guard let seconds = sender.selectedItem?.representedObject as? Double else { return }
        settings.silenceAlertSeconds = seconds
        actions.onSettingsChanged()
    }

    @objc private func handleShowSummaryDefaultChanged(_ sender: NSSwitch) {
        settings.showSummaryInspectorByDefault = (sender.state == .on)
        actions.onSettingsChanged()
    }

    @objc private func handleChooseVaultFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = L10n.tr("common.select_folder")
        panel.directoryURL = URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.applyNotesFolder(url.path)
        }

        if let window {
            panel.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(panel.runModal())
        }
    }

    @objc private func handleRevealVaultFolder() {
        _ = settings.ensureNotesFolderExists()
        let url = URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func handleChooseObsidianVault() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = L10n.tr("settings.notes.select_vault")
        let startPath = settings.chosenObsidianVaultPath.isEmpty
            ? settings.notesFolderPath
            : settings.chosenObsidianVaultPath
        panel.directoryURL = URL(fileURLWithPath: startPath, isDirectory: true)

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.applyObsidianVault(url.path, useForNotes: true)
        }

        if let window {
            panel.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(panel.runModal())
        }
    }

    @objc private func handleRevealObsidianVault() {
        let path = settings.chosenObsidianVaultPath
        guard !path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path, isDirectory: true)])
    }

    @objc private func handleUseObsidianVaultForNotes() {
        let path = settings.chosenObsidianVaultPath
        guard !path.isEmpty else { return }
        applyNotesFolder(path)
        refreshObsidianVaultLabels()
    }

    @objc private func handleUseDetectedObsidianVault(_ sender: NSButton) {
        guard let path = sender.identifier?.rawValue, !path.isEmpty else { return }
        applyObsidianVault(path, useForNotes: true)
    }

    private func applyObsidianVault(_ path: String, useForNotes: Bool) {
        settings.chosenObsidianVaultPath = path
        if useForNotes {
            applyNotesFolder(path)
        }
        refreshObsidianVaultLabels()
        actions.onSettingsChanged()
    }

    private func refreshObsidianVaultLabels() {
        let hasVault = !settings.chosenObsidianVaultPath.isEmpty
        obsidianVaultPathLabel?.stringValue = obsidianVaultDisplayPath()
        obsidianVaultHintLabel?.stringValue = obsidianVaultHintText()
        obsidianRevealButton?.isEnabled = hasVault
        obsidianUseVaultButton?.isEnabled = hasVault
    }

    private func obsidianVaultDisplayPath() -> String {
        let path = settings.chosenObsidianVaultPath
        return path.isEmpty ? L10n.tr("settings.notes.no_vault_selected") : path
    }

    private func obsidianVaultHintText() -> String {
        let vault = settings.chosenObsidianVaultPath
        if vault.isEmpty {
            let detected = NotesDestination.detectedObsidianVaults()
            if detected.isEmpty {
                return L10n.tr("settings.notes.obsidian_hint.empty")
            }
            return L10n.tr("settings.notes.obsidian_hint.detected")
        }
        if NotesDestination.isPath(settings.notesFolderPath, insideVault: vault) {
            return L10n.tr("settings.notes.obsidian_hint.inside")
        }
        return L10n.tr("settings.notes.obsidian_hint.outside")
    }

    private func makeDetectedVaultButtons(_ vaults: [DetectedObsidianVault]) -> NSView {
        let buttons = vaults.map { vault -> NSButton in
            let button = makeActionButton(
                title: vault.name,
                action: #selector(handleUseDetectedObsidianVault(_:))
            )
            button.identifier = NSUserInterfaceItemIdentifier(vault.url.path)
            button.toolTip = vault.url.path
            return button
        }
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.setContentHuggingPriority(.required, for: .horizontal)
        return stack
    }

    @objc private func handleResetVaultFolder() {
        applyNotesFolder(AppSettings.defaultVaultPath)
    }

    @objc private func handleUseDetectedCloudFolder(_ sender: NSButton) {
        guard let path = sender.identifier?.rawValue, !path.isEmpty else { return }
        applyNotesFolder(path)
    }

    private func applyNotesFolder(_ path: String) {
        let previous = settings.notesFolderPath
        let previousHasChosen = settings.hasChosenNotesFolder
        settings.notesFolderPath = path
        guard settings.ensureNotesFolderExists() else {
            settings.notesFolderPath = previous
            settings.hasChosenNotesFolder = previousHasChosen
            vaultPathLabel?.stringValue = settings.notesFolderPath
            notesFolderHintLabel?.stringValue = NotesDestination.hint(for: settings.notesFolderPath)
            refreshObsidianVaultLabels()
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.tr("alert.notes_folder_error.title")
            alert.informativeText = L10n.tr("alert.notes_folder_error.body", path)
            alert.addButton(withTitle: L10n.tr("common.ok"))
            if let window {
                alert.beginSheetModal(for: window, completionHandler: nil)
            } else {
                alert.runModal()
            }
            return
        }
        settings.hasChosenNotesFolder = true
        let chosenVault = settings.chosenObsidianVaultPath
        let previousIsObsidianVault =
            (!chosenVault.isEmpty && NotesDestination.isPath(previous, insideVault: chosenVault))
            || NotesDestination.detectedObsidianVaults().contains {
                NotesDestination.isPath(previous, insideVault: $0.url.path)
            }
        if previous != settings.notesFolderPath && !previousIsObsidianVault {
            _ = NotesDestination.copyMarkdownNotes(
                from: URL(fileURLWithPath: previous, isDirectory: true),
                to: URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)
            )
        }
        vaultPathLabel?.stringValue = settings.notesFolderPath
        notesFolderHintLabel?.stringValue = NotesDestination.hint(for: settings.notesFolderPath)
        refreshObsidianVaultLabels()
        actions.onVaultPathChanged(settings.notesFolderPath)
        actions.onSettingsChanged()
    }

    private func makeCloudFolderButtons() -> NSView {
        var buttons: [NSView] = []
        for folder in NotesDestination.detectedCloudFolders() {
            let suggested = NotesDestination.suggestedNotesFolder(in: folder.url)
            let button = makeActionButton(
                title: folder.provider.displayName,
                action: #selector(handleUseDetectedCloudFolder(_:))
            )
            button.identifier = NSUserInterfaceItemIdentifier(suggested.path)
            button.toolTip = suggested.path
            buttons.append(button)
        }
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.setContentHuggingPriority(.required, for: .horizontal)
        return stack
    }

    @objc private func handleTemplateChanged(_ sender: NSPopUpButton) {
        guard let templateID = sender.selectedItem?.representedObject as? String else { return }
        settings.defaultTemplateID = templateID
        actions.onTemplateChanged(templateID)
        actions.onSettingsChanged()
    }

    @objc private func handleOpenTemplatesFolder() {
        actions.onOpenTemplatesFolder()
    }

    @objc private func handleRevealRecordingsFolder() {
        let url = RecordingsStorageHelper.defaultRecordingsDirectory
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func handleCleanupPolicyChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              let policy = RecordingsCleanupPolicy(rawValue: raw) else {
            return
        }
        selectedCleanupPolicy = policy
    }

    @objc private func handleMoveRecordingsToTrash() {
        let activeURL = actions.activeRecordingURLProvider()
        let urls = RecordingsStorageHelper.filesToRecycle(
            policy: selectedCleanupPolicy,
            activeRecordingURL: activeURL
        )

        if urls.isEmpty {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = L10n.tr("alert.cleanup_empty.title")
            alert.informativeText = L10n.tr("alert.cleanup_empty.body", selectedCleanupPolicy.displayTitle)
            alert.addButton(withTitle: L10n.tr("common.ok"))
            if let window {
                alert.beginSheetModal(for: window, completionHandler: nil)
            } else {
                alert.runModal()
            }
            return
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = urls.count == 1
            ? L10n.tr("alert.cleanup_confirm.title.one", urls.count)
            : L10n.tr("alert.cleanup_confirm.title.many", urls.count)
        alert.informativeText = L10n.tr("alert.cleanup_confirm.body", selectedCleanupPolicy.displayTitle)
        alert.addButton(withTitle: L10n.tr("common.move_to_trash"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            RecordingsStorageHelper.recycle(urls: urls) { [weak self] _, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    let refreshedStats = RecordingsStorageHelper.stats()
                    if var state = self.currentState {
                        state.storageStats = refreshedStats
                        self.currentState = state
                        self.pendingState = state
                    }
                    self.recordingsStatsLabel?.stringValue = self.formatStorageStats(refreshedStats)
                    self.moveToTrashButton?.isEnabled = refreshedStats.fileCount > 0
                    self.actions.onRecordingsChanged()
                }
            }
        }

        if let window {
            alert.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(alert.runModal())
        }
    }

    @objc private func handleHotKeySwitchChanged(_ sender: NSSwitch) {
        guard let slot = slot(forTag: sender.tag) else { return }
        stopActiveShortcutRecording()
        var current = binding(for: slot)
        current.enabled = (sender.state == .on)
        setBinding(current, for: slot)
        showShortcutWarning(nil)

        let conflict = conflictFlag(for: slot)
        updateHotKeyRow(slot: slot, binding: current, conflict: conflict)
        actions.onHotKeysChanged()
        actions.onSettingsChanged()
    }

    private func handleHotKeyCaptured(_ captured: HotKeyBinding, for slot: HotKeySlot) {
        var updated = captured
        updated.enabled = binding(for: slot).enabled
        setBinding(updated, for: slot)
        showShortcutWarning(nil)

        updateHotKeyRow(slot: slot, binding: updated, conflict: false)
        actions.onHotKeysChanged()
        actions.onSettingsChanged()
    }

    private func handleHotKeyValidationFailure(_ failure: HotKeyValidationResult) {
        switch failure {
        case .duplicate:
            showShortcutWarning(L10n.tr("settings.shortcuts.error.duplicate"))
        case .invalidModifiers:
            showShortcutWarning(L10n.tr("settings.shortcuts.error.invalid_modifiers"))
        case .accepted, .cancelled:
            break
        }
    }

    private func conflictFlag(for slot: HotKeySlot) -> Bool {
        guard let conflicts = currentState?.hotKeyConflicts else { return false }
        switch slot {
        case .scratchpad: return conflicts.scratchpadConflict
        case .pause: return conflicts.pauseConflict
        case .stop: return conflicts.stopConflict
        }
    }

    @objc private func handleResetHotKeys() {
        stopActiveShortcutRecording()
        settings.resetHotKeysToDefaults()
        showShortcutWarning(nil)
        updateHotKeyRow(slot: .scratchpad, binding: settings.scratchpadHotKey, conflict: false)
        updateHotKeyRow(slot: .pause, binding: settings.pauseHotKey, conflict: false)
        updateHotKeyRow(slot: .stop, binding: settings.stopHotKey, conflict: false)
        actions.onHotKeysChanged()
        actions.onSettingsChanged()
    }

    @objc private func handleStopServers() {
        actions.onStopServers()
    }

    @objc private func handleStopOnQuitChanged(_ sender: NSSwitch) {
        let enabled = (sender.state == .on)
        settings.stopServersOnQuit = enabled
        if var state = currentState {
            state.engineState.stopOnQuit = enabled
            currentState = state
            pendingState = state
        }
        actions.onStopOnQuitChanged(enabled)
        actions.onSettingsChanged()
    }

    @objc private func handleIdleTimeoutChanged(_ sender: NSPopUpButton) {
        guard let seconds = sender.selectedItem?.representedObject as? Double else { return }
        settings.serverIdleTimeoutSeconds = seconds
        actions.onSettingsChanged()
    }

    @objc private func handleModelChangedForLanguage(_ sender: NSPopUpButton) {
        guard let langID = sender.identifier?.rawValue,
              let modelID = sender.selectedItem?.representedObject as? String else {
            return
        }
        if let model = ASRModelCatalog.shared.model(id: modelID), model.isCloud {
            let configured = currentState?.configuredCloudProviders ?? KeychainHelper.configuredProviders()
            guard isCloudModelReady(model, configuredProviders: configured) else {
                populateLanguageModelPopUp(sender, for: langID)
                return
            }
        }
        settings.setSelectedModelID(modelID, for: langID)
        actions.onModelChangedForLanguage(langID, modelID)

        if let model = ASRModelCatalog.shared.model(id: modelID),
           model.isLocal,
           model.downloadable,
           model.runtime != "apple_speech",
           !ASRModelCatalog.shared.isModelInstalled(
               model,
               appleSupportedLocales: currentState?.appleSupportedLocales ?? [],
               localeID: langID
           ) {
            let existingPhase = currentState?.modelDownloadStates[model.id]?.phase ?? .idle
            switch existingPhase {
            case .downloading, .verifying:
                break
            case .idle, .completed, .failed, .cancelled:
                // Optimistically show 0% bar immediately before the first delegate callback arrives.
                if var state = currentState {
                    state.modelDownloadStates[model.id] = ModelDownloadProgress(
                        modelID: model.id,
                        phase: .downloading,
                        fractionCompleted: 0,
                        bytesDownloaded: 0,
                        totalBytes: model.diskSizeBytes,
                        currentFilename: model.files.first?.filename
                    )
                    currentState = state
                    pendingState = state
                }
                actions.onStartModelDownload(model.id)
            }
        }

        if let views = languageModelRowViews[langID] {
            updateLanguageModelRow(views, state: currentState)
        }
        actions.onSettingsChanged()
    }

    @objc private func handleOpenManageLanguages() {
        presentManageLanguagesSheet()
    }

    @objc private func handleLanguageCheckboxChanged(_ sender: NSButton) {
        let checkedCount = manageLanguagesCheckboxes.values.filter { $0.state == .on }.count
        if checkedCount == 0 {
            sender.state = .on
            manageLanguagesWarningLabel?.stringValue = "At least one language is required."
            manageLanguagesWarningLabel?.isHidden = false
            return
        }
        manageLanguagesWarningLabel?.isHidden = true
    }

    @objc private func handleCancelManageLanguages() {
        guard let parentWindow = self.window, let sheet = manageLanguagesSheet else { return }
        parentWindow.endSheet(sheet, returnCode: .cancel)
    }

    @objc private func handleSaveManageLanguages() {
        let allLangs = resolvedAllLanguages()
        let selected = allLangs.compactMap { lang -> String? in
            guard let checkbox = manageLanguagesCheckboxes[lang.id], checkbox.state == .on else {
                return nil
            }
            return lang.id
        }
        guard !selected.isEmpty else {
            manageLanguagesWarningLabel?.stringValue = "Select at least one language."
            manageLanguagesWarningLabel?.isHidden = false
            return
        }
        settings.pinnedLanguageIDs = selected
        if var state = currentState {
            state.pinnedLanguageIDs = selected
            currentState = state
            pendingState = state
        }
        actions.onPinnedLanguagesChanged(selected)
        actions.onSettingsChanged()
        if let langContainer = languageModelsContainer {
            rebuildPerLanguageModelRows(in: langContainer)
        }
        if let parentWindow = self.window, let sheet = manageLanguagesSheet {
            parentWindow.endSheet(sheet, returnCode: .OK)
        }
    }

    @objc private func handleFastLivePreviewSwitchChanged(_ sender: NSSwitch) {
        let enabled = (sender.state == .on)
        settings.useFastLocalModelForLivePreview = enabled
        fastLivePreviewPopUp?.isEnabled = enabled
        actions.onSettingsChanged()
    }

    @objc private func handleFastLivePreviewModelChanged(_ sender: NSPopUpButton) {
        guard let modelID = sender.selectedItem?.representedObject as? String else { return }
        settings.fastLivePreviewModelID = modelID
        actions.onSettingsChanged()
    }

    @objc private func handleDownloadModelClicked(_ sender: NSButton) {
        guard let modelID = sender.identifier?.rawValue else { return }
        actions.onStartModelDownload(modelID)
    }

    @objc private func handleOpenAddHuggingFaceModel() {
        presentAddHuggingFaceModelSheet()
    }

    private func clearHFSheetState() {
        hfFetchTask?.cancel()
        hfFetchTask = nil
        hfFetchGeneration += 1
        hfSheet = nil
        hfInspectionResult = nil
        hfRepoField = nil
        hfFetchButton = nil
        hfSpinner = nil
        hfStatusLabel = nil
        hfWeightPopUp = nil
        hfMMProjPopUp = nil
        hfRuntimePopUp = nil
        hfLanguagesPopUp = nil
        hfDisplayNameField = nil
        hfDownloadButton = nil
    }

    private func presentAddHuggingFaceModelSheet() {
        guard hfSheet == nil, let parentWindow = self.window else { return }
        hfInspectionResult = nil

        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 530, height: 430),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        sheet.title = "Add ASR Model from Hugging Face"
        sheet.isReleasedWhenClosed = false

        let content = NSView(frame: sheet.contentView?.bounds ?? .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        sheet.contentView = content

        let titleLabel = NSTextField(labelWithString: "Download Custom Model from Hugging Face")
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let subtitleLabel = NSTextField(wrappingLabelWithString: "Enter a Hugging Face repository ID or URL containing GGUF weights (for llama-server) or GGML .bin files (for whisper.cpp).")
        subtitleLabel.font = .systemFont(ofSize: 12)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        let repoField = NSTextField()
        repoField.placeholderString = "e.g. ggml-org/Qwen3-ASR-1.7B-GGUF or https://huggingface.co/…"
        repoField.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        repoField.delegate = self
        repoField.target = self
        repoField.action = #selector(handleFetchHFRepoClicked)
        repoField.translatesAutoresizingMaskIntoConstraints = false
        hfRepoField = repoField

        let fetchButton = makeActionButton(title: "Fetch Files", action: #selector(handleFetchHFRepoClicked))
        fetchButton.keyEquivalent = ""
        hfFetchButton = fetchButton

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        hfSpinner = spinner

        let repoRow = NSStackView(views: [repoField, spinner, fetchButton])
        repoRow.orientation = .horizontal
        repoRow.alignment = .centerY
        repoRow.spacing = 8
        repoRow.translatesAutoresizingMaskIntoConstraints = false

        let statusLabel = NSTextField(wrappingLabelWithString: "")
        statusLabel.font = .systemFont(ofSize: 11.5)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        hfStatusLabel = statusLabel

        func makeFormRow(label: String, control: NSView) -> NSStackView {
            let lbl = NSTextField(labelWithString: label)
            lbl.font = .systemFont(ofSize: 12, weight: .medium)
            lbl.alignment = .right
            lbl.translatesAutoresizingMaskIntoConstraints = false
            lbl.widthAnchor.constraint(equalToConstant: 115).isActive = true
            let row = NSStackView(views: [lbl, control])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            row.translatesAutoresizingMaskIntoConstraints = false
            return row
        }

        let weightPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        weightPopUp.isEnabled = false
        weightPopUp.target = self
        weightPopUp.action = #selector(handleHFWeightSelectionChanged)
        weightPopUp.translatesAutoresizingMaskIntoConstraints = false
        hfWeightPopUp = weightPopUp

        let mmprojPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        mmprojPopUp.isEnabled = false
        mmprojPopUp.translatesAutoresizingMaskIntoConstraints = false
        hfMMProjPopUp = mmprojPopUp

        let runtimePopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        runtimePopUp.isEnabled = false
        for option in CustomASRRuntimeOption.allCases {
            let item = NSMenuItem(title: option.displayLabel, action: nil, keyEquivalent: "")
            item.representedObject = option.rawValue
            runtimePopUp.menu?.addItem(item)
        }
        runtimePopUp.translatesAutoresizingMaskIntoConstraints = false
        hfRuntimePopUp = runtimePopUp

        let langPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
        let allItem = NSMenuItem(title: "All Languages (Multilingual + Auto-detect)", action: nil, keyEquivalent: "")
        allItem.representedObject = ["*"]
        langPopUp.menu?.addItem(allItem)
        langPopUp.menu?.addItem(.separator())
        for lang in ASRModelCatalog.shared.languages where lang.id != "auto" {
            let item = NSMenuItem(title: "\(lang.title) (\(lang.id))", action: nil, keyEquivalent: "")
            item.representedObject = [lang.id]
            langPopUp.menu?.addItem(item)
        }
        langPopUp.selectItem(at: 0)
        langPopUp.isEnabled = false
        langPopUp.translatesAutoresizingMaskIntoConstraints = false
        hfLanguagesPopUp = langPopUp

        let nameField = NSTextField()
        nameField.placeholderString = "Auto-filled after fetching files"
        nameField.isEnabled = false
        nameField.translatesAutoresizingMaskIntoConstraints = false
        hfDisplayNameField = nameField

        let formStack = NSStackView(views: [
            makeFormRow(label: "Model file:", control: weightPopUp),
            makeFormRow(label: "Projector (mmproj):", control: mmprojPopUp),
            makeFormRow(label: "Runtime:", control: runtimePopUp),
            makeFormRow(label: "Languages:", control: langPopUp),
            makeFormRow(label: "Display name:", control: nameField),
        ])
        formStack.orientation = .vertical
        formStack.alignment = .leading
        formStack.spacing = 10
        formStack.translatesAutoresizingMaskIntoConstraints = false

        let cancelBtn = makeActionButton(title: "Cancel", action: #selector(handleCancelAddHFModel))
        cancelBtn.keyEquivalent = "\u{1b}"
        let downloadBtn = makeActionButton(title: "Download & Add", action: #selector(handleConfirmAddHFModel))
        downloadBtn.keyEquivalent = "\r"
        downloadBtn.bezelColor = .controlAccentColor
        downloadBtn.isEnabled = false
        hfDownloadButton = downloadBtn

        let footer = NSStackView(views: [NSView(), cancelBtn, downloadBtn])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 8
        footer.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(titleLabel)
        content.addSubview(subtitleLabel)
        content.addSubview(repoRow)
        content.addSubview(statusLabel)
        content.addSubview(formStack)
        content.addSubview(footer)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            titleLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            repoRow.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 14),
            repoRow.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            repoRow.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            statusLabel.topAnchor.constraint(equalTo: repoRow.bottomAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            formStack.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 14),
            formStack.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            formStack.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            weightPopUp.widthAnchor.constraint(equalToConstant: 360),
            mmprojPopUp.widthAnchor.constraint(equalToConstant: 360),
            runtimePopUp.widthAnchor.constraint(equalToConstant: 360),
            langPopUp.widthAnchor.constraint(equalToConstant: 360),
            nameField.widthAnchor.constraint(equalToConstant: 360),

            footer.topAnchor.constraint(greaterThanOrEqualTo: formStack.bottomAnchor, constant: 14),
            footer.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18),
        ])

        hfSheet = sheet
        parentWindow.beginSheet(sheet) { [weak self] _ in
            self?.clearHFSheetState()
        }
        sheet.makeFirstResponder(repoField)
    }

    @objc private func handleFetchHFRepoClicked() {
        guard let repoInput = hfRepoField?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
              !repoInput.isEmpty else {
            hfStatusLabel?.stringValue = "Enter a Hugging Face repository ID or URL."
            hfStatusLabel?.textColor = MainWindowTheme.stateRecording
            hfStatusLabel?.isHidden = false
            return
        }

        hfFetchTask?.cancel()
        hfFetchGeneration += 1
        let generation = hfFetchGeneration

        hfFetchButton?.isEnabled = false
        hfDownloadButton?.isEnabled = false
        hfSpinner?.startAnimation(nil)
        hfStatusLabel?.stringValue = "Fetching repository files from Hugging Face…"
        hfStatusLabel?.textColor = .secondaryLabelColor
        hfStatusLabel?.isHidden = false

        hfFetchTask = Task { [weak self] in
            do {
                let result = try await HuggingFaceModelInspector.inspect(repoInput: repoInput)
                await MainActor.run {
                    guard let self, self.hfSheet != nil, self.hfFetchGeneration == generation else { return }
                    self.hfFetchTask = nil
                    self.hfSpinner?.stopAnimation(nil)
                    self.hfFetchButton?.isEnabled = true
                    self.applyHFInspectionResult(result)
                }
            } catch {
                await MainActor.run {
                    guard let self, self.hfSheet != nil, self.hfFetchGeneration == generation else { return }
                    self.hfFetchTask = nil
                    self.hfSpinner?.stopAnimation(nil)
                    self.hfFetchButton?.isEnabled = true
                    self.hfInspectionResult = nil
                    self.hfWeightPopUp?.isEnabled = false
                    self.hfMMProjPopUp?.isEnabled = false
                    self.hfRuntimePopUp?.isEnabled = false
                    self.hfLanguagesPopUp?.isEnabled = false
                    self.hfDisplayNameField?.isEnabled = false
                    self.hfDownloadButton?.isEnabled = false
                    self.hfStatusLabel?.stringValue = error.localizedDescription
                    self.hfStatusLabel?.textColor = MainWindowTheme.stateRecording
                    self.hfStatusLabel?.isHidden = false
                }
            }
        }
    }

    private func applyHFInspectionResult(_ result: HFRepoInspectionResult) {
        hfInspectionResult = result
        let weights = result.selectableWeightFiles
        guard let weightPopUp = hfWeightPopUp,
              let mmprojPopUp = hfMMProjPopUp,
              let runtimePopUp = hfRuntimePopUp else {
            return
        }

        weightPopUp.removeAllItems()
        for file in weights {
            let item = NSMenuItem(title: "\(file.rfilename) (\(file.formattedSize))", action: nil, keyEquivalent: "")
            item.representedObject = file.rfilename
            weightPopUp.menu?.addItem(item)
        }
        weightPopUp.selectItem(at: 0)
        weightPopUp.isEnabled = true

        mmprojPopUp.removeAllItems()
        let noneItem = NSMenuItem(title: "None (single-file model)", action: nil, keyEquivalent: "")
        noneItem.representedObject = ""
        mmprojPopUp.menu?.addItem(noneItem)
        for file in result.mmprojFiles {
            let item = NSMenuItem(title: "\(file.rfilename) (\(file.formattedSize))", action: nil, keyEquivalent: "")
            item.representedObject = file.rfilename
            mmprojPopUp.menu?.addItem(item)
        }

        if let idx = runtimePopUp.menu?.items.firstIndex(where: { ($0.representedObject as? String) == result.suggestedRuntime.rawValue }) {
            runtimePopUp.selectItem(at: idx)
        }
        runtimePopUp.isEnabled = true
        hfLanguagesPopUp?.isEnabled = true
        hfDisplayNameField?.isEnabled = true
        hfDownloadButton?.isEnabled = true

        updateHFControlsForSelectedWeight()

        let countText = "\(weights.count) model file\(weights.count == 1 ? "" : "s")"
        let mmCount = result.mmprojFiles.count
        let mmText = mmCount > 0 ? ", \(mmCount) mmproj file\(mmCount == 1 ? "" : "s")" : ""
        hfStatusLabel?.stringValue = "Found \(countText)\(mmText) in \(result.repoID)."
        hfStatusLabel?.textColor = MainWindowTheme.stateSaved
        hfStatusLabel?.isHidden = false
    }

    @objc private func handleHFWeightSelectionChanged() {
        updateHFControlsForSelectedWeight()
    }

    private func updateHFControlsForSelectedWeight() {
        guard let result = hfInspectionResult,
              let selectedName = hfWeightPopUp?.selectedItem?.representedObject as? String,
              let weight = result.selectableWeightFiles.first(where: { $0.rfilename == selectedName }) else {
            return
        }

        if weight.isWhisperBin {
            hfMMProjPopUp?.selectItem(at: 0)
            hfMMProjPopUp?.isEnabled = false
            if let idx = hfRuntimePopUp?.menu?.items.firstIndex(where: { ($0.representedObject as? String) == CustomASRRuntimeOption.whisperCpp.rawValue }) {
                hfRuntimePopUp?.selectItem(at: idx)
            }
        } else {
            hfMMProjPopUp?.isEnabled = !result.mmprojFiles.isEmpty
            if let suggestedMM = result.suggestedMMProj(for: weight),
               let idx = hfMMProjPopUp?.menu?.items.firstIndex(where: { ($0.representedObject as? String) == suggestedMM.rfilename }) {
                hfMMProjPopUp?.selectItem(at: idx)
            } else {
                hfMMProjPopUp?.selectItem(at: 0)
            }
            let suggestedRuntime = HuggingFaceModelInspector.suggestRuntime(repoID: result.repoID, firstFile: weight)
            if let idx = hfRuntimePopUp?.menu?.items.firstIndex(where: { ($0.representedObject as? String) == suggestedRuntime.rawValue }) {
                hfRuntimePopUp?.selectItem(at: idx)
            }
        }

        hfDisplayNameField?.stringValue = HuggingFaceModelInspector.defaultDisplayName(repoID: result.repoID, weightFile: weight)
    }

    @objc private func handleCancelAddHFModel() {
        guard let parentWindow = self.window, let sheet = hfSheet else { return }
        parentWindow.endSheet(sheet, returnCode: .cancel)
    }

    @objc private func handleConfirmAddHFModel() {
        guard let result = hfInspectionResult,
              let selectedName = hfWeightPopUp?.selectedItem?.representedObject as? String,
              let weight = result.selectableWeightFiles.first(where: { $0.rfilename == selectedName }),
              let runtimeRaw = hfRuntimePopUp?.selectedItem?.representedObject as? String,
              let runtimeOption = CustomASRRuntimeOption(rawValue: runtimeRaw) else {
            return
        }

        let mmprojName = hfMMProjPopUp?.selectedItem?.representedObject as? String ?? ""
        let mmprojFile = mmprojName.isEmpty ? nil : result.mmprojFiles.first(where: { $0.rfilename == mmprojName })
        let languages = (hfLanguagesPopUp?.selectedItem?.representedObject as? [String]) ?? ["*"]
        let displayName = hfDisplayNameField?.stringValue ?? ""

        let spec = HuggingFaceModelInspector.buildModelSpec(
            repoID: result.repoID,
            displayName: displayName,
            weightFile: weight,
            mmprojFile: mmprojFile,
            runtimeOption: runtimeOption,
            supportedLanguages: languages
        )

        actions.onAddCustomModel(spec)
        actions.onSettingsChanged()
        if let parentWindow = self.window, let sheet = hfSheet {
            parentWindow.endSheet(sheet, returnCode: .OK)
        }
    }

    @objc private func handleCancelModelDownloadClicked(_ sender: NSButton) {
        guard let modelID = sender.identifier?.rawValue else { return }
        actions.onCancelModelDownload(modelID)
    }

    @objc private func handleDeleteModelClicked(_ sender: NSButton) {
        guard let modelID = sender.identifier?.rawValue,
              let model = ASRModelCatalog.shared.model(id: modelID) else {
            return
        }
        let isCustom = ASRModelCatalog.shared.isCustomModel(id: modelID)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = isCustom
            ? L10n.tr("alert.delete_model.custom_title", model.name)
            : L10n.tr("alert.delete_model.title", model.name)
        alert.informativeText = isCustom
            ? L10n.tr("alert.delete_model.custom_body", model.formattedDiskSize)
            : L10n.tr("alert.delete_model.body", model.formattedDiskSize)
        alert.addButton(withTitle: isCustom ? L10n.tr("alert.delete_model.remove_delete") : L10n.tr("common.move_to_trash"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.actions.onDeleteModel(modelID)
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(alert.runModal())
        }
    }

    @objc private func handleCustomOpenAIFieldsChanged(_ sender: NSTextField) {
        if persistCustomOpenAIFields() {
            actions.onSettingsChanged()
        }
    }

    @discardableResult
    private func persistCustomOpenAIFields() -> Bool {
        guard let views = cloudProviderRowViews[.customOpenAI] else { return true }
        var nextBaseURL = settings.customOpenAIBaseURL
        if let baseField = views.baseURLField {
            let raw = baseField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                nextBaseURL = ""
            } else if KeychainHelper.validateCustomOpenAIBaseURL(raw) != nil {
                nextBaseURL = raw
            } else {
                cloudTestMessages[.customOpenAI] = (false, "Use a valid https:// base URL (or http://localhost) without embedded credentials or query strings.")
                updateCloudProviderRow(views, state: currentState)
                return false
            }
        }
        settings.customOpenAIBaseURL = nextBaseURL
        if let modelField = views.modelIDField {
            settings.customOpenAIModelID = modelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return true
    }

    @objc private func handleSaveCloudKeyClicked(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let provider = CloudASRProvider(rawValue: raw),
              let views = cloudProviderRowViews[provider] else {
            return
        }
        if provider == .customOpenAI && !persistCustomOpenAIFields() {
            return
        }
        let key = views.keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            if provider == .customOpenAI {
                cloudTestGenerations[provider] = (cloudTestGenerations[provider] ?? 0) &+ 1
                inFlightCloudTests.remove(provider)
                cloudTestMessages[provider] = (true, "Endpoint settings saved.")
                updateCloudProviderRow(views, state: currentState)
                actions.onSettingsChanged()
                return
            }
            cloudTestGenerations[provider] = (cloudTestGenerations[provider] ?? 0) &+ 1
            inFlightCloudTests.remove(provider)
            cloudTestMessages[provider] = (false, "Paste an API key before saving.")
            updateCloudProviderRow(views, state: currentState)
            return
        }
        cloudTestGenerations[provider] = (cloudTestGenerations[provider] ?? 0) &+ 1
        inFlightCloudTests.remove(provider)
        let saved = actions.onSaveCloudKey(provider, key)
        if saved {
            // Clear the input immediately so the key doesn't linger in memory/UI.
            views.keyField.stringValue = ""
            if var state = currentState {
                state.configuredCloudProviders.insert(provider)
                currentState = state
                pendingState = state
            }
            cloudTestMessages[provider] = (true, "Saved in Keychain.")
        } else {
            cloudTestMessages[provider] = (false, "Could not save API key to Keychain.")
        }
        if let currentViews = cloudProviderRowViews[provider] {
            updateCloudProviderRow(currentViews, state: currentState)
        }
        actions.onSettingsChanged()
    }

    @objc private func handleDeleteCloudKeyClicked(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let provider = CloudASRProvider(rawValue: raw),
              let views = cloudProviderRowViews[provider] else {
            return
        }
        views.keyField.stringValue = ""
        cloudTestGenerations[provider] = (cloudTestGenerations[provider] ?? 0) &+ 1
        inFlightCloudTests.remove(provider)
        cloudTestMessages[provider] = nil
        if var state = currentState {
            state.configuredCloudProviders.remove(provider)
            currentState = state
            pendingState = state
        }
        actions.onDeleteCloudKey(provider)
        if let currentViews = cloudProviderRowViews[provider] {
            updateCloudProviderRow(currentViews, state: currentState)
        }
        actions.onSettingsChanged()
    }

    @objc private func handleTestCloudKeyClicked(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let provider = CloudASRProvider(rawValue: raw),
              let views = cloudProviderRowViews[provider] else {
            return
        }
        if provider == .customOpenAI && !persistCustomOpenAIFields() {
            return
        }
        let pendingKey = views.keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseURL = views.baseURLField?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? settings.customOpenAIBaseURL
        let modelID = views.modelIDField?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? settings.customOpenAIModelID

        let nextGeneration = (cloudTestGenerations[provider] ?? 0) &+ 1
        cloudTestGenerations[provider] = nextGeneration
        inFlightCloudTests.insert(provider)
        updateCloudProviderRow(views, state: currentState)

        actions.onTestCloudProvider(provider, pendingKey, baseURL, modelID) { [weak self] ok, message in
            let applyResult = { [weak self] in
                guard let self, self.cloudTestGenerations[provider] == nextGeneration else { return }
                self.inFlightCloudTests.remove(provider)
                self.cloudTestMessages[provider] = (ok, message)
                if let currentViews = self.cloudProviderRowViews[provider] {
                    self.updateCloudProviderRow(currentViews, state: self.currentState)
                }
            }
            if Thread.isMainThread {
                applyResult()
            } else {
                DispatchQueue.main.async(execute: applyResult)
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
