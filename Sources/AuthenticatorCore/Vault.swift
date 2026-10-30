import Foundation
import CryptoKit

public enum VaultCrypto {
    private struct Envelope: Codable {
        let version: Int
        let ciphertext: Data
    }
    public static func newKey() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }

    public static func seal(_ accounts: [OTPAccount], key: Data) throws -> Data {
        guard key.count == 32 else { throw AuthenticatorError.invalidKey }
        let checked = try accounts.map { try $0.validated() }
        let plaintext = try JSONEncoder().encode(checked)
        let sealed = try AES.GCM.seal(plaintext, using: SymmetricKey(data: key),
                                      authenticating: Data("STILL-VAULT-v1".utf8))
        return try JSONEncoder().encode(Envelope(version: 1, ciphertext: sealed.combined!))
    }

    public static func open(_ data: Data, key: Data) throws -> [OTPAccount] {
        guard key.count == 32 else { throw AuthenticatorError.invalidKey }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.version == 1 else { throw AuthenticatorError.unsupportedVersion }
        let plaintext = try AES.GCM.open(AES.GCM.SealedBox(combined: envelope.ciphertext),
                                         using: SymmetricKey(data: key), authenticating: Data("STILL-VAULT-v1".utf8))
        return try JSONDecoder().decode([OTPAccount].self, from: plaintext).map { try $0.validated() }
    }
}

public enum RecoveryKey {
    public static func encode(_ key: Data) -> String {
        let raw = Array(Base32.encode(key))
        return stride(from: 0, to: raw.count, by: 4).map { String(raw[$0..<min($0 + 4, raw.count)]) }.joined(separator: "-")
    }
    public static func decode(_ input: String) throws -> Data {
        let key = try Base32.decode(input.replacingOccurrences(of: "-", with: ""))
        guard key.count == 32 else { throw AuthenticatorError.invalidKey }
        return key
    }
}

public enum VaultMerge {
    public static func merge(local: [OTPAccount], incoming: [OTPAccount]) -> [OTPAccount] {
        var indexed: [UUID: OTPAccount] = [:]
        for account in local + incoming {
            if let existing = indexed[account.id] {
                if existing.modifiedAt > account.modifiedAt { continue }
                // Resolve same-clock edits conservatively: a deletion wins over resurrection.
                if existing.modifiedAt == account.modifiedAt && (existing.deletedAt != nil || account.deletedAt == nil) { continue }
            }
            indexed[account.id] = account
        }
        return indexed.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }
}

public protocol VaultStorage {
    func read() throws -> Data?
    /// Must be atomic: a failed write must preserve the last successful snapshot.
    func write(_ data: Data) throws
}

public struct VaultRepository {
    private let storage: any VaultStorage
    private let key: Data
    public init(storage: any VaultStorage, key: Data) { self.storage = storage; self.key = key }
    public func load() throws -> [OTPAccount] {
        guard let data = try storage.read() else { return [] }
        return try VaultCrypto.open(data, key: key)
    }
    public func save(_ accounts: [OTPAccount]) throws { try storage.write(VaultCrypto.seal(accounts, key: key)) }
}

public struct AccountVault: Sendable {
    public private(set) var accounts: [OTPAccount]
    public init(accounts: [OTPAccount] = []) { self.accounts = accounts }
    public var visibleAccounts: [OTPAccount] { accounts.filter { $0.deletedAt == nil } }
    public var deletedAccounts: [OTPAccount] { accounts.filter { $0.deletedAt != nil } }
    public func search(_ term: String) -> [OTPAccount] {
        visibleAccounts.filter { term.isEmpty || ($0.issuer + " " + $0.name).localizedCaseInsensitiveContains(term) }
    }
    public mutating func add(_ account: OTPAccount) throws {
        guard !accounts.contains(where: { $0.id == account.id || ($0.secret == account.secret && $0.issuer == account.issuer && $0.name == account.name) }) else {
            throw AuthenticatorError.duplicateAccount
        }
        accounts.append(account)
    }
    public mutating func remove(_ id: UUID, at date: Date) throws {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { throw AuthenticatorError.accountNotFound }
        accounts[index].deletedAt = date
        accounts[index].modifiedAt = date
    }
    public mutating func restore(_ id: UUID, at date: Date) throws {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { throw AuthenticatorError.accountNotFound }
        accounts[index].deletedAt = nil
        accounts[index].modifiedAt = date
    }
}
