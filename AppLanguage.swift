import Foundation

enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case system = "system"
    case en = "en"
    case zhHant = "zh-Hant"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case es = "es"
    case fr = "fr"

    static let supportedLanguageCodes: [String] = [
        "en",
        "zh-Hant",
        "zh-Hans",
        "ja",
        "ko",
        "es",
        "fr",
    ]

    var nativeName: String {
        switch self {
        case .system: return L10n.tr("settings.language.system")
        case .en: return "English"
        case .zhHant: return "繁體中文"
        case .zhHans: return "简体中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }

    func resolvedLanguageCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        Self.resolvedLanguageCode(for: self, preferredLanguages: preferredLanguages)
    }

    static func resolvedLanguageCode(
        for language: AppLanguage,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> String {
        switch language {
        case .system:
            return resolveSystemLanguageCode(preferredLanguages: preferredLanguages)
        case .en, .zhHant, .zhHans, .ja, .ko, .es, .fr:
            return language.rawValue
        }
    }

    static func resolveSystemLanguageCode(
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> String {
        for raw in preferredLanguages {
            let normalized = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "_", with: "-")
                .lowercased()
            if normalized.isEmpty {
                continue
            }

            if matchesPrefix(normalized, tag: "zh-hant")
                || matchesPrefix(normalized, tag: "zh-hk")
                || matchesPrefix(normalized, tag: "zh-tw")
                || matchesPrefix(normalized, tag: "zh-mo") {
                return AppLanguage.zhHant.rawValue
            }
            if matchesPrefix(normalized, tag: "zh-hans")
                || matchesPrefix(normalized, tag: "zh-cn")
                || matchesPrefix(normalized, tag: "zh-sg")
                || normalized == "zh"
                || normalized.hasPrefix("zh-") {
                return AppLanguage.zhHans.rawValue
            }
            if matchesPrefix(normalized, tag: "ja") {
                return AppLanguage.ja.rawValue
            }
            if matchesPrefix(normalized, tag: "ko") {
                return AppLanguage.ko.rawValue
            }
            if matchesPrefix(normalized, tag: "es") {
                return AppLanguage.es.rawValue
            }
            if matchesPrefix(normalized, tag: "fr") {
                return AppLanguage.fr.rawValue
            }
            if matchesPrefix(normalized, tag: "en") {
                return AppLanguage.en.rawValue
            }
        }
        return AppLanguage.en.rawValue
    }

    private static func matchesPrefix(_ normalized: String, tag: String) -> Bool {
        normalized == tag || normalized.hasPrefix(tag + "-")
    }
}
