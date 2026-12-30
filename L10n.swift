import Foundation

enum L10n {
    private static let missingSentinel = "__WONDERNOTES_L10N_MISSING__"

    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var resourceSearchRoots: [URL] = []
        var languageCodeOverride: String?
        var bundleCache: [String: Bundle] = [:]
        var cacheGeneration: UInt64 = 0
    }

    private static let storage = Storage()

    static var resourceSearchRoots: [URL] {
        get {
            storage.lock.lock()
            defer { storage.lock.unlock() }
            return storage.resourceSearchRoots
        }
        set {
            storage.lock.lock()
            storage.resourceSearchRoots = newValue
            storage.cacheGeneration &+= 1
            storage.bundleCache.removeAll()
            storage.lock.unlock()
        }
    }

    static var languageCodeOverride: String? {
        get {
            storage.lock.lock()
            defer { storage.lock.unlock() }
            return storage.languageCodeOverride
        }
        set {
            storage.lock.lock()
            storage.languageCodeOverride = newValue
            storage.lock.unlock()
        }
    }

    static func clearCache() {
        storage.lock.lock()
        storage.cacheGeneration &+= 1
        storage.bundleCache.removeAll()
        storage.lock.unlock()
    }

    static var currentLanguageCode: String {
        storage.lock.lock()
        let overrideCode = storage.languageCodeOverride
        storage.lock.unlock()
        if let overrideCode, !overrideCode.isEmpty {
            return overrideCode
        }
        return AppSettings.shared.appLanguage.resolvedLanguageCode()
    }

    static func bundle(forLanguageCode code: String) -> Bundle? {
        if let exact = exactBundle(forLanguageCode: code) {
            return exact
        }
        if code != AppLanguage.en.rawValue {
            return exactBundle(forLanguageCode: AppLanguage.en.rawValue)
        }
        return nil
    }

    static func tr(_ key: String) -> String {
        tr(key, languageCode: currentLanguageCode)
    }

    static func tr(_ key: String, languageCode: String) -> String {
        if let bundle = exactBundle(forLanguageCode: languageCode) {
            let value = bundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel {
                return value
            }
        }
        if languageCode != AppLanguage.en.rawValue,
           let enBundle = exactBundle(forLanguageCode: AppLanguage.en.rawValue) {
            let fallback = enBundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if fallback != missingSentinel {
                return fallback
            }
        }
        return key
    }

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        let code = currentLanguageCode
        let format = tr(key, languageCode: code)
        guard !args.isEmpty else { return format }
        return String(format: format, locale: Locale(identifier: code), arguments: args)
    }

    static func tr(_ key: String, languageCode: String, _ args: CVarArg...) -> String {
        let format = tr(key, languageCode: languageCode)
        guard !args.isEmpty else { return format }
        return String(format: format, locale: Locale(identifier: languageCode), arguments: args)
    }

    private static func isSafeLanguageCode(_ code: String) -> Bool {
        guard !code.isEmpty,
              code.trimmingCharacters(in: .whitespacesAndNewlines) == code,
              code != ".",
              code != "..",
              !code.contains(".."),
              !code.contains("/"),
              !code.contains("\\"),
              !code.contains("\0") else {
            return false
        }
        return code.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    private static func exactBundle(forLanguageCode code: String) -> Bundle? {
        guard isSafeLanguageCode(code) else {
            return nil
        }
        storage.lock.lock()
        if let cached = storage.bundleCache[code] {
            storage.lock.unlock()
            return cached
        }
        let searchRoots = storage.resourceSearchRoots
        let startGeneration = storage.cacheGeneration
        storage.lock.unlock()

        let candidates = candidateLprojURLs(forLanguageCode: code, searchRoots: searchRoots)
        let fm = FileManager.default
        for candidate in candidates {
            let stringsPath = candidate.appendingPathComponent("Localizable.strings").path
            guard fm.fileExists(atPath: stringsPath),
                  let loaded = Bundle(url: candidate) else {
                continue
            }
            storage.lock.lock()
            if storage.cacheGeneration == startGeneration {
                storage.bundleCache[code] = loaded
            }
            storage.lock.unlock()
            return loaded
        }
        return nil
    }

    private static func candidateLprojURLs(forLanguageCode code: String, searchRoots: [URL]) -> [URL] {
        var urls: [URL] = []
        let folderName = "\(code).lproj"

        // 1. Optional L10n.resourceSearchRoots (tests or custom overrides)
        for root in searchRoots {
            urls.append(root.appendingPathComponent(folderName, isDirectory: true))
            urls.append(
                root.appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent(folderName, isDirectory: true)
            )
        }

        // 2. Bundle.main.path(forResource: code, ofType: "lproj")
        if let mainPath = Bundle.main.path(forResource: code, ofType: "lproj") {
            urls.append(URL(fileURLWithPath: mainPath, isDirectory: true))
        }
        if let resourceURL = Bundle.main.resourceURL {
            urls.append(resourceURL.appendingPathComponent(folderName, isDirectory: true))
        }

        // 3. <executableDir>/Resources/<code>.lproj and <executableDir>/../Resources/<code>.lproj
        let executableDir: URL? = Bundle.main.executableURL?.deletingLastPathComponent()
            ?? ProcessInfo.processInfo.arguments.first.map {
                URL(fileURLWithPath: $0).resolvingSymlinksInPath().deletingLastPathComponent()
            }
        if let executableDir {
            urls.append(
                executableDir.appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent(folderName, isDirectory: true)
            )
            urls.append(
                executableDir.deletingLastPathComponent()
                    .appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent(folderName, isDirectory: true)
            )
        }

        // 4. <currentDirectoryPath>/Resources/<code>.lproj
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        urls.append(
            cwd.appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent(folderName, isDirectory: true)
        )

        return urls
    }
}
