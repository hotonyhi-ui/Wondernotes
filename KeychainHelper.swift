import Darwin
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

protocol KeychainBackend {
    func readData(service: String, account: String) -> (status: OSStatus, data: Data?)
    func hasItem(service: String, account: String) -> Bool
    func addData(_ data: Data, service: String, account: String) -> OSStatus
    func updateData(_ data: Data, service: String, account: String) -> OSStatus
    func deleteItem(service: String, account: String) -> OSStatus
}

struct SecurityKeychainBackend: KeychainBackend {
    private func baseQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
    }

    func readData(service: String, account: String) -> (status: OSStatus, data: Data?) {
        var query = baseQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (status, status == errSecSuccess ? item as? Data : nil)
    }

    func hasItem(service: String, account: String) -> Bool {
        var query = baseQuery(service: service, account: account)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
    }

    func addData(_ data: Data, service: String, account: String) -> OSStatus {
        var addQuery = baseQuery(service: service, account: account)
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil)
    }

    func updateData(_ data: Data, service: String, account: String) -> OSStatus {
        let query = baseQuery(service: service, account: account)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        return SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
    }

    func deleteItem(service: String, account: String) -> OSStatus {
        SecItemDelete(baseQuery(service: service, account: account) as CFDictionary)
    }
}

enum KeychainHelper {
    static let service = "com.tony.lecturenotes.asr-keys"

    private static let lock = NSLock()
    private static var _backend: any KeychainBackend = SecurityKeychainBackend()
    private static var apiKeyCache: [CloudASRProvider: String?] = [:]
    private static var hasAPIKeyCache: [CloudASRProvider: Bool] = [:]
    private static var cacheGeneration: UInt64 = 0
    private static var backendGeneration: UInt64 = 0

    static var backend: any KeychainBackend {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _backend
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            _backend = newValue
            backendGeneration &+= 1
            cacheGeneration &+= 1
            apiKeyCache.removeAll()
            hasAPIKeyCache.removeAll()
        }
    }

    static func resetBackend() {
        backend = SecurityKeychainBackend()
    }

    static func invalidateCache() {
        lock.lock()
        defer { lock.unlock() }
        cacheGeneration &+= 1
        apiKeyCache.removeAll()
        hasAPIKeyCache.removeAll()
    }

    @discardableResult
    static func setAPIKey(_ key: String, for provider: CloudASRProvider) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return deleteAPIKey(for: provider)
        }
        guard let data = trimmed.data(using: .utf8) else {
            return false
        }

        lock.lock()
        let currentBackend = _backend
        let startBackendGen = backendGeneration
        lock.unlock()
        // Delete before adding so macOS binds the new item's ACL to the current app signature.
        let deleteStatus = currentBackend.deleteItem(service: service, account: provider.accountKey)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            return false
        }

        let addStatus = currentBackend.addData(data, service: service, account: provider.accountKey)
        let succeeded: Bool
        if addStatus == errSecDuplicateItem {
            succeeded = currentBackend.updateData(data, service: service, account: provider.accountKey) == errSecSuccess
        } else {
            succeeded = addStatus == errSecSuccess
        }

        lock.lock()
        if backendGeneration == startBackendGen {
            cacheGeneration &+= 1
            if succeeded {
                apiKeyCache[provider] = .some(trimmed)
                hasAPIKeyCache[provider] = true
            } else if deleteStatus == errSecSuccess {
                // Delete already removed the previous Keychain item; clear any stale cached entry.
                apiKeyCache[provider] = .some(nil)
                hasAPIKeyCache[provider] = false
            }
        }
        lock.unlock()
        return succeeded
    }

    static func apiKey(for provider: CloudASRProvider, bypassCache: Bool = false) -> String? {
        lock.lock()
        let currentBackend = _backend
        let startGeneration = cacheGeneration
        if !bypassCache {
            if let cached = apiKeyCache[provider] {
                lock.unlock()
                return cached
            }
            if hasAPIKeyCache[provider] == false {
                lock.unlock()
                return nil
            }
        }
        lock.unlock()

        // Never hold lock across Keychain IPC because macOS may block on an authorization prompt.
        let result = currentBackend.readData(service: service, account: provider.accountKey)
        switch result.status {
        case errSecSuccess:
            guard let data = result.data,
                  let decoded = String(data: data, encoding: .utf8) else {
                return nil
            }
            let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = trimmed.isEmpty ? nil : trimmed
            lock.lock()
            if cacheGeneration == startGeneration {
                apiKeyCache[provider] = .some(value)
                hasAPIKeyCache[provider] = (value != nil)
            }
            lock.unlock()
            return value
        case errSecItemNotFound:
            lock.lock()
            if cacheGeneration == startGeneration {
                apiKeyCache[provider] = .some(nil)
                hasAPIKeyCache[provider] = false
            }
            lock.unlock()
            return nil
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed:
            // Cache the denied read for this session so repeated calls do not spam prompts.
            // Do not mark hasAPIKeyCache false because the Keychain item still exists.
            lock.lock()
            if cacheGeneration == startGeneration {
                apiKeyCache[provider] = .some(nil)
            }
            lock.unlock()
            return nil
        default:
            return nil
        }
    }

    static func hasAPIKey(for provider: CloudASRProvider) -> Bool {
        lock.lock()
        let currentBackend = _backend
        let startGeneration = cacheGeneration
        if let cached = hasAPIKeyCache[provider] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let exists = currentBackend.hasItem(service: service, account: provider.accountKey)
        lock.lock()
        if cacheGeneration == startGeneration {
            hasAPIKeyCache[provider] = exists
            if !exists {
                apiKeyCache[provider] = .some(nil)
            }
        }
        lock.unlock()
        return exists
    }

    @discardableResult
    static func deleteAPIKey(for provider: CloudASRProvider) -> Bool {
        lock.lock()
        let currentBackend = _backend
        let startBackendGen = backendGeneration
        lock.unlock()
        let status = currentBackend.deleteItem(service: service, account: provider.accountKey)
        if status == errSecSuccess || status == errSecItemNotFound {
            lock.lock()
            if backendGeneration == startBackendGen {
                cacheGeneration &+= 1
                apiKeyCache[provider] = .some(nil)
                hasAPIKeyCache[provider] = false
            }
            lock.unlock()
            return true
        }
        return false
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
        let currentBackend = backend
        let deleteStatus = currentBackend.deleteItem(service: service, account: account)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            return false
        }
        let addStatus = currentBackend.addData(data, service: service, account: account)
        let ok = addStatus == errSecDuplicateItem
            ? currentBackend.updateData(data, service: service, account: account) == errSecSuccess
            : addStatus == errSecSuccess
        if service == Self.service && (ok || deleteStatus == errSecSuccess) {
            invalidateCache()
        }
        return ok
    }

    static func genericSecret(service: String, account: String) -> Data? {
        let result = backend.readData(service: service, account: account)
        guard result.status == errSecSuccess else { return nil }
        return result.data
    }

    @discardableResult
    static func deleteGenericSecret(service: String, account: String) -> Bool {
        let status = backend.deleteItem(service: service, account: account)
        let ok = status == errSecSuccess || status == errSecItemNotFound
        if ok && service == Self.service {
            invalidateCache()
        }
        return ok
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
        if let port = components.port, !(1...65535).contains(port) {
            return nil
        }
        let hostCheck = validateCustomBaseURLHost(
            rawHost,
            percentEncodedHost: components.percentEncodedHost,
            scheme: scheme
        )
        guard hostCheck.valid else {
            return nil
        }
        return components.url
    }

    private static func validateCustomBaseURLHost(
        _ rawHost: String,
        percentEncodedHost: String?,
        scheme: String
    ) -> (valid: Bool, isLoopback: Bool) {
        if percentEncodedHost?.contains("%") == true {
            return (false, false)
        }
        let hasOpenBracket = rawHost.hasPrefix("[")
        let hasCloseBracket = rawHost.hasSuffix("]")
        if hasOpenBracket != hasCloseBracket {
            return (false, false)
        }
        let host = hasOpenBracket ? String(rawHost.dropFirst().dropLast()) : rawHost
        guard !host.isEmpty,
              !host.contains("["),
              !host.contains("]"),
              !host.contains("%"),
              !host.hasSuffix("."),
              !host.contains(where: { $0.isWhitespace || $0.isNewline }),
              host.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
            return (false, false)
        }

        var addr6 = in6_addr()
        if host.withCString({ inet_pton(AF_INET6, $0, &addr6) }) == 1 {
            let bytes = withUnsafeBytes(of: &addr6) { Array($0) }
            // Unspecified ::
            if bytes.allSatisfy({ $0 == 0 }) {
                return (false, false)
            }
            // Loopback ::1 — allow only canonical "::1".
            if bytes[0..<15].allSatisfy({ $0 == 0 }) && bytes[15] == 1 {
                return host == "::1" ? (true, true) : (false, false)
            }
            // IPv4-compatible ::/96, IPv4-mapped ::ffff:0:0/96, IPv4-translated ::ffff:0:0:0/96.
            if bytes[0..<12].allSatisfy({ $0 == 0 })
                || (bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff)
                || (bytes[0..<8].allSatisfy({ $0 == 0 }) && bytes[8] == 0xff && bytes[9] == 0xff && bytes[10] == 0 && bytes[11] == 0) {
                return (false, false)
            }
            // NAT64 64:ff9b::/96 and local-use 64:ff9b:1::/48.
            if bytes[0] == 0x00 && bytes[1] == 0x64 && bytes[2] == 0xff && bytes[3] == 0x9b,
               bytes[4..<12].allSatisfy({ $0 == 0 }) || (bytes[4] == 0x00 && bytes[5] == 0x01) {
                return (false, false)
            }
            // Link-local fe80::/10 and deprecated site-local fec0::/10.
            if bytes[0] == 0xfe && (bytes[1] & 0x80) == 0x80 {
                return (false, false)
            }
            // Unique Local Address (ULA) fc00::/7.
            if (bytes[0] & 0xfe) == 0xfc {
                return (false, false)
            }
            // Multicast ff00::/8.
            if bytes[0] == 0xff {
                return (false, false)
            }
            // 6to4 2002::/16 carrying special/link-local/loopback IPv4.
            if bytes[0] == 0x20 && bytes[1] == 0x02 {
                let b0 = bytes[2], b1 = bytes[3]
                if b0 == 0 || b0 == 127 || (b0 == 169 && b1 == 254) || b0 >= 224 {
                    return (false, false)
                }
            }
            // Teredo 2001:0000::/32.
            if bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x00 && bytes[3] == 0x00 {
                return (false, false)
            }
            return (scheme == "https", false)
        }
        if hasOpenBracket {
            return (false, false)
        }

        if let ip = parseCanonicalIPv4(host) {
            let b0 = UInt8((ip >> 24) & 0xff)
            let b1 = UInt8((ip >> 16) & 0xff)
            // Unspecified 0.0.0.0/8.
            if b0 == 0 {
                return (false, false)
            }
            // Loopback 127.0.0.0/8 — allow only canonical 127.0.0.1.
            if b0 == 127 {
                return ip == 0x7F000001 ? (true, true) : (false, false)
            }
            // Link-local / cloud metadata 169.254.0.0/16.
            if b0 == 169 && b1 == 254 {
                return (false, false)
            }
            // Multicast & reserved 224.0.0.0/4.
            if b0 >= 224 {
                return (false, false)
            }
            return (scheme == "https", false)
        }

        // Reject non-canonical IPv4 literals (decimal, hex, octal, shorthand).
        var atonAddr = in_addr()
        if host.withCString({ inet_aton($0, &atonAddr) }) != 0 {
            return (false, false)
        }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard !labels.isEmpty, labels.allSatisfy({ !$0.isEmpty }) else {
            return (false, false)
        }
        if let tld = labels.last {
            let isAllDigits = tld.allSatisfy { $0.isASCII && $0.isNumber }
            let isHexLiteral = tld.hasPrefix("0x") && tld.dropFirst(2).allSatisfy { $0.isHexDigit }
            if isAllDigits || isHexLiteral {
                return (false, false)
            }
        }
        let normalizedHost = String(host.reversed().drop(while: { $0 == "." }).reversed()).lowercased()
        if normalizedHost == "metadata" || normalizedHost == "metadata.google.internal" {
            return (false, false)
        }
        if host == "localhost" {
            return (true, true)
        }
        if host.hasSuffix(".localhost") {
            return (false, false)
        }
        return (scheme == "https", false)
    }

    private static func parseCanonicalIPv4(_ host: String) -> UInt32? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var octets: [UInt8] = []
        octets.reserveCapacity(4)
        for part in parts {
            guard !part.isEmpty,
                  part.count <= 3,
                  part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  part.count == 1 || !part.hasPrefix("0"),
                  let value = UInt8(part) else {
                return nil
            }
            octets.append(value)
        }
        return (UInt32(octets[0]) << 24)
            | (UInt32(octets[1]) << 16)
            | (UInt32(octets[2]) << 8)
            | UInt32(octets[3])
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
