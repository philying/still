import Foundation
import Combine
import AuthenticatorCore

public struct CloudSnapshot: Sendable {
    public let data: Data?
    public let version: String?
    public init(data: Data?, version: String?) { self.data = data; self.version = version }
}

public enum ApplicationError: Error, Equatable {
    case missingKey, missingBackup, locked, conflict, cloudKey, cloudDecrypt
    case cloudAccount, cloudNetwork, cloudQuota, cloudConfiguration, cloudUnavailable

    var message: String {
        switch self {
        case .missingKey, .locked: "error.missingKey"
        case .missingBackup: "error.noCloudBackup"
        case .conflict: "error.cloudConflict"
        case .cloudKey: "error.cloudKey"
        case .cloudDecrypt: "error.cloudDecrypt"
        case .cloudAccount: "error.cloudAccount"
        case .cloudNetwork: "error.cloudNetwork"
        case .cloudQuota: "error.cloudQuota"
        case .cloudConfiguration: "error.cloudConfiguration"
        case .cloudUnavailable: "error.cloudUnavailable"
        }
    }
}

@MainActor
public struct AppDependencies {
    let authenticate: (String) async throws -> Bool
    let openStorage: () throws -> any VaultStorage
    let readKey: (Bool) throws -> Data?
    let createKey: (Bool) throws -> Data
    let fetchCloud: () async throws -> CloudSnapshot
    let saveCloud: (Data, String?) async throws -> Void
    let backupEncoder: ([OTPAccount], Data) throws -> Data
    public init(authenticate: @escaping (String) async throws -> Bool,
                openStorage: @escaping () throws -> any VaultStorage,
                readKey: @escaping (Bool) throws -> Data?, createKey: @escaping (Bool) throws -> Data,
                fetchCloud: @escaping () async throws -> CloudSnapshot,
                saveCloud: @escaping (Data, String?) async throws -> Void,
                backupEncoder: @escaping ([OTPAccount], Data) throws -> Data = VaultCrypto.seal) {
        self.authenticate = authenticate; self.openStorage = openStorage
        self.readKey = readKey; self.createKey = createKey
        self.fetchCloud = fetchCloud; self.saveCloud = saveCloud
        self.backupEncoder = backupEncoder
    }
}

@MainActor
public final class AppModel: ObservableObject {
    @Published public private(set) var vault = AccountVault()
    @Published public private(set) var isUnlocked = false
    @Published public private(set) var needsRecovery = false
    @Published public private(set) var isBusy = false
    @Published public private(set) var syncKey = "sync.notConfigured"
    @Published public var errorKey: String?
    @Published public var selectedID: UUID?
    @Published public private(set) var backupData: Data?
    @Published public private(set) var recoveryKey = ""
    @Published public var exported = false
    private let dependencies: AppDependencies
    private var storage: (any VaultStorage)?
    private var localKey: Data?
    private var revision = 0
    private var generation = 0

    public init(dependencies: AppDependencies) { self.dependencies = dependencies }
    public var selectedAccount: OTPAccount? { vault.visibleAccounts.first { $0.id == selectedID } }

    public func unlock(reason: String) async {
        guard !isBusy else { return }
        isBusy = true
        let session = generation
        defer { if generation == session { isBusy = false } }
        do {
            guard try await dependencies.authenticate(reason), generation == session else { return }
            let storage = try dependencies.openStorage()
            let existing = try storage.read()
            let key = try dependencies.readKey(false)
            self.storage = storage
            localKey = key
            needsRecovery = false
            // A missing/corrupt local key exposes recovery only. Never overwrite on add.
            if let existing {
                if let key {
                    do { vault = AccountVault(accounts: try VaultCrypto.open(existing, key: key)) }
                    catch { needsRecovery = true }
                } else { needsRecovery = true }
            }
            isUnlocked = true
            selectedID = vault.visibleAccounts.first?.id
            if needsRecovery { errorKey = "error.missingKey" }
        } catch { errorKey = "error.unlock" }
    }

    public func lock() {
        generation += 1
        isBusy = false
        isUnlocked = false
        localKey = nil
        vault = AccountVault()
        clearBackup()
    }

    private func commit(_ next: AccountVault, recovering: Bool = false) throws {
        guard isUnlocked, let storage, !needsRecovery || recovering else { throw ApplicationError.locked }
        let key = try localKey ?? dependencies.createKey(false)
        try VaultRepository(storage: storage, key: key).save(next.accounts)
        localKey = key; vault = next; needsRecovery = false
        revision += 1; syncKey = "sync.pending"
    }

    public func add(_ account: OTPAccount) throws {
        var next = vault
        try next.add(account)
        try commit(next)
        selectedID = account.id
    }

    public func delete(_ id: UUID) {
        do {
            var next = vault; try next.remove(id, at: .now); try commit(next)
            if selectedID == id { selectedID = vault.visibleAccounts.first?.id }
        } catch { errorKey = "error.save" }
    }

    public func restoreDeleted(_ id: UUID) {
        do { var next = vault; try next.restore(id, at: .now); try commit(next) }
        catch { errorKey = "error.save" }
    }

    public func sync(restoreOnly: Bool) async {
        guard isUnlocked, !isBusy else { return }
        isBusy = true; syncKey = "sync.working"
        let startRevision = revision, session = generation
        defer { if generation == session { isBusy = false } }
        do {
            let snapshot = try await dependencies.fetchCloud()
            guard generation == session, isUnlocked else { return }
            let key: Data
            if snapshot.data != nil {
                guard let existing = try dependencies.readKey(true) else { throw ApplicationError.cloudKey }
                key = existing
            } else {
                if restoreOnly { throw ApplicationError.missingBackup }
                guard !needsRecovery else { throw ApplicationError.missingKey }
                key = try dependencies.createKey(true)
            }
            let incoming: [OTPAccount]
            do { incoming = try snapshot.data.map { try VaultCrypto.open($0, key: key) } ?? [] }
            catch { throw ApplicationError.cloudDecrypt }
            let merged = VaultMerge.merge(local: vault.accounts, incoming: incoming)
            if !restoreOnly {
                guard !needsRecovery else { throw ApplicationError.missingKey }
                try await dependencies.saveCloud(VaultCrypto.seal(merged, key: key), snapshot.version)
            }
            guard generation == session, isUnlocked else { return }
            let changedWhileSyncing = revision != startRevision
            try commit(AccountVault(accounts: VaultMerge.merge(local: vault.accounts, incoming: merged)), recovering: restoreOnly)
            syncKey = changedWhileSyncing || restoreOnly ? "sync.pending" : "sync.complete"
            selectedID = selectedID ?? vault.visibleAccounts.first?.id
            errorKey = nil
        } catch {
            guard generation == session else { return }
            syncKey = "sync.failed"
            errorKey = (error as? ApplicationError)?.message ?? (restoreOnly ? "error.restoreCloud" : "error.sync")
        }
    }

    public func prepareBackup() {
        guard isUnlocked, !needsRecovery else { errorKey = "error.backup"; return }
        do {
            let key = VaultCrypto.newKey()
            backupData = try dependencies.backupEncoder(vault.accounts, key)
            recoveryKey = RecoveryKey.encode(key); exported = false
        } catch { errorKey = "error.backup" }
    }

    public func clearBackup() { backupData = nil; recoveryKey = ""; exported = false }

    public func importBackup(_ data: Data, recovery: String) throws {
        guard data.count <= 10_000_000 else { throw AuthenticatorError.invalidParameters }
        let incoming = try VaultCrypto.open(data, key: RecoveryKey.decode(recovery))
        try commit(AccountVault(accounts: VaultMerge.merge(local: vault.accounts, incoming: incoming)), recovering: true)
        selectedID = selectedID ?? vault.visibleAccounts.first?.id
        errorKey = nil
    }
}
