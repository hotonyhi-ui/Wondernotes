import Foundation

@main
enum AppLanguageLocalizationTests {
    private static var passed = 0
    private static var failed = 0

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            fputs("FAIL (line \(line)): \(message)\n", stderr)
        }
    }

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String, line: Int = #line) {
        expect(actual == expected, "\(message): expected \(expected), got \(actual)", line: line)
    }

    private static func extractFormatSpecifiers(from text: String) -> [String] {
        let pattern = #"%(?:\d+\$)?(?:[hl]{1,2})?[@duifFgGeEcCsSpoxX]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let scrubbed = text.replacingOccurrences(of: "%%", with: "")
        let nsRange = NSRange(scrubbed.startIndex..<scrubbed.endIndex, in: scrubbed)
        return regex.matches(in: scrubbed, range: nsRange).compactMap { match in
            Range(match.range, in: scrubbed).map { String(scrubbed[$0]) }
        }
    }

    private static func locateResourcesDirectory() -> URL {
        let fm = FileManager.default
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        let cwdResources = cwd.appendingPathComponent("Resources", isDirectory: true)
        if fm.fileExists(atPath: cwdResources.appendingPathComponent("en.lproj/Localizable.strings").path) {
            return cwdResources
        }
        let parentResources = cwd.deletingLastPathComponent().appendingPathComponent("Resources", isDirectory: true)
        if fm.fileExists(atPath: parentResources.appendingPathComponent("en.lproj/Localizable.strings").path) {
            return parentResources
        }
        let fileURL = URL(fileURLWithPath: #filePath)
        return fileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
    }

    static func main() {
        let resourcesDir = locateResourcesDirectory()
        L10n.resourceSearchRoots = [resourcesDir]
        defer {
            L10n.languageCodeOverride = nil
            L10n.resourceSearchRoots = []
            L10n.clearCache()
        }

        // 1. Default appLanguage is .system & isolated persistence round-trip
        let suite = "lecturenotes.app.language.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            fputs("FAIL: could not create isolated UserDefaults suite\n", stderr)
            exit(1)
        }
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        expectEqual(settings.appLanguage, .system, "default appLanguage is .system")

        // Verify transcription language stays independent when changing appLanguage.
        settings.defaultLocaleIdentifier = "yue_HK"
        expectEqual(settings.defaultLocaleIdentifier, "yue_HK", "transcription language set to yue_HK")

        // 2 & 3. Persistence round-trip + .appLanguageDidChange notification
        var notificationCount = 0
        let observer = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: settings,
            queue: nil
        ) { _ in
            notificationCount += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let nonSystemCases = AppLanguage.allCases.filter { $0 != .system }
        var expectedNotifications = 0
        for lang in nonSystemCases {
            settings.appLanguage = lang
            expectedNotifications += 1
            expectEqual(notificationCount, expectedNotifications, "notification posted when changing appLanguage to \(lang.rawValue)")

            // Setting the same value again should not post a duplicate notification.
            settings.appLanguage = lang
            expectEqual(notificationCount, expectedNotifications, "setting same appLanguage (\(lang.rawValue)) does not re-post notification")

            let reloaded = AppSettings(defaults: defaults)
            expectEqual(reloaded.appLanguage, lang, "appLanguage \(lang.rawValue) persists across AppSettings reload")
            expectEqual(reloaded.defaultLocaleIdentifier, "yue_HK", "changing appLanguage to \(lang.rawValue) does not alter transcription language")
        }

        // Round-trip back to .system
        settings.appLanguage = .system
        expectedNotifications += 1
        expectEqual(notificationCount, expectedNotifications, "notification posted when resetting appLanguage to .system")
        expectEqual(AppSettings(defaults: defaults).appLanguage, .system, ".system persists across reload")

        // 4. resolvedLanguageCode for explicit cases, regional variants, multi-language lists, and fallback
        expectEqual(AppLanguage.en.resolvedLanguageCode(preferredLanguages: ["ja-JP"]), "en", "explicit en ignores system language")
        expectEqual(AppLanguage.zhHant.resolvedLanguageCode(preferredLanguages: ["en-US"]), "zh-Hant", "explicit zh-Hant")
        expectEqual(AppLanguage.zhHans.resolvedLanguageCode(preferredLanguages: ["en-US"]), "zh-Hans", "explicit zh-Hans")
        expectEqual(AppLanguage.ja.resolvedLanguageCode(preferredLanguages: ["en-US"]), "ja", "explicit ja")
        expectEqual(AppLanguage.ko.resolvedLanguageCode(preferredLanguages: ["en-US"]), "ko", "explicit ko")
        expectEqual(AppLanguage.es.resolvedLanguageCode(preferredLanguages: ["en-US"]), "es", "explicit es")
        expectEqual(AppLanguage.fr.resolvedLanguageCode(preferredLanguages: ["en-US"]), "fr", "explicit fr")

        let systemCases: [(preferred: [String], expected: String)] = [
            (["zh-Hant"], "zh-Hant"),
            (["zh-Hant-TW"], "zh-Hant"),
            (["zh-Hant-HK"], "zh-Hant"),
            (["zh-HK"], "zh-Hant"),
            (["zh_HK"], "zh-Hant"),
            (["zh-TW"], "zh-Hant"),
            (["zh-MO"], "zh-Hant"),
            (["zh-Hans"], "zh-Hans"),
            (["zh-Hans-CN"], "zh-Hans"),
            (["zh-CN"], "zh-Hans"),
            (["zh_CN"], "zh-Hans"),
            (["zh-SG"], "zh-Hans"),
            (["zh"], "zh-Hans"),
            (["ja"], "ja"),
            (["ja-JP"], "ja"),
            (["ko"], "ko"),
            (["ko-KR"], "ko"),
            (["es"], "es"),
            (["es-MX"], "es"),
            (["es-419"], "es"),
            (["fr"], "fr"),
            (["fr-CA"], "fr"),
            (["en"], "en"),
            (["en-GB"], "en"),
            (["de-DE", "ja-JP"], "ja"),
            (["it-IT", "fr-FR", "ko-KR"], "fr"),
            (["de-DE", "pt-BR"], "en"),
            ([], "en"),
        ]
        for testCase in systemCases {
            expectEqual(
                AppLanguage.system.resolvedLanguageCode(preferredLanguages: testCase.preferred),
                testCase.expected,
                "system resolution for \(testCase.preferred)"
            )
            expectEqual(
                AppLanguage.resolveSystemLanguageCode(preferredLanguages: testCase.preferred),
                testCase.expected,
                "static system resolution for \(testCase.preferred)"
            )
        }

        // Verify native display names
        expectEqual(AppLanguage.en.nativeName, "English", "en nativeName")
        expectEqual(AppLanguage.zhHant.nativeName, "繁體中文", "zh-Hant nativeName")
        expectEqual(AppLanguage.zhHans.nativeName, "简体中文", "zh-Hans nativeName")
        expectEqual(AppLanguage.ja.nativeName, "日本語", "ja nativeName")
        expectEqual(AppLanguage.ko.nativeName, "한국어", "ko nativeName")
        expectEqual(AppLanguage.es.nativeName, "Español", "es nativeName")
        expectEqual(AppLanguage.fr.nativeName, "Français", "fr nativeName")

        // 5. All 7 Localizable.strings files load cleanly, have 100% key parity, non-empty values, and matching format specifiers
        var catalogs: [String: [String: String]] = [:]
        for code in AppLanguage.supportedLanguageCodes {
            let fileURL = resourcesDir
                .appendingPathComponent("\(code).lproj", isDirectory: true)
                .appendingPathComponent("Localizable.strings")
            expect(FileManager.default.fileExists(atPath: fileURL.path), "\(code).lproj/Localizable.strings exists")
            if let data = try? Data(contentsOf: fileURL),
               let dict = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: String] {
                expect(!dict.isEmpty, "\(code) catalog is non-empty")
                catalogs[code] = dict
            } else {
                expect(false, "\(code).lproj/Localizable.strings parses as valid Apple .strings plist")
            }
        }

        if let enCatalog = catalogs["en"] {
            let enKeys = Set(enCatalog.keys)
            expect(enKeys.count >= 100, "en catalog contains comprehensive UI keys (count=\(enKeys.count))")
            for code in AppLanguage.supportedLanguageCodes {
                guard let langCatalog = catalogs[code] else { continue }
                let langKeys = Set(langCatalog.keys)
                let missing = enKeys.subtracting(langKeys)
                let extra = langKeys.subtracting(enKeys)
                expect(missing.isEmpty, "\(code) has no missing keys compared to en (missing: \(missing.sorted().prefix(5)))")
                expect(extra.isEmpty, "\(code) has no extra keys compared to en (extra: \(extra.sorted().prefix(5)))")

                for key in enKeys.sorted() {
                    let enVal = enCatalog[key] ?? ""
                    let langVal = langCatalog[key] ?? ""
                    expect(!langVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(code)[\(key)] is non-empty")
                    let enSpecs = extractFormatSpecifiers(from: enVal)
                    let langSpecs = extractFormatSpecifiers(from: langVal)
                    expectEqual(langSpecs, enSpecs, "format specifiers match for \(code)[\(key)]")
                }
            }
        }

        // 6. L10n.tr returns the right localized strings across languages and falls back cleanly
        expectEqual(L10n.tr("settings.section.general", languageCode: "en"), "General", "en General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "zh-Hant"), "一般", "zh-Hant General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "zh-Hans"), "通用", "zh-Hans General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "ja"), "一般", "ja General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "ko"), "일반", "ko General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "es"), "General", "es General")
        expectEqual(L10n.tr("settings.section.general", languageCode: "fr"), "Général", "fr General")

        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "en"), "App Language", "en App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "zh-Hant"), "應用程式語言", "zh-Hant App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "zh-Hans"), "应用语言", "zh-Hans App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "ja"), "アプリの言語", "ja App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "ko"), "앱 언어", "ko App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "es"), "Idioma de la app", "es App Language")
        expectEqual(L10n.tr("settings.general.app_language.title", languageCode: "fr"), "Langue de l’app", "fr App Language")

        L10n.languageCodeOverride = "ja"
        expectEqual(L10n.tr("settings.window.title"), "設定", "L10n.tr uses languageCodeOverride")
        expectEqual(AppLanguage.system.nativeName, "システム（デフォルト）", "AppLanguage.system.nativeName follows active language")

        let formattedJa = L10n.tr("alert.trash_many.title", languageCode: "ja", 3)
        expect(formattedJa.contains("3"), "formatted ja string includes argument: \(formattedJa)")

        let formattedEn = L10n.tr("sidebar.lecture.trash_many", languageCode: "en", 3)
        expectEqual(formattedEn, "Move 3 Lectures to Trash…", "en formatted sidebar trash matches existing test expectation")

        // Fallback to en for unsupported language code
        expectEqual(L10n.tr("settings.window.title", languageCode: "de"), "Settings", "unsupported language code falls back to en")
        // Path traversal languageCode must be rejected even if a sibling .lproj exists outside search root
        let traversalTmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("l10n-traversal-\(UUID().uuidString)", isDirectory: true)
        let nestedRoot = traversalTmp.appendingPathComponent("nested", isDirectory: true)
        let evilLproj = traversalTmp.appendingPathComponent("evil.lproj", isDirectory: true)
        try? FileManager.default.createDirectory(at: nestedRoot, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: evilLproj, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: traversalTmp) }
        try? "\"settings.window.title\" = \"PWNED\";\n".write(
            to: evilLproj.appendingPathComponent("Localizable.strings"),
            atomically: true,
            encoding: .utf8
        )
        L10n.resourceSearchRoots = [nestedRoot, resourcesDir]
        expectEqual(L10n.tr("settings.window.title", languageCode: "../evil"), "Settings", "traversal languageCode cannot load sibling .lproj outside root")
        L10n.resourceSearchRoots = [resourcesDir]
        // Unknown key returns key itself
        expectEqual(L10n.tr("nonexistent.localization.key", languageCode: "ja"), "nonexistent.localization.key", "unknown key returns key itself")

        // AppSettings legacy migration & finite double guards
        defaults.set(["yue_HK": "canonical-model", " qwen_yue_en ": "legacy-model"], forKey: "modelIDByLanguage")
        let migratedSettings = AppSettings(defaults: defaults)
        expectEqual(migratedSettings.selectedModelID(for: "yue_HK"), "canonical-model", "canonical yue_HK beats whitespace-padded legacy alias")
        migratedSettings.liveTranscriptChunkSeconds = .infinity
        expect(migratedSettings.liveTranscriptChunkSeconds.isFinite, "liveTranscriptChunkSeconds rejects non-finite infinity")
        defaults.set(Double.nan, forKey: "silenceAlertSeconds")
        expect(migratedSettings.silenceAlertSeconds.isFinite, "silenceAlertSeconds rejects stored NaN")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) assertions passed")
    }
}
