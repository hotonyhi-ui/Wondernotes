import AppKit
import Carbon
import Foundation
import ServiceManagement

extension Notification.Name {
    static let appLanguageDidChange = Notification.Name("com.tony.lecturenotes.appLanguageDidChange")
}

enum AppAppearance: String, CaseIterable {
    case system
    case light
    case dark

    var displayTitle: String {
        switch self {
        case .system: return L10n.tr("settings.appearance.system")
        case .light: return L10n.tr("settings.appearance.light")
        case .dark: return L10n.tr("settings.appearance.dark")
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

struct HotKeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var enabled: Bool

    static let defaultScratchpad = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_N),
        carbonModifiers: UInt32(controlKey | optionKey),
        enabled: true
    )
    static let defaultPause = HotKeyBinding(
        keyCode: 35,
        carbonModifiers: UInt32(controlKey | optionKey),
        enabled: true
    )
    static let defaultStop = HotKeyBinding(
        keyCode: 1,
        carbonModifiers: UInt32(controlKey | optionKey),
        enabled: true
    )

    static func isValid(keyCode: UInt32, carbonModifiers: UInt32) -> Bool {
        // Reject modifier-only key codes (Cmd, Shift, CapsLock, Option, Control, Fn variants).
        if (54...63).contains(keyCode) {
            return false
        }
        let requiredMask = UInt32(cmdKey | controlKey | optionKey)
        return (carbonModifiers & requiredMask) != 0
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) {
            result |= UInt32(controlKey)
        }
        if flags.contains(.option) {
            result |= UInt32(optionKey)
        }
        if flags.contains(.shift) {
            result |= UInt32(shiftKey)
        }
        if flags.contains(.command) {
            result |= UInt32(cmdKey)
        }
        return result
    }

    var displayString: String {
        var symbols = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { symbols += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { symbols += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { symbols += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { symbols += "⌘" }
        return symbols + Self.keyName(for: keyCode)
    }

    var conflictsKeySignature: String {
        "\(keyCode):\(carbonModifiers)"
    }

    private static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_Escape: return "Escape"
        case kVK_Delete: return "Delete"
        case kVK_ForwardDelete: return "Forward Delete"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Grave: return "`"
        default: return "Key \(keyCode)"
        }
    }
}

enum RecordingsCleanupPolicy: String, CaseIterable {
    case olderThan7Days
    case olderThan30Days
    case allExceptLatest

    var displayTitle: String {
        switch self {
        case .olderThan7Days: return L10n.tr("settings.cleanup.older_7_days")
        case .olderThan30Days: return L10n.tr("settings.cleanup.older_30_days")
        case .allExceptLatest: return L10n.tr("settings.cleanup.all_except_latest")
        }
    }
}

struct RecordingsStorageStats: Equatable {
    let fileCount: Int
    let totalBytes: Int64

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
}

enum RecordingsStorageHelper {
    static var defaultRecordingsDirectory: URL {
        LectureNotesPaths.recordingsDirectoryURL
    }

    static let excludedLibraryFileNames: Set<String> = [
        "library.json",
        "library.json.tmp",
    ]

    private static let lectureStampRegex = try! NSRegularExpression(
        pattern: #"^lecture-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:-\d+)?(?=\.|$)"#
    )

    private static let knownSuffixes = [
        ".txt.segments.json",
        ".live.segments.json",
        ".segments.json",
        ".txt.words.json",
        ".live.words.json",
        ".words.json",
        ".notes.txt",
        ".m4a",
        ".txt",
        ".md",
    ]

    static func stem(for fileURL: URL) -> String {
        let name = fileURL.lastPathComponent
        let nsRange = NSRange(name.startIndex..<name.endIndex, in: name)
        if let match = lectureStampRegex.firstMatch(in: name, range: nsRange),
           let range = Range(match.range, in: name) {
            return String(name[range])
        }

        let lowered = name.lowercased()
        for suffix in knownSuffixes where lowered.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    static func stats(in directory: URL = defaultRecordingsDirectory) -> RecordingsStorageStats {
        let entries = nonHiddenFiles(in: directory, keys: [.isDirectoryKey, .fileSizeKey])
        var fileCount = 0
        var totalBytes: Int64 = 0

        for entry in entries {
            fileCount += 1
            if let size = entry.values?.fileSize {
                totalBytes += Int64(size)
            }
        }

        return RecordingsStorageStats(fileCount: fileCount, totalBytes: totalBytes)
    }

    static func filesToRecycle(
        in directory: URL = defaultRecordingsDirectory,
        policy: RecordingsCleanupPolicy,
        activeRecordingURL: URL?,
        now: Date = Date()
    ) -> [URL] {
        let entries = nonHiddenFiles(in: directory, keys: [.isDirectoryKey, .contentModificationDateKey])
        guard !entries.isEmpty else { return [] }

        var grouped: [String: (urls: [URL], newestDate: Date)] = [:]
        for entry in entries {
            let groupStem = stem(for: entry.url)
            let modDate = entry.values?.contentModificationDate ?? .distantPast
            if var existing = grouped[groupStem] {
                existing.urls.append(entry.url)
                if modDate > existing.newestDate {
                    existing.newestDate = modDate
                }
                grouped[groupStem] = existing
            } else {
                grouped[groupStem] = (urls: [entry.url], newestDate: modDate)
            }
        }

        let activeStem = activeRecordingURL.map { stem(for: $0) }
        var toRecycle: [URL] = []

        switch policy {
        case .allExceptLatest:
            let latestStem = grouped.max { lhs, rhs in
                if lhs.value.newestDate != rhs.value.newestDate {
                    return lhs.value.newestDate < rhs.value.newestDate
                }
                return lhs.key < rhs.key
            }?.key

            for (groupStem, group) in grouped {
                if groupStem == latestStem || groupStem == activeStem {
                    continue
                }
                toRecycle.append(contentsOf: group.urls)
            }

        case .olderThan7Days:
            let cutoff = now.addingTimeInterval(-7 * 86400)
            for (groupStem, group) in grouped where groupStem != activeStem && group.newestDate < cutoff {
                toRecycle.append(contentsOf: group.urls)
            }

        case .olderThan30Days:
            let cutoff = now.addingTimeInterval(-30 * 86400)
            for (groupStem, group) in grouped where groupStem != activeStem && group.newestDate < cutoff {
                toRecycle.append(contentsOf: group.urls)
            }
        }

        return toRecycle.sorted { $0.path < $1.path }
    }

    static func relatedFiles(
        forStem targetStem: String,
        in directory: URL = defaultRecordingsDirectory
    ) -> [URL] {
        let entries = nonHiddenFiles(in: directory, keys: [.isDirectoryKey])
        return entries
            .map(\.url)
            .filter { stem(for: $0) == targetStem }
            .sorted { $0.path < $1.path }
    }

    static func recycle(urls: [URL], completion: @escaping (Int, Error?) -> Void) {
        guard !urls.isEmpty else {
            completion(0, nil)
            return
        }
        NSWorkspace.shared.recycle(urls) { recycledURLs, error in
            completion(recycledURLs.count, error)
        }
    }

    private static func nonHiddenFiles(
        in directory: URL,
        keys: [URLResourceKey]
    ) -> [(url: URL, values: URLResourceValues?)] {
        var requestKeys = Set(keys)
        requestKeys.insert(.isSymbolicLinkKey)
        requestKeys.insert(.isRegularFileKey)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(requestKeys),
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url in
            let name = url.lastPathComponent
            if name.hasPrefix(".") || excludedLibraryFileNames.contains(name.lowercased()) {
                return nil
            }
            let values = try? url.resourceValues(forKeys: requestKeys)
            if values?.isDirectory == true || values?.isSymbolicLink == true || values?.isRegularFile != true {
                return nil
            }
            return (url: url, values: values)
        }
    }
}

enum EditingToolbarMode: String, CaseIterable {
    case top = "top"
    case following = "following"
    case hidden = "hidden"

    var displayTitle: String {
        switch self {
        case .top: return L10n.tr("settings.toolbar.mode.top")
        case .following: return L10n.tr("settings.toolbar.mode.following")
        case .hidden: return L10n.tr("settings.toolbar.mode.hidden")
        }
    }

    var modeDescription: String {
        switch self {
        case .top: return L10n.tr("settings.toolbar.mode.top.desc")
        case .following: return L10n.tr("settings.toolbar.mode.following.desc")
        case .hidden: return L10n.tr("settings.toolbar.mode.hidden.desc")
        }
    }
}

struct EditingToolbarPreferences: Equatable {
    static let validHighlightColorRaws = ["defaultYellow", "red", "orange", "yellow", "green", "blue", "purple"]

    var mode: EditingToolbarMode = .top
    var alsoShowFloatingOnSelection: Bool = false
    var defaultHighlightColorRaw: String = "defaultYellow"
    var showUndoRedoGroup: Bool = true
    var showHeadingsGroup: Bool = true
    var showInlineFormatGroup: Bool = true
    var showListsGroup: Bool = true
    var showBlocksInsertGroup: Bool = true
}

final class AppSettings: @unchecked Sendable {
    static let shared = AppSettings()
    static var defaultVaultPath: String { NotesDestination.defaultFolderPath }
    static let defaultPinnedLanguageIDs = ["en_US", "zh_TW", "yue_HK", "auto"]

    private enum Keys {
        static let appLanguage = "appLanguage"
        static let appearance = "appAppearance"
        static let showFloatingPillOnLaunch = "showFloatingMiniPill"
        static let notifySilenceDetected = "notifySilenceDetected"
        static let notifyNoteSaved = "notifyNoteSaved"
        static let defaultLocaleIdentifier = "transcriptionLocaleIdentifier"
        static let defaultTemplateID = "selectedNoteTemplateID"
        static let liveTranscriptEnabled = "liveTranscriptEnabled"
        static let liveTranscriptChunkSeconds = "liveTranscriptChunkSeconds"
        static let silenceAlertEnabled = "silenceAlertEnabled"
        static let silenceAlertSeconds = "silenceAlertSeconds"
        static let showTranscriptDrawerByDefault = "showMainTranscriptDrawer"
        static let showSummaryInspectorByDefault = "showMainSummaryInspector"
        static let editingToolbarMode = "editingToolbarMode"
        static let editingToolbarFloatingInTopMode = "editingToolbarFloatingInTopMode"
        static let editingToolbarDefaultHighlightColor = "editingToolbarDefaultHighlightColor"
        static let editingToolbarShowUndoRedo = "editingToolbarShowUndoRedo"
        static let editingToolbarShowHeadings = "editingToolbarShowHeadings"
        static let editingToolbarShowInlineFormat = "editingToolbarShowInlineFormat"
        static let editingToolbarShowLists = "editingToolbarShowLists"
        static let editingToolbarShowBlocksInsert = "editingToolbarShowBlocksInsert"
        static let obsidianVaultPath = "obsidianVaultPath"
        static let chosenObsidianVaultPath = "chosenObsidianVaultPath"
        static let hasChosenNotesFolder = "hasChosenNotesFolder"
        static let stopServersOnQuit = "stopLlamaServersOnQuit"
        static let serverIdleTimeoutSeconds = "serverIdleTimeoutSeconds"
        static let scratchpadHotKey = "hotKeyScratchpad"
        static let pauseHotKey = "hotKeyPause"
        static let stopHotKey = "hotKeyStop"
        static let pinnedLanguageIDs = "pinnedLanguageIDs"
        static let modelIDByLanguage = "modelIDByLanguage"
        static let useFastLocalModelForLivePreview = "useFastLocalModelForLivePreview"
        static let fastLivePreviewModelID = "fastLivePreviewModelID"
        static let customOpenAIBaseURL = "customOpenAIBaseURL"
        static let customOpenAIModelID = "customOpenAIModelID"
    }

    private let defaults: UserDefaults
    private let environment: [String: String]

    init(
        defaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.defaults = defaults
        self.environment = environment
    }

    var appLanguage: AppLanguage {
        get {
            guard let raw = defaults.string(forKey: Keys.appLanguage),
                  let parsed = AppLanguage(rawValue: raw) else {
                return .system
            }
            return parsed
        }
        set {
            let previous = appLanguage
            defaults.set(newValue.rawValue, forKey: Keys.appLanguage)
            guard previous != newValue else { return }
            if Thread.isMainThread {
                NotificationCenter.default.post(name: .appLanguageDidChange, object: self)
            } else {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    NotificationCenter.default.post(name: .appLanguageDidChange, object: self)
                }
            }
        }
    }

    var appearance: AppAppearance {
        get {
            guard let raw = defaults.string(forKey: Keys.appearance),
                  let parsed = AppAppearance(rawValue: raw) else {
                return .system
            }
            return parsed
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appearance)
        }
    }

    var showFloatingPillOnLaunch: Bool {
        get { bool(forKey: Keys.showFloatingPillOnLaunch, default: false) }
        set { defaults.set(newValue, forKey: Keys.showFloatingPillOnLaunch) }
    }

    var notifySilenceDetected: Bool {
        get { bool(forKey: Keys.notifySilenceDetected, default: true) }
        set { defaults.set(newValue, forKey: Keys.notifySilenceDetected) }
    }

    var notifyNoteSaved: Bool {
        get { bool(forKey: Keys.notifyNoteSaved, default: true) }
        set { defaults.set(newValue, forKey: Keys.notifyNoteSaved) }
    }

    var defaultLocaleIdentifier: String {
        get {
            guard let raw = defaults.string(forKey: Keys.defaultLocaleIdentifier)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return "en_US"
            }
            return Self.migrateLanguageID(raw)
        }
        set {
            let migrated = Self.migrateLanguageID(newValue)
            defaults.set(migrated.isEmpty ? "en_US" : migrated, forKey: Keys.defaultLocaleIdentifier)
        }
    }

    var pinnedLanguageIDs: [String] {
        get {
            guard let stored = defaults.stringArray(forKey: Keys.pinnedLanguageIDs) else {
                return Self.defaultPinnedLanguageIDs
            }
            let normalized = Self.normalizedUniqueLanguageIDs(stored)
            return normalized.isEmpty ? Self.defaultPinnedLanguageIDs : normalized
        }
        set {
            let normalized = Self.normalizedUniqueLanguageIDs(newValue)
            defaults.set(normalized.isEmpty ? Self.defaultPinnedLanguageIDs : normalized, forKey: Keys.pinnedLanguageIDs)
        }
    }

    var modelIDByLanguage: [String: String] {
        get {
            let rawDict: [String: String]
            if let data = defaults.data(forKey: Keys.modelIDByLanguage),
               let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
                rawDict = decoded
            } else if let plistDict = defaults.dictionary(forKey: Keys.modelIDByLanguage) as? [String: String] {
                rawDict = plistDict
            } else {
                return [:]
            }

            var migrated: [String: String] = [:]
            // Prefer explicit canonical keys over legacy aliases when both are present.
            let orderedEntries = rawDict.sorted { lhs, rhs in
                let lhsTrimmed = lhs.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let rhsTrimmed = rhs.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let lhsIsCanonical = Self.migrateLanguageID(lhsTrimmed) == lhsTrimmed
                let rhsIsCanonical = Self.migrateLanguageID(rhsTrimmed) == rhsTrimmed
                if lhsIsCanonical != rhsIsCanonical {
                    return !lhsIsCanonical
                }
                return lhs.key < rhs.key
            }
            for (rawKey, rawValue) in orderedEntries {
                let key = Self.migrateLanguageID(rawKey)
                let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !key.isEmpty && !value.isEmpty {
                    migrated[key] = value
                }
            }
            return migrated
        }
        set {
            var cleaned: [String: String] = [:]
            for (rawKey, rawValue) in newValue {
                let key = Self.migrateLanguageID(rawKey)
                let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !key.isEmpty && !value.isEmpty {
                    cleaned[key] = value
                }
            }
            if let data = try? JSONEncoder().encode(cleaned) {
                defaults.set(data, forKey: Keys.modelIDByLanguage)
            }
        }
    }

    func selectedModelID(for languageID: String) -> String? {
        let key = Self.migrateLanguageID(languageID)
        return modelIDByLanguage[key]
    }

    func setSelectedModelID(_ modelID: String?, for languageID: String) {
        let key = Self.migrateLanguageID(languageID)
        guard !key.isEmpty else { return }
        var map = modelIDByLanguage
        let trimmed = modelID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            map.removeValue(forKey: key)
        } else {
            map[key] = trimmed
        }
        modelIDByLanguage = map
    }

    var useFastLocalModelForLivePreview: Bool {
        get { bool(forKey: Keys.useFastLocalModelForLivePreview, default: false) }
        set { defaults.set(newValue, forKey: Keys.useFastLocalModelForLivePreview) }
    }

    var fastLivePreviewModelID: String {
        get {
            guard let raw = defaults.string(forKey: Keys.fastLivePreviewModelID)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return "auto"
            }
            return raw
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? "auto" : trimmed, forKey: Keys.fastLivePreviewModelID)
        }
    }

    var customOpenAIBaseURL: String {
        get {
            guard let raw = defaults.string(forKey: Keys.customOpenAIBaseURL)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  KeychainHelper.validateCustomOpenAIBaseURL(raw) != nil else {
                return ""
            }
            return raw
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                defaults.set("", forKey: Keys.customOpenAIBaseURL)
                return
            }
            guard KeychainHelper.validateCustomOpenAIBaseURL(trimmed) != nil else {
                return
            }
            defaults.set(trimmed, forKey: Keys.customOpenAIBaseURL)
        }
    }

    var customOpenAIModelID: String {
        get {
            defaults.string(forKey: Keys.customOpenAIModelID)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        set {
            defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.customOpenAIModelID)
        }
    }

    var defaultTemplateID: String {
        get {
            guard let raw = defaults.string(forKey: Keys.defaultTemplateID)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return TemplateStore.defaultTemplateID
            }
            return raw
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? TemplateStore.defaultTemplateID : trimmed, forKey: Keys.defaultTemplateID)
        }
    }

    var liveTranscriptEnabled: Bool {
        get { bool(forKey: Keys.liveTranscriptEnabled, default: true) }
        set { defaults.set(newValue, forKey: Keys.liveTranscriptEnabled) }
    }

    var liveTranscriptChunkSeconds: Double {
        get { max(2.0, double(forKey: Keys.liveTranscriptChunkSeconds, default: 6.0)) }
        set {
            guard newValue.isFinite else { return }
            defaults.set(max(2.0, newValue), forKey: Keys.liveTranscriptChunkSeconds)
        }
    }

    var silenceAlertEnabled: Bool {
        get { bool(forKey: Keys.silenceAlertEnabled, default: true) }
        set { defaults.set(newValue, forKey: Keys.silenceAlertEnabled) }
    }

    var silenceAlertSeconds: Double {
        get { max(1.0, double(forKey: Keys.silenceAlertSeconds, default: 12.0)) }
        set {
            guard newValue.isFinite else { return }
            defaults.set(max(1.0, newValue), forKey: Keys.silenceAlertSeconds)
        }
    }

    var effectiveSilenceAlertSeconds: Double {
        if let override = positiveEnvironmentDouble(forKey: "LECTURE_NOTES_SILENCE_SECONDS") {
            return override
        }
        return silenceAlertSeconds
    }

    var showTranscriptDrawerByDefault: Bool {
        get { bool(forKey: Keys.showTranscriptDrawerByDefault, default: false) }
        set { defaults.set(newValue, forKey: Keys.showTranscriptDrawerByDefault) }
    }

    var showSummaryInspectorByDefault: Bool {
        get { bool(forKey: Keys.showSummaryInspectorByDefault, default: false) }
        set { defaults.set(newValue, forKey: Keys.showSummaryInspectorByDefault) }
    }

    var editingToolbarMode: EditingToolbarMode {
        get {
            guard let raw = defaults.string(forKey: Keys.editingToolbarMode),
                  let parsed = EditingToolbarMode(rawValue: raw) else {
                return .top
            }
            return parsed
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.editingToolbarMode)
        }
    }

    var editingToolbarFloatingInTopMode: Bool {
        get { bool(forKey: Keys.editingToolbarFloatingInTopMode, default: false) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarFloatingInTopMode) }
    }

    var editingToolbarDefaultHighlightColorRaw: String {
        get {
            guard let raw = defaults.string(forKey: Keys.editingToolbarDefaultHighlightColor),
                  EditingToolbarPreferences.validHighlightColorRaws.contains(raw) else {
                return "defaultYellow"
            }
            return raw
        }
        set {
            let safe = EditingToolbarPreferences.validHighlightColorRaws.contains(newValue) ? newValue : "defaultYellow"
            defaults.set(safe, forKey: Keys.editingToolbarDefaultHighlightColor)
        }
    }

    var editingToolbarShowUndoRedo: Bool {
        get { bool(forKey: Keys.editingToolbarShowUndoRedo, default: true) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarShowUndoRedo) }
    }

    var editingToolbarShowHeadings: Bool {
        get { bool(forKey: Keys.editingToolbarShowHeadings, default: true) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarShowHeadings) }
    }

    var editingToolbarShowInlineFormat: Bool {
        get { bool(forKey: Keys.editingToolbarShowInlineFormat, default: true) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarShowInlineFormat) }
    }

    var editingToolbarShowLists: Bool {
        get { bool(forKey: Keys.editingToolbarShowLists, default: true) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarShowLists) }
    }

    var editingToolbarShowBlocksInsert: Bool {
        get { bool(forKey: Keys.editingToolbarShowBlocksInsert, default: true) }
        set { defaults.set(newValue, forKey: Keys.editingToolbarShowBlocksInsert) }
    }

    var editingToolbarPreferences: EditingToolbarPreferences {
        get {
            EditingToolbarPreferences(
                mode: editingToolbarMode,
                alsoShowFloatingOnSelection: editingToolbarFloatingInTopMode,
                defaultHighlightColorRaw: editingToolbarDefaultHighlightColorRaw,
                showUndoRedoGroup: editingToolbarShowUndoRedo,
                showHeadingsGroup: editingToolbarShowHeadings,
                showInlineFormatGroup: editingToolbarShowInlineFormat,
                showListsGroup: editingToolbarShowLists,
                showBlocksInsertGroup: editingToolbarShowBlocksInsert
            )
        }
        set {
            editingToolbarMode = newValue.mode
            editingToolbarFloatingInTopMode = newValue.alsoShowFloatingOnSelection
            editingToolbarDefaultHighlightColorRaw = newValue.defaultHighlightColorRaw
            editingToolbarShowUndoRedo = newValue.showUndoRedoGroup
            editingToolbarShowHeadings = newValue.showHeadingsGroup
            editingToolbarShowInlineFormat = newValue.showInlineFormatGroup
            editingToolbarShowLists = newValue.showListsGroup
            editingToolbarShowBlocksInsert = newValue.showBlocksInsertGroup
        }
    }

    var obsidianVaultPath: String {
        get { notesFolderPath }
        set { notesFolderPath = newValue }
    }

    var notesFolderPath: String {
        get {
            guard let raw = defaults.string(forKey: Keys.obsidianVaultPath)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return Self.defaultVaultPath
            }
            return NotesDestination.resolvedExistingPath(raw)
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? Self.defaultVaultPath : trimmed, forKey: Keys.obsidianVaultPath)
        }
    }

    var storedNotesFolderPath: String {
        defaults.string(forKey: Keys.obsidianVaultPath)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var hasStoredNotesFolderPath: Bool {
        guard let raw = defaults.string(forKey: Keys.obsidianVaultPath)?
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !raw.isEmpty
    }

    var chosenObsidianVaultPath: String {
        get {
            guard let raw = defaults.string(forKey: Keys.chosenObsidianVaultPath)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return ""
            }
            return NotesDestination.resolvedExistingPath(raw)
        }
        set {
            defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.chosenObsidianVaultPath)
        }
    }

    var hasChosenNotesFolder: Bool {
        get {
            if defaults.object(forKey: Keys.hasChosenNotesFolder) != nil {
                return defaults.bool(forKey: Keys.hasChosenNotesFolder)
            }
            return hasStoredNotesFolderPath
        }
        set { defaults.set(newValue, forKey: Keys.hasChosenNotesFolder) }
    }

    @discardableResult
    func ensureNotesFolderExists() -> Bool {
        let resolved = NotesDestination.resolvedExistingPath(notesFolderPath)
        if resolved != notesFolderPath {
            notesFolderPath = resolved
        } else if let stored = defaults.string(forKey: Keys.obsidianVaultPath)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
                  !stored.isEmpty,
                  stored != resolved {
            notesFolderPath = resolved
        }
        return NotesDestination.ensureFolderExists(at: notesFolderPath)
    }

    var stopServersOnQuit: Bool {
        get { bool(forKey: Keys.stopServersOnQuit, default: true) }
        set { defaults.set(newValue, forKey: Keys.stopServersOnQuit) }
    }

    var serverIdleTimeoutSeconds: Double {
        get { max(0.0, double(forKey: Keys.serverIdleTimeoutSeconds, default: 900.0)) }
        set {
            guard newValue.isFinite else { return }
            defaults.set(max(0.0, newValue), forKey: Keys.serverIdleTimeoutSeconds)
        }
    }

    var effectiveServerIdleTimeoutSeconds: Double {
        if let override = positiveEnvironmentDouble(forKey: "LECTURE_NOTES_SERVER_IDLE_SECONDS") {
            return override
        }
        return serverIdleTimeoutSeconds
    }

    var scratchpadHotKey: HotKeyBinding {
        get { hotKey(forKey: Keys.scratchpadHotKey, default: .defaultScratchpad) }
        set { setHotKey(newValue, forKey: Keys.scratchpadHotKey) }
    }

    var pauseHotKey: HotKeyBinding {
        get { hotKey(forKey: Keys.pauseHotKey, default: .defaultPause) }
        set { setHotKey(newValue, forKey: Keys.pauseHotKey) }
    }

    var stopHotKey: HotKeyBinding {
        get { hotKey(forKey: Keys.stopHotKey, default: .defaultStop) }
        set { setHotKey(newValue, forKey: Keys.stopHotKey) }
    }

    func resetHotKeysToDefaults() {
        scratchpadHotKey = .defaultScratchpad
        pauseHotKey = .defaultPause
        stopHotKey = .defaultStop
    }

    static var isLaunchAtLoginSupported: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return false
        }
        return Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isLaunchAtLoginEnabled: Bool {
        guard isLaunchAtLoginSupported else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        guard isLaunchAtLoginSupported else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }

    private static func migrateLanguageID(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "qwen_yue_en" {
            return "yue_HK"
        }
        return trimmed
    }

    private static func normalizedUniqueLanguageIDs(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in values {
            let migrated = migrateLanguageID(raw)
            if !migrated.isEmpty && seen.insert(migrated).inserted {
                result.append(migrated)
            }
        }
        return result
    }

    private func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultValue
    }

    private func double(forKey key: String, default defaultValue: Double) -> Double {
        if let number = defaults.object(forKey: key) as? NSNumber {
            let value = number.doubleValue
            return value.isFinite ? value : defaultValue
        }
        return defaultValue
    }

    private func positiveEnvironmentDouble(forKey key: String) -> Double? {
        guard let raw = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              let value = Double(raw),
              value.isFinite,
              value > 0 else {
            return nil
        }
        return value
    }

    private func hotKey(forKey key: String, default defaultValue: HotKeyBinding) -> HotKeyBinding {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(HotKeyBinding.self, from: data) else {
            return defaultValue
        }
        return decoded
    }

    private func setHotKey(_ binding: HotKeyBinding, forKey key: String) {
        if let data = try? JSONEncoder().encode(binding) {
            defaults.set(data, forKey: key)
        }
    }
}
