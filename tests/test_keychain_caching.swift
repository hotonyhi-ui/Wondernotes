import Foundation
import Security

private final class MockKeychainBackend: KeychainBackend {
    private let lock = NSLock()
    var storage: [String: Data] = [:]
    var readStatusOverrides: [String: OSStatus] = [:]
    var readDataCalls = 0
    var hasItemCalls = 0
    var addDataCalls = 0
    var updateDataCalls = 0
    var deleteItemCalls = 0
    var operations: [String] = []

    private func key(service: String, account: String) -> String {
        "\(service)\u{0000}\(account)"
    }

    func resetCounters() {
        lock.lock()
        defer { lock.unlock() }
        readDataCalls = 0
        hasItemCalls = 0
        addDataCalls = 0
        updateDataCalls = 0
        deleteItemCalls = 0
        operations.removeAll()
    }

    func seed(_ value: String, for provider: CloudASRProvider) {
        lock.lock()
        defer { lock.unlock() }
        storage[key(service: KeychainHelper.service, account: provider.accountKey)] = Data(value.utf8)
    }

    func setReadStatusOverride(_ status: OSStatus?, for provider: CloudASRProvider) {
        lock.lock()
        defer { lock.unlock() }
        let k = key(service: KeychainHelper.service, account: provider.accountKey)
        if let status {
            readStatusOverrides[k] = status
        } else {
            readStatusOverrides.removeValue(forKey: k)
        }
    }

    func readData(service: String, account: String) -> (status: OSStatus, data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        readDataCalls += 1
        operations.append("read:\(account)")
        let k = key(service: service, account: account)
        if let override = readStatusOverrides[k] {
            return (override, nil)
        }
        guard let data = storage[k] else {
            return (errSecItemNotFound, nil)
        }
        return (errSecSuccess, data)
    }

    func hasItem(service: String, account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        hasItemCalls += 1
        operations.append("has:\(account)")
        return storage[key(service: service, account: account)] != nil
    }

    func addData(_ data: Data, service: String, account: String) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        addDataCalls += 1
        operations.append("add:\(account)")
        let k = key(service: service, account: account)
        if storage[k] != nil {
            return errSecDuplicateItem
        }
        storage[k] = data
        return errSecSuccess
    }

    func updateData(_ data: Data, service: String, account: String) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        updateDataCalls += 1
        operations.append("update:\(account)")
        let k = key(service: service, account: account)
        guard storage[k] != nil else {
            return errSecItemNotFound
        }
        storage[k] = data
        return errSecSuccess
    }

    func deleteItem(service: String, account: String) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        deleteItemCalls += 1
        operations.append("delete:\(account)")
        let k = key(service: service, account: account)
        guard storage.removeValue(forKey: k) != nil else {
            return errSecItemNotFound
        }
        return errSecSuccess
    }
}

@main
enum KeychainCachingTests {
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

    static func main() {
        defer { KeychainHelper.resetBackend() }

        // Test 1: read caching
        let mock1 = MockKeychainBackend()
        mock1.seed("gem-secret", for: .gemini)
        KeychainHelper.backend = mock1
        expect(KeychainHelper.apiKey(for: .gemini) == "gem-secret", "first read returns seeded Gemini key")
        expect(KeychainHelper.apiKey(for: .gemini) == "gem-secret", "second read returns cached Gemini key")
        expect(mock1.readDataCalls == 1, "readData called once for two consecutive reads (got \(mock1.readDataCalls))")

        // Test 2: missing-key caching
        let mock2 = MockKeychainBackend()
        KeychainHelper.backend = mock2
        expect(KeychainHelper.apiKey(for: .openai) == nil, "first read for missing OpenAI key returns nil")
        expect(KeychainHelper.apiKey(for: .openai) == nil, "second read for missing OpenAI key returns nil")
        expect(mock2.readDataCalls == 1, "readData called once for missing key (got \(mock2.readDataCalls))")

        // Test 3: denied-read caching + bypassCache
        let mock3 = MockKeychainBackend()
        mock3.seed("cohere-secret", for: .cohere)
        mock3.setReadStatusOverride(errSecUserCanceled, for: .cohere)
        KeychainHelper.backend = mock3
        expect(KeychainHelper.apiKey(for: .cohere) == nil, "denied read returns nil")
        expect(KeychainHelper.apiKey(for: .cohere) == nil, "second denied read returns cached nil")
        expect(mock3.readDataCalls == 1, "denied read cached to prevent prompt spam (got \(mock3.readDataCalls))")
        expect(KeychainHelper.hasAPIKey(for: .cohere), "hasAPIKey stays true even when read was canceled")
        mock3.setReadStatusOverride(nil, for: .cohere)
        expect(KeychainHelper.apiKey(for: .cohere, bypassCache: true) == "cohere-secret", "bypassCache retries backend and returns key")
        expect(mock3.readDataCalls == 2, "bypassCache performed a second readData call (got \(mock3.readDataCalls))")

        // Test 4: delete-then-add ACL refresh + write-through cache
        let mock4 = MockKeychainBackend()
        mock4.seed("old-key", for: .gemini)
        KeychainHelper.backend = mock4
        mock4.resetCounters()
        expect(KeychainHelper.setAPIKey("  fresh-key \n", for: .gemini), "setAPIKey updates existing Gemini key")
        expect(
            mock4.operations == ["delete:gemini", "add:gemini"],
            "setAPIKey uses delete-then-add to refresh ACL (got \(mock4.operations))"
        )
        expect(KeychainHelper.apiKey(for: .gemini) == "fresh-key", "apiKey returns newly written trimmed key")
        expect(mock4.readDataCalls == 0, "write-through cache avoids readData after setAPIKey (got \(mock4.readDataCalls))")

        // Test 5: delete invalidation
        let mock5 = MockKeychainBackend()
        mock5.seed("temp-key", for: .gemini)
        KeychainHelper.backend = mock5
        _ = KeychainHelper.apiKey(for: .gemini)
        mock5.resetCounters()
        expect(KeychainHelper.deleteAPIKey(for: .gemini), "deleteAPIKey succeeds")
        expect(!KeychainHelper.hasAPIKey(for: .gemini), "hasAPIKey is false after delete")
        expect(!KeychainHelper.configuredProviders().contains(.gemini), "configuredProviders excludes deleted provider")
        expect(KeychainHelper.apiKey(for: .gemini) == nil, "apiKey is nil after delete")
        expect(mock5.readDataCalls == 0, "delete invalidates read cache without re-reading (got \(mock5.readDataCalls))")

        // Test 6: attribute lookup caching
        let mock6 = MockKeychainBackend()
        mock6.seed("openai-key", for: .openai)
        KeychainHelper.backend = mock6
        let firstProviders = KeychainHelper.configuredProviders()
        let firstHasCalls = mock6.hasItemCalls
        let secondProviders = KeychainHelper.configuredProviders()
        expect(firstProviders == [.openai], "configuredProviders returns [.openai]")
        expect(secondProviders == [.openai], "cached configuredProviders returns [.openai]")
        expect(firstHasCalls == CloudASRProvider.allCases.count, "first configuredProviders checks each provider once (got \(firstHasCalls))")
        expect(mock6.hasItemCalls == firstHasCalls, "second configuredProviders hits cache with 0 new hasItem calls (got \(mock6.hasItemCalls - firstHasCalls))")

        // Test 7: failed add after delete in setAPIKey invalidates stale cache
        final class FailingAddBackend: KeychainBackend {
            let inner = MockKeychainBackend()
            var failAdd = false
            var onAddHook: (() -> Void)?
            func readData(service: String, account: String) -> (status: OSStatus, data: Data?) {
                inner.readData(service: service, account: account)
            }
            func hasItem(service: String, account: String) -> Bool {
                inner.hasItem(service: service, account: account)
            }
            func addData(_ data: Data, service: String, account: String) -> OSStatus {
                onAddHook?()
                if failAdd { return errSecAuthFailed }
                return inner.addData(data, service: service, account: account)
            }
            func updateData(_ data: Data, service: String, account: String) -> OSStatus {
                inner.updateData(data, service: service, account: account)
            }
            func deleteItem(service: String, account: String) -> OSStatus {
                inner.deleteItem(service: service, account: account)
            }
        }
        let failBackend = FailingAddBackend()
        failBackend.inner.seed("old-openai-key", for: .openai)
        KeychainHelper.backend = failBackend
        expect(KeychainHelper.apiKey(for: .openai) == "old-openai-key", "seeds cache with old key")
        failBackend.failAdd = true
        expect(!KeychainHelper.setAPIKey("new-openai-key", for: .openai), "setAPIKey returns false when addData fails")
        expect(KeychainHelper.apiKey(for: .openai) == nil, "stale cached key is invalidated when delete succeeded but add failed")
        expect(!KeychainHelper.hasAPIKey(for: .openai), "hasAPIKey reflects deletion after failed re-add")

        // Test 8: swapping backend mid-setAPIKey does not pollute new backend's cache
        let oldBackend = FailingAddBackend()
        let freshBackend = MockKeychainBackend()
        freshBackend.seed("fresh-backend-key", for: .gemini)
        oldBackend.onAddHook = {
            KeychainHelper.backend = freshBackend
        }
        KeychainHelper.backend = oldBackend
        _ = KeychainHelper.setAPIKey("stale-write-key", for: .gemini)
        expect(KeychainHelper.apiKey(for: .gemini) == "fresh-backend-key", "backend swap mid-setAPIKey does not leak old write into new backend cache")

        // Test 9: setGenericSecret targeting KeychainHelper.service invalidates provider cache
        let mock9 = MockKeychainBackend()
        mock9.seed("initial-key", for: .elevenlabs)
        KeychainHelper.backend = mock9
        expect(KeychainHelper.apiKey(for: .elevenlabs) == "initial-key", "populates elevenlabs cache")
        _ = KeychainHelper.setGenericSecret(Data("rotated-key".utf8), service: KeychainHelper.service, account: CloudASRProvider.elevenlabs.accountKey)
        expect(KeychainHelper.apiKey(for: .elevenlabs) == "rotated-key", "setGenericSecret invalidates KeychainHelper.service cache")

        if failed > 0 {
            fputs("FAILED: \(failed) failed, \(passed) passed\n", stderr)
            exit(1)
        }
        print("OK: all \(passed) keychain caching assertions passed")
    }
}
