import Foundation
import Testing
@testable import AuthenticatorCore

struct VaultTests {
    let key = Data(repeating: 7, count: 32)

    @Test func encryptionRoundTripAndFailures() throws {
        let account = try sample()
        let data = try VaultCrypto.seal([account], key: key)
        #expect(try VaultCrypto.open(data, key: key) == [account])
        #expect(!String(decoding: data, as: UTF8.self).contains(account.secret))
        #expect(try VaultCrypto.seal([account], key: key) != data)
        #expect(throws: (any Error).self) { try VaultCrypto.open(data, key: Data(repeating: 8, count: 32)) }
        #expect(throws: AuthenticatorError.invalidKey) { try VaultCrypto.seal([], key: Data()) }
        #expect(throws: AuthenticatorError.invalidKey) { try VaultCrypto.open(data, key: Data()) }
        #expect(throws: (any Error).self) { try VaultCrypto.open(Data("bad".utf8), key: key) }
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["version"] = 99
        #expect(throws: AuthenticatorError.unsupportedVersion) { try VaultCrypto.open(JSONSerialization.data(withJSONObject: json), key: key) }
        #expect(VaultCrypto.newKey().count == 32)
    }

    @Test func recoveryKeyAndMerge() throws {
        let encoded = RecoveryKey.encode(key)
        #expect(try RecoveryKey.decode(encoded) == key)
        #expect(try RecoveryKey.decode(encoded.lowercased().replacingOccurrences(of: "-", with: " ")) == key)
        #expect(throws: (any Error).self) { try RecoveryKey.decode("bad") }
        #expect(throws: AuthenticatorError.invalidKey) { try RecoveryKey.decode("MY") }
        let a = try sample()
        let b = try sample(name: "updated", modifiedAt: Date(timeIntervalSince1970: 200))
        let other = try sample(id: UUID(), name: "other")
        #expect(VaultMerge.merge(local: [a], incoming: [b, other]).count == 2)
        #expect(VaultMerge.merge(local: [b], incoming: [a]) == [b])
        #expect(VaultMerge.merge(local: [a], incoming: [a]) == [a])
        var deleted = b
        deleted.deletedAt = Date(timeIntervalSince1970: 200)
        #expect(VaultMerge.merge(local: [a], incoming: [deleted]) == [deleted])
        #expect(VaultMerge.merge(local: [b], incoming: [deleted]) == [deleted])
        #expect(VaultMerge.merge(local: [deleted], incoming: [b]) == [deleted])
    }

    @Test func repositoryTransactions() throws {
        let storage = MemoryStorage()
        var repo = VaultRepository(storage: storage, key: key)
        #expect(try repo.load().isEmpty)
        let a = try sample()
        try repo.save([a])
        #expect(try repo.load() == [a])
        let snapshot = storage.data
        storage.failWrite = true
        #expect(throws: TestFailure.disk) { try repo.save([]) }
        #expect(storage.data == snapshot)
        storage.failWrite = false
        storage.failRead = true
        #expect(throws: TestFailure.disk) { try repo.load() }
        storage.failRead = false
        repo = VaultRepository(storage: storage, key: Data())
        #expect(throws: AuthenticatorError.invalidKey) { try repo.save([a]) }
    }

    @Test func applicationStateAndLayout() throws {
        let a = try sample()
        let b = try sample(id: UUID(), name: "work")
        var vault = AccountVault(accounts: [a, b])
        #expect(vault.visibleAccounts.count == 2)
        #expect(vault.search("GOOGLE").count == 2)
        #expect(vault.search("work") == [b])
        #expect(vault.search("").count == 2)
        #expect(vault.search("none").isEmpty)
        #expect(throws: AuthenticatorError.duplicateAccount) { try vault.add(a) }
        #expect(throws: AuthenticatorError.duplicateAccount) { try vault.add(sample(id: UUID())) }
        try vault.remove(a.id, at: Date(timeIntervalSince1970: 300))
        #expect(vault.visibleAccounts == [b])
        #expect(vault.deletedAccounts.count == 1)
        try vault.restore(a.id, at: Date(timeIntervalSince1970: 400))
        #expect(vault.visibleAccounts.count == 2)
        #expect(throws: AuthenticatorError.accountNotFound) { try vault.remove(UUID(), at: .now) }
        #expect(throws: AuthenticatorError.accountNotFound) { try vault.restore(UUID(), at: .now) }
        try vault.add(OTPAccount(issuer: "Other", name: "new", secret: "MY"))
        #expect(vault.visibleAccounts.count == 3)
        try vault.add(sample(id: UUID(), name: "second identity"))
        #expect(vault.visibleAccounts.count == 4)
        #expect(AdaptiveLayout.resolve(width: 390, accessibility: false) == .compact)
        #expect(AdaptiveLayout.resolve(width: 700, accessibility: false) == .expanded)
        #expect(AdaptiveLayout.resolve(width: 640, accessibility: false) == .expanded)
        #expect(AdaptiveLayout.resolve(width: 639, accessibility: false) == .compact)
        #expect(AdaptiveLayout.resolve(width: 900, accessibility: true) == .compact)
        #expect(AppLanguage.system.localeIdentifier(preferred: ["zh-Hans-CN"]) == "zh-Hans")
        #expect(AppLanguage.system.localeIdentifier(preferred: ["en-US"]) == "en")
        #expect(AppLanguage.system.localeIdentifier(preferred: []) == "en")
        #expect(AppLanguage.english.localeIdentifier(preferred: ["zh"]) == "en")
        #expect(AppLanguage.chinese.localeIdentifier(preferred: ["en"]) == "zh-Hans")
        #expect(AppLanguage.allCases.count == 3)
    }
}

enum TestFailure: Error { case disk }
final class MemoryStorage: VaultStorage {
    var data: Data?
    var failWrite = false
    var failRead = false
    func read() throws -> Data? { if failRead { throw TestFailure.disk }; return data }
    func write(_ data: Data) throws { if failWrite { throw TestFailure.disk }; self.data = data }
}
