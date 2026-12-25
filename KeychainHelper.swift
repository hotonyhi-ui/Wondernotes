import Foundation
import Security

enum CloudASRProvider: String, CaseIterable, Codable, Identifiable {
    case openai = "openai"
    case cohere = "cohere"
    case elevenlabs = "elevenlabs"
    case gemini = "gemini"
    case customOpenAI = "custom_openai"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openai: return "OpenAI"
        case .cohere: return "Cohere"
        case .elevenlabs: return "ElevenLabs"
        case .gemini: return "Google Gemini"
        case .customOpenAI: return "Custom OpenAI-Compatible"
        }
    }

    var accountKey: String { rawValue }
}

enum KeychainHelper {
    static let service = "com.tony.lecturenotes.asr-keys"

    @discardableResult
    static func setAPIKey(_ key: String, for provider: CloudASRProvider) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return deleteAPIKey(for: provider)
        }
        guard let data = trimmed.data(using: .utf8) else {
            return false
        }

        let query = baseQuery(for: provider)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        if updateStatus != errSecItemNotFound {
            return false
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary) == errSecSuccess
        }
        return addStatus == errSecSuccess
    }

    static func apiKey(for provider: CloudASRProvider) -> String? {
        var query = baseQuery(for: provider)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let decoded = String(data: data, encoding: .utf8) else {
            return nil
        }
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func hasAPIKey(for provider: CloudASRProvider) -> Bool {
        var query = baseQuery(for: provider)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
    }

    @discardableResult
    static func deleteAPIKey(for provider: CloudASRProvider) -> Bool {
        let status = SecItemDelete(baseQuery(for: provider) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func configuredProviders() -> Set<CloudASRProvider> {
        var result = Set<CloudASRProvider>()
        for provider in CloudASRProvider.allCases where hasAPIKey(for: provider) {
            result.insert(provider)
        }
        return result
    }

    @discardableResult
    static func setGenericSecret(_ data: Data, service: String, account: String) -> Bool {
        let query = genericQuery(service: service, account: account)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        if updateStatus != errSecItemNotFound {
            return false
        }
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary) == errSecSuccess
        }
        return addStatus == errSecSuccess
    }

    static func genericSecret(service: String, account: String) -> Data? {
        var query = genericQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    @discardableResult
    static func deleteGenericSecret(service: String, account: String) -> Bool {
        let status = SecItemDelete(genericQuery(service: service, account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func genericQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    static func testConnection(
        provider: CloudASRProvider,
        apiKey: String,
        customBaseURL: String = "",
        customModel: String = ""
    ) async -> (ok: Bool, message: String) {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider != .customOpenAI && trimmedKey.isEmpty {
            return (false, "Enter an API key for \(provider.displayName).")
        }

        let endpointURL: URL
        switch provider {
        case .openai:
            endpointURL = URL(string: "https://api.openai.com/v1/models")!
        case .cohere:
            endpointURL = URL(string: "https://api.cohere.com/v1/models")!
        case .elevenlabs:
            endpointURL = URL(string: "https://api.elevenlabs.io/v1/models")!
        case .gemini:
            // Keep Gemini API key strictly in the x-goog-api-key header, never in the URL.
            endpointURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!
        case .customOpenAI:
            guard let resolved = resolveCustomModelsURL(from: customBaseURL) else {
                return (false, "Enter a valid https:// base URL (or http://localhost for local servers).")
            }
            endpointURL = resolved
        }

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 8.0
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        switch provider {
        case .openai, .cohere:
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        case .customOpenAI:
            if !trimmedKey.isEmpty {
                request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            }
        case .elevenlabs:
            request.setValue(trimmedKey, forHTTPHeaderField: "xi-api-key")
        case .gemini:
            request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8.0
        config.timeoutIntervalForResource = 8.0
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let delegate = NoRedirectDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return (false, "Unexpected non-HTTP response from \(provider.displayName).")
            }

            let statusCode = httpResponse.statusCode
            switch statusCode {
            case 200...299:
                let trimmedModel = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
                if provider == .customOpenAI && !trimmedModel.isEmpty,
                   let listedIDs = parseModelIDs(from: data),
                   !listedIDs.isEmpty,
                   !listedIDs.contains(trimmedModel) {
                    return (true, "Connected, though '\(trimmedModel)' was not listed in /models.")
                }
                return (true, "Connected to \(provider.displayName).")
            case 401, 403:
                return (false, "Authentication failed (HTTP \(statusCode)). Check your API key.")
            case 404:
                return (false, "Endpoint not found (HTTP 404). Check the base URL.")
            default:
                return (false, "\(provider.displayName) returned HTTP \(statusCode).")
            }
        } catch {
            let detail = sanitize(error.localizedDescription, secret: trimmedKey)
            return (false, "Connection failed: \(detail)")
        }
    }

    private static func baseQuery(for provider: CloudASRProvider) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.accountKey,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    static func validateCustomOpenAIBaseURL(_ rawBaseURL: String) -> URL? {
        var trimmed = rawBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil,
              let rawHost = components.host?.lowercased(),
              !rawHost.isEmpty else {
            return nil
        }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        // Reject link-local / cloud metadata addresses.
        if host.hasPrefix("169.254.") || host.hasPrefix("fe80:") {
            return nil
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
        if scheme == "http" && !isLoopback {
            return nil
        }
        return components.url
    }

    private static func resolveCustomModelsURL(from rawBaseURL: String) -> URL? {
        guard let baseURL = validateCustomOpenAIBaseURL(rawBaseURL) else { return nil }
        var trimmed = baseURL.absoluteString
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }

        let lowered = trimmed.lowercased()
        let fullString: String
        if lowered.hasSuffix("/v1/models") || lowered.hasSuffix("/models") {
            fullString = trimmed
        } else if lowered.hasSuffix("/v1") {
            fullString = trimmed + "/models"
        } else {
            fullString = trimmed + "/v1/models"
        }

        return URL(string: fullString)
    }

    private static func parseModelIDs(from data: Data) -> Set<String>? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = object["data"] as? [[String: Any]] else {
            return nil
        }
        var ids = Set<String>()
        for entry in entries {
            if let id = entry["id"] as? String {
                ids.insert(id)
            }
        }
        return ids
    }

    private static func sanitize(_ text: String, secret: String) -> String {
        guard !secret.isEmpty else { return text }
        return text.replacingOccurrences(of: secret, with: "[redacted]")
    }
}
