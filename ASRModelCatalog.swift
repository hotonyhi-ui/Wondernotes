import Foundation

struct ASRLanguageSpec: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let isoCode: String
    let qwenName: String?
    let appleLocale: String?
    let defaultModelId: String
    let pinnedByDefault: Bool
    let legacyAliases: [String]
}

struct ASRModelFileSpec: Codable, Equatable {
    let filename: String
    let role: String
    let url: String?
    let sizeBytes: Int64
    let sha256: String?
}

enum ASRModelKind: String, Codable {
    case local
    case cloud
}

struct ASRModelSpec: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let shortName: String
    let kind: ASRModelKind
    let runtime: String
    let provider: String?
    let apiModel: String?
    let serverKey: String?
    let port: Int?
    let modelDir: String?
    let promptStyle: String?
    let chunkSeconds: Int?
    let files: [ASRModelFileSpec]
    let supportedLanguages: [String]
    let fastLiveEligible: Bool
    let diskSizeBytes: Int64
    let downloadable: Bool
    let summary: String

    var cloudProvider: CloudASRProvider? {
        guard let provider else { return nil }
        return CloudASRProvider(rawValue: provider)
    }

    var isServerBacked: Bool {
        serverKey != nil && port != nil
    }

    var isLocal: Bool {
        kind == .local
    }

    var isCloud: Bool {
        kind == .cloud
    }

    var isNativeStreaming: Bool {
        runtime == "apple_speech" || runtime == "llama_realtime" || runtime == "nemo_speech" || runtime == "cloud_gemini_live"
    }

    var formattedDiskSize: String {
        if diskSizeBytes > 0 {
            return ByteCountFormatter.string(fromByteCount: diskSizeBytes, countStyle: .file)
        }
        return isCloud ? "Cloud" : "Built-in"
    }

    func supports(languageID: String) -> Bool {
        supports(languageID: languageID, in: .shared)
    }

    func supports(languageID: String, in catalog: ASRModelCatalog) -> Bool {
        if supportedLanguages.contains("*") {
            return true
        }
        let normalizedInput = catalog.normalizedLanguageID(languageID)
        let canonicalSet = Set(supportedLanguages.map { catalog.normalizedLanguageID($0) })
        if canonicalSet.contains(normalizedInput) {
            return true
        }
        let underscored = normalizedInput.replacingOccurrences(of: "-", with: "_").lowercased()
        return supportedLanguages.contains {
            $0.replacingOccurrences(of: "-", with: "_").lowercased() == underscored
        }
    }
}

struct ASRCatalogDocument: Codable, Equatable {
    let version: Int
    let languages: [ASRLanguageSpec]
    let models: [ASRModelSpec]
}

struct CustomASRModelsDocument: Codable, Equatable {
    let version: Int
    let models: [ASRModelSpec]
}

enum CustomASRModelError: LocalizedError {
    case invalidID
    case invalidModelDir
    case invalidFilename(String)
    case invalidPort(Int)
    case duplicatePort(Int)
    case invalidSHA256(String)
    case invalidURL(String)
    case duplicateBuiltInID(String)

    var errorDescription: String? {
        switch self {
        case .invalidID:
            return "Model identifier cannot be empty."
        case .invalidModelDir:
            return "Model directory name must be a single safe folder name."
        case .invalidFilename(let name):
            return "Invalid model filename: \(name)"
        case .invalidPort(let port):
            return "Local server port \(port) must be between 1024 and 65535."
        case .duplicatePort(let port):
            return "Another model already uses local server port \(port)."
        case .invalidSHA256(let raw):
            return "Invalid SHA-256 checksum: \(raw)"
        case .invalidURL(let raw):
            return "Invalid Hugging Face download URL: \(raw)"
        case .duplicateBuiltInID(let id):
            return "A built-in model already uses id '\(id)'."
        }
    }
}

final class ASRModelCatalog {
    static let shared = ASRModelCatalog()
    static var defaultCatalogFileURL: URL { LectureNotesPaths.catalogFileURL }
    static var customModelsFileURL: URL { LectureNotesPaths.customModelsFileURL }
    static var modelsRootURL: URL { LectureNotesPaths.modelsRootURL }
    static let fallbackAppleSpeechModel = ASRModelSpec(
        id: "apple-speech",
        name: "Apple Speech (On-Device)",
        shortName: "Apple Speech",
        kind: .local,
        runtime: "apple_speech",
        provider: nil,
        apiModel: nil,
        serverKey: nil,
        port: nil,
        modelDir: nil,
        promptStyle: nil,
        chunkSeconds: nil,
        files: [],
        supportedLanguages: ["*"],
        fastLiveEligible: true,
        diskSizeBytes: 0,
        downloadable: false,
        summary: "Built-in macOS SpeechTranscriber fallback when the ASR catalog is empty."
    )

    let version: Int
    let languages: [ASRLanguageSpec]
    let builtInModels: [ASRModelSpec]
    let modelsRootURL: URL
    let customModelsFileURL: URL

    private let stateLock = NSLock()
    private var _customModels: [ASRModelSpec] = []
    private var _models: [ASRModelSpec] = []
    private var _modelsByID: [String: ASRModelSpec] = [:]

    var customModels: [ASRModelSpec] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _customModels
    }

    var models: [ASRModelSpec] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _models
    }

    private let languagesByID: [String: ASRLanguageSpec]
    private let aliasToLanguageID: [String: String]
    private let builtInModelIDs: Set<String>

    var defaultPinnedLanguageIDs: [String] {
        languages.filter { $0.pinnedByDefault }.map { $0.id }
    }

    init(
        catalogURL: URL? = nil,
        modelsRootURL: URL = ASRModelCatalog.modelsRootURL,
        customModelsFileURL: URL = ASRModelCatalog.customModelsFileURL
    ) {
        self.modelsRootURL = modelsRootURL
        self.customModelsFileURL = customModelsFileURL

        let document = Self.loadDocument(preferredURL: catalogURL)
        self.version = document.version
        self.languages = document.languages
        self.builtInModels = document.models
        self.builtInModelIDs = Set(document.models.map(\.id))

        var langMap: [String: ASRLanguageSpec] = [:]
        var aliasMap: [String: String] = [:]
        for lang in document.languages {
            langMap[lang.id] = lang
            aliasMap[Self.lookupKey(lang.id)] = lang.id
            if let appleLocale = lang.appleLocale {
                aliasMap[Self.lookupKey(appleLocale)] = lang.id
            }
            for alias in lang.legacyAliases {
                aliasMap[Self.lookupKey(alias)] = lang.id
            }
        }
        self.languagesByID = langMap
        self.aliasToLanguageID = aliasMap

        let loadedCustom = Self.loadCustomModels(from: customModelsFileURL)
        self._customModels = loadedCustom
        let merged = Self.mergeModels(builtIn: document.models, custom: loadedCustom)
        self._models = merged.models
        self._modelsByID = merged.byID
    }

    func language(id: String) -> ASRLanguageSpec? {
        let normalized = normalizedLanguageID(id)
        return languagesByID[normalized]
    }

    func normalizedLanguageID(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "en_US" }
        if languagesByID[trimmed] != nil {
            return trimmed
        }
        if let mapped = aliasToLanguageID[Self.lookupKey(trimmed)] {
            return mapped
        }
        return trimmed.replacingOccurrences(of: "-", with: "_")
    }

    func model(id: String) -> ASRModelSpec? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _modelsByID[id]
    }

    func isCustomModel(id: String) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return !builtInModelIDs.contains(id) && _customModels.contains(where: { $0.id == id })
    }

    func nextAvailableLocalPort() -> Int {
        stateLock.lock()
        let used = Set(_models.compactMap(\.port))
        stateLock.unlock()
        var candidate = 8190
        while used.contains(candidate) {
            candidate += 1
        }
        return candidate
    }

    static func isSafeSinglePathComponent(_ raw: String) -> Bool {
        guard !raw.isEmpty,
              raw.trimmingCharacters(in: .whitespacesAndNewlines) == raw,
              !raw.hasPrefix("."),
              !raw.contains("/"),
              !raw.contains("\\"),
              !raw.contains("\0") else {
            return false
        }
        return raw.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    static func isAllowedModelDownloadURL(_ raw: String) -> Bool {
        guard let components = URLComponents(string: raw),
              components.scheme?.lowercased() == "https",
              components.user == nil,
              components.password == nil,
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        return host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host == "hf.co"
    }

    static func isValidSHA256(_ raw: String) -> Bool {
        let utf8 = raw.utf8
        guard utf8.count == 64 else { return false }
        return utf8.allSatisfy { byte in
            (byte >= 0x30 && byte <= 0x39)
                || (byte >= 0x41 && byte <= 0x46)
                || (byte >= 0x61 && byte <= 0x66)
        }
    }

    static func isValidCustomModelSpec(_ spec: ASRModelSpec) -> Bool {
        let trimmedID = spec.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeSinglePathComponent(trimmedID), trimmedID == spec.id else { return false }
        if let dir = spec.modelDir, !isSafeSinglePathComponent(dir) {
            return false
        }
        if let port = spec.port, !(1024...65535).contains(port) {
            return false
        }
        for file in spec.files {
            guard isSafeSinglePathComponent(file.filename) else {
                return false
            }
            if spec.downloadable || file.url != nil {
                guard let raw = file.url, isAllowedModelDownloadURL(raw) else {
                    return false
                }
            }
            if let sha = file.sha256?.trimmingCharacters(in: .whitespacesAndNewlines), !sha.isEmpty {
                guard isValidSHA256(sha) else { return false }
            }
        }
        return true
    }

    func addCustomModel(_ spec: ASRModelSpec) throws {
        let trimmedID = spec.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isSafeSinglePathComponent(trimmedID) else {
            throw CustomASRModelError.invalidID
        }
        guard !builtInModelIDs.contains(trimmedID) else {
            throw CustomASRModelError.duplicateBuiltInID(trimmedID)
        }
        if let dir = spec.modelDir, !Self.isSafeSinglePathComponent(dir) {
            throw CustomASRModelError.invalidModelDir
        }
        for file in spec.files {
            guard Self.isSafeSinglePathComponent(file.filename) else {
                throw CustomASRModelError.invalidFilename(file.filename)
            }
            guard let raw = file.url, Self.isAllowedModelDownloadURL(raw) else {
                throw CustomASRModelError.invalidURL(file.url ?? "")
            }
            if let sha = file.sha256?.trimmingCharacters(in: .whitespacesAndNewlines), !sha.isEmpty,
               !Self.isValidSHA256(sha) {
                throw CustomASRModelError.invalidSHA256(sha)
            }
        }

        let normalizedSpec = ASRModelSpec(
            id: trimmedID,
            name: spec.name,
            shortName: spec.shortName,
            kind: spec.kind,
            runtime: spec.runtime,
            provider: spec.provider,
            apiModel: spec.apiModel,
            serverKey: spec.serverKey,
            port: spec.port,
            modelDir: spec.modelDir,
            promptStyle: spec.promptStyle,
            chunkSeconds: spec.chunkSeconds,
            files: spec.files,
            supportedLanguages: spec.supportedLanguages,
            fastLiveEligible: spec.fastLiveEligible,
            diskSizeBytes: spec.diskSizeBytes,
            downloadable: spec.downloadable,
            summary: spec.summary
        )

        stateLock.lock()
        defer { stateLock.unlock() }

        if let port = normalizedSpec.port {
            guard (1024...65535).contains(port) else {
                throw CustomASRModelError.invalidPort(port)
            }
            let portConflict = _models.contains { $0.id != trimmedID && $0.port == port }
            if portConflict {
                throw CustomASRModelError.duplicatePort(port)
            }
        }

        var nextCustom = _customModels.filter { $0.id.trimmingCharacters(in: .whitespacesAndNewlines) != trimmedID }
        nextCustom.append(normalizedSpec)
        try persistCustomModels(nextCustom)
        let merged = Self.mergeModels(builtIn: builtInModels, custom: nextCustom)
        _customModels = nextCustom
        _models = merged.models
        _modelsByID = merged.byID
    }

    func removeCustomModel(id: String) throws {
        stateLock.lock()
        defer { stateLock.unlock() }

        let nextCustom = _customModels.filter { $0.id != id }
        let changed = nextCustom.count != _customModels.count
        if changed {
            try persistCustomModels(nextCustom)
            let merged = Self.mergeModels(builtIn: builtInModels, custom: nextCustom)
            _customModels = nextCustom
            _models = merged.models
            _modelsByID = merged.byID
        }
    }

    func reloadCustomModels() {
        let loaded = Self.loadCustomModels(from: customModelsFileURL)
        stateLock.lock()
        _customModels = loaded
        let merged = Self.mergeModels(builtIn: builtInModels, custom: loaded)
        _models = merged.models
        _modelsByID = merged.byID
        stateLock.unlock()
    }

    private func persistCustomModels(_ custom: [ASRModelSpec]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let doc = CustomASRModelsDocument(version: 1, models: custom)
        let data = try encoder.encode(doc)
        let parent = customModelsFileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: parent,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try data.write(to: customModelsFileURL, options: [.atomic])
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: customModelsFileURL.path
        )
    }

    private static func loadCustomModels(from url: URL) -> [ASRModelSpec] {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        if (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink {
            return []
        }
        guard let data = try? Data(contentsOf: url),
              let doc = try? JSONDecoder().decode(CustomASRModelsDocument.self, from: data) else {
            return []
        }
        return doc.models.filter { isValidCustomModelSpec($0) }
    }

    private static func mergeModels(
        builtIn: [ASRModelSpec],
        custom: [ASRModelSpec]
    ) -> (models: [ASRModelSpec], byID: [String: ASRModelSpec]) {
        var combined: [ASRModelSpec] = []
        var byID: [String: ASRModelSpec] = [:]
        for model in builtIn {
            if byID[model.id] == nil {
                combined.append(model)
                byID[model.id] = model
            }
        }
        for model in custom {
            if byID[model.id] == nil {
                combined.append(model)
                byID[model.id] = model
            }
        }
        return (combined, byID)
    }

    func modelDirectoryURL(for model: ASRModelSpec) -> URL? {
        guard let dirName = model.modelDir,
              Self.isSafeSinglePathComponent(dirName) else {
            return nil
        }
        let rootStandardized = modelsRootURL.standardizedFileURL
        let candidate = rootStandardized.appendingPathComponent(dirName, isDirectory: true).standardizedFileURL
        guard candidate.deletingLastPathComponent().path == rootStandardized.path else {
            return nil
        }
        let fm = FileManager.default
        if (try? fm.attributesOfItem(atPath: candidate.path)[.type] as? FileAttributeType) == .typeSymbolicLink {
            return nil
        }
        if fm.fileExists(atPath: candidate.path) {
            if let values = try? candidate.resourceValues(forKeys: [.isSymbolicLinkKey]),
               values.isSymbolicLink == true {
                return nil
            }
            let rootResolved = rootStandardized.resolvingSymlinksInPath().standardizedFileURL.path
            let candidateResolved = candidate.resolvingSymlinksInPath().standardizedFileURL.path
            let prefix = rootResolved.hasSuffix("/") ? rootResolved : rootResolved + "/"
            guard candidateResolved.hasPrefix(prefix) else {
                return nil
            }
        }
        return candidate
    }

    func isModelInstalled(
        _ model: ASRModelSpec,
        appleSupportedLocales: Set<String> = [],
        localeID: String? = nil,
        checkCloudKey: Bool = true
    ) -> Bool {
        if model.isCloud {
            guard checkCloudKey else { return true }
            return model.cloudProvider.map { KeychainHelper.hasAPIKey(for: $0) } ?? false
        }

        if model.runtime == "apple_speech" {
            return isAppleSpeechAvailable(
                for: localeID,
                appleSupportedLocales: appleSupportedLocales
            )
        }

        guard let directory = modelDirectoryURL(for: model),
              !model.files.isEmpty else {
            return false
        }

        for file in model.files {
            guard Self.isSafeSinglePathComponent(file.filename) else {
                return false
            }
            let fileURL = directory.appendingPathComponent(file.filename)
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  let fileSize = values.fileSize,
                  fileSize > 0 else {
                return false
            }
        }
        return true
    }

    func installedDiskBytes(for model: ASRModelSpec) -> Int64 {
        guard let directory = modelDirectoryURL(for: model),
              !model.files.isEmpty else {
            return 0
        }
        var total: Int64 = 0
        for file in model.files {
            guard Self.isSafeSinglePathComponent(file.filename) else { continue }
            let fileURL = directory.appendingPathComponent(file.filename)
            if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
               values.isSymbolicLink != true,
               values.isRegularFile == true,
               let fileSize = values.fileSize {
                total += max(0, Int64(fileSize))
            }
        }
        return total
    }

    func models(
        compatibleWith languageID: String,
        appleSupportedLocales: Set<String> = []
    ) -> [ASRModelSpec] {
        let normalized = normalizedLanguageID(languageID)
        return models.filter { model in
            guard model.supports(languageID: normalized, in: self) else { return false }
            if model.runtime == "apple_speech" && !appleSupportedLocales.isEmpty {
                return isAppleSpeechAvailable(
                    for: normalized,
                    appleSupportedLocales: appleSupportedLocales
                )
            }
            return true
        }
    }

    func fastLocalLiveModels() -> [ASRModelSpec] {
        models.filter { $0.isLocal && $0.fastLiveEligible }
    }

    /// Fast chunk models plus any native streaming model, including ones downloaded from Hugging Face.
    func livePreviewChoices() -> [ASRModelSpec] {
        models.filter { $0.isLocal && ($0.fastLiveEligible || $0.isNativeStreaming) }
    }

    func resolveEffectiveFinalModel(
        for languageID: String,
        settings: AppSettings,
        appleSupportedLocales: Set<String> = []
    ) -> ASRModelSpec {
        let normalized = normalizedLanguageID(languageID)

        if let chosenID = settings.selectedModelID(for: normalized),
           let chosen = model(id: chosenID),
           chosen.supports(languageID: normalized, in: self),
           isModelInstalled(
               chosen,
               appleSupportedLocales: appleSupportedLocales,
               localeID: normalized,
               checkCloudKey: true
           ) {
            return chosen
        }

        if let lang = language(id: normalized),
           let defaultModel = model(id: lang.defaultModelId),
           defaultModel.supports(languageID: normalized, in: self),
           isModelInstalled(
               defaultModel,
               appleSupportedLocales: appleSupportedLocales,
               localeID: normalized,
               checkCloudKey: true
           ) {
            return defaultModel
        }

        let preferredFallbacks = [
            "qwen3-asr-1.7b",
            "qwen3-asr-0.6b",
            "whisper-large-v3-turbo",
            "granite-5.0-2b",
            "qwen3-asr-1.7b-yue-hk",
            "apple-speech"
        ]
        for fallbackID in preferredFallbacks {
            if let fallback = model(id: fallbackID),
               fallback.supports(languageID: normalized, in: self),
               isModelInstalled(
                   fallback,
                   appleSupportedLocales: appleSupportedLocales,
                   localeID: normalized,
                   checkCloudKey: true
               ) {
                return fallback
            }
        }

        if let anyInstalled = models.first(where: {
            $0.isLocal &&
            $0.supports(languageID: normalized, in: self) &&
            isModelInstalled(
                $0,
                appleSupportedLocales: appleSupportedLocales,
                localeID: normalized,
                checkCloudKey: true
            )
        }) {
            return anyInstalled
        }

        if let lang = language(id: normalized),
           let defaultModel = model(id: lang.defaultModelId) {
            return defaultModel
        }
        if let apple = model(id: "apple-speech") {
            return apple
        }
        if let first = models.first {
            return first
        }
        return Self.fallbackAppleSpeechModel
    }

    func resolveEffectiveLiveModel(
        for languageID: String,
        settings: AppSettings,
        appleSupportedLocales: Set<String> = []
    ) -> ASRModelSpec {
        let normalized = normalizedLanguageID(languageID)
        let finalModel = resolveEffectiveFinalModel(
            for: normalized,
            settings: settings,
            appleSupportedLocales: appleSupportedLocales
        )

        if finalModel.isNativeStreaming {
            return finalModel
        }

        guard settings.useFastLocalModelForLivePreview,
              finalModel.isCloud || !finalModel.fastLiveEligible else {
            return finalModel
        }

        let overrideID = settings.fastLivePreviewModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !overrideID.isEmpty && overrideID != "auto" {
            if let overrideModel = model(id: overrideID),
               overrideModel.isLocal,
               overrideModel.supports(languageID: normalized, in: self),
               isModelInstalled(
                   overrideModel,
                   appleSupportedLocales: appleSupportedLocales,
                   localeID: normalized,
                   checkCloudKey: true
               ) {
                return overrideModel
            }
        }

        let preferenceOrder = ["apple-speech", "cohere-transcribe-2.0-nano", "qwen3-asr-0.6b", "whisper-large-v3-turbo"]
        for candidateID in preferenceOrder {
            if let candidate = model(id: candidateID),
               candidate.isLocal,
               candidate.supports(languageID: normalized, in: self),
               isModelInstalled(
                   candidate,
                   appleSupportedLocales: appleSupportedLocales,
                   localeID: normalized,
                   checkCloudKey: true
               ) {
                return candidate
            }
        }

        if let otherFast = fastLocalLiveModels().first(where: {
            $0.supports(languageID: normalized, in: self) &&
            isModelInstalled(
                $0,
                appleSupportedLocales: appleSupportedLocales,
                localeID: normalized,
                checkCloudKey: true
            )
        }) {
            return otherFast
        }

        return finalModel
    }

    func sanitizedFileComponent(_ raw: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        var output = ""
        var lastWasDash = false

        for scalar in raw.unicodeScalars {
            if allowed.contains(scalar) {
                output.unicodeScalars.append(scalar)
                lastWasDash = scalar == "-"
            } else if !lastWasDash {
                output.append("-")
                lastWasDash = true
            }
        }

        let trimmed = output.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return trimmed.isEmpty ? "model" : trimmed
    }

    private func isAppleSpeechAvailable(
        for localeID: String?,
        appleSupportedLocales: Set<String>
    ) -> Bool {
        let normalizedSupported = Set(appleSupportedLocales.map(Self.lookupKey))

        guard let rawLocaleID = localeID?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawLocaleID.isEmpty else {
            // In sandboxed shells where SpeechTranscriber locales may not load,
            // treat Apple Speech as available rather than hiding system languages.
            return true
        }

        let normalizedID = normalizedLanguageID(rawLocaleID)
        let langSpec = languagesByID[normalizedID]

        if let langSpec {
            guard let appleLocale = langSpec.appleLocale, !appleLocale.isEmpty else {
                return false
            }
            if normalizedSupported.isEmpty {
                return true
            }
            if normalizedSupported.contains(Self.lookupKey(appleLocale)) {
                return true
            }
            return langSpec.legacyAliases.contains {
                normalizedSupported.contains(Self.lookupKey($0))
            }
        }

        if normalizedSupported.isEmpty {
            return true
        }
        return normalizedSupported.contains(Self.lookupKey(rawLocaleID))
    }

    private static func lookupKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "_")
            .lowercased()
    }

    private static func loadDocument(preferredURL: URL?) -> ASRCatalogDocument {
        let decoder = JSONDecoder()
        let candidates: [URL] = [
            preferredURL,
            defaultCatalogFileURL,
            Bundle.main.url(forResource: "asr-catalog", withExtension: "json")
        ].compactMap { $0 }

        for url in candidates {
            guard let data = try? Data(contentsOf: url),
                  let document = try? decoder.decode(ASRCatalogDocument.self, from: data) else {
                continue
            }
            return document
        }

        return ASRCatalogDocument(version: 1, languages: [], models: [])
    }
}
