import Foundation
import Testing
import AuthenticatorCore
@testable import AuthenticatorApplication

@MainActor
struct AppModelTests {
    @Test func defaultBackupEncoderProducesPortableAuthenticatedBackup() async throws {
        let storage = TestStorage(), key = VaultCrypto.newKey()
        let model = AppModel(dependencies: AppDependencies(
            authenticate: { _ in true }, openStorage: { storage }, readKey: { _ in nil },
            createKey: { _ in key }, fetchCloud: { CloudSnapshot(data: nil, version: nil) }, saveCloud: { _, _ in }
        ))
        await model.unlock(reason: "test")
        let account = try sampleAccount()
        try model.add(account)
        model.prepareBackup()
        #expect(try VaultCrypto.open(#require(model.backupData), key: RecoveryKey.decode(model.recoveryKey)) == [account])
    }

    @Test func unlockLockAndPersistence() async throws {
        let env = TestEnvironment()
        let model = env.model()
        await model.unlock(reason: "test")
        #expect(model.isUnlocked)
        #expect(model.vault.accounts.isEmpty)
        let account = try sampleAccount()
        try model.add(account)
        #expect(model.selectedAccount == account)
        #expect(model.syncKey == "sync.pending")
        let encrypted = try #require(env.storage.data)
        #expect(try VaultCrypto.open(encrypted, key: env.local!) == [account])
        model.lock()
        #expect(!model.isUnlocked && model.vault.accounts.isEmpty)
        #expect(model.backupData == nil && model.recoveryKey.isEmpty)
        await model.unlock(reason: "again")
        #expect(model.selectedAccount == account)
        model.delete(account.id)
        #expect(model.vault.visibleAccounts.isEmpty && model.selectedAccount == nil)
        model.restoreDeleted(account.id)
        #expect(model.vault.visibleAccounts.count == 1)
    }

    @Test func failedWritesKeepPublishedStateAndCiphertext() async throws {
        let env = TestEnvironment()
        let sut = env.model()
        await sut.unlock(reason: "test")
        let account = try sampleAccount()
        try sut.add(account)
        let before = env.storage.data
        env.storage.fail = true
        sut.delete(account.id)
        #expect(sut.errorKey == "error.save")
        #expect(sut.vault.visibleAccounts == [account] && env.storage.data == before)
        sut.restoreDeleted(account.id)
        #expect(sut.errorKey == "error.save")
        #expect(throws: ApplicationTestFailure.disk) { try sut.add(sampleAccount(name: "new")) }
    }

    @Test func backupImportAndWrongKeyAreAtomic() async throws {
        let env = TestEnvironment(), sut = TestEnvironment().model()
        await sut.unlock(reason: "test")
        let account = try sampleAccount()
        try sut.add(account)
        sut.prepareBackup()
        let backup = try #require(sut.backupData), key = sut.recoveryKey
        let destination = env.model()
        await destination.unlock(reason: "test")
        try destination.importBackup(backup, recovery: key)
        try destination.importBackup(backup, recovery: key)
        #expect(destination.vault.accounts == [account])
        #expect(throws: (any Error).self) { try destination.importBackup(backup, recovery: "wrong") }
        #expect(throws: AuthenticatorError.invalidParameters) { try destination.importBackup(Data(repeating: 0, count: 10_000_001), recovery: key) }
        #expect(destination.vault.accounts == [account])
    }

    @Test func cloudSyncAndRestore() async throws {
        let env = TestEnvironment()
        let model = env.model()
        await model.unlock(reason: "test")
        let account = try sampleAccount()
        try model.add(account)
        await model.sync(restoreOnly: false)
        #expect(model.syncKey == "sync.complete")
        #expect(try VaultCrypto.open(env.remote!, key: env.cloud!) == [account])
        let second = TestEnvironment()
        second.remote = env.remote; second.cloud = env.cloud
        let restored = second.model()
        await restored.unlock(reason: "test")
        await restored.sync(restoreOnly: true)
        #expect(restored.vault.accounts == [account])
        #expect(restored.syncKey == "sync.pending")
        await restored.sync(restoreOnly: false)
        #expect(restored.syncKey == "sync.complete")
    }

    @Test func authenticationFailureBusyAndCancelledSession() async {
        let env = TestEnvironment(), sut = TestEnvironment().model()
        await sut.sync(restoreOnly: false) // Locked: no access to cloud or disk.
        sut.prepareBackup()
        #expect(sut.errorKey == "error.backup")
        let model = env.model()
        env.authenticated = false
        await model.unlock(reason: "cancel")
        #expect(!model.isUnlocked)
        env.authenticated = true; env.authError = true
        await model.unlock(reason: "error")
        #expect(model.errorKey == "error.unlock")
        env.authError = false
        env.onAuthenticate = { await model.unlock(reason: "already busy"); model.lock() }
        await model.unlock(reason: "background")
        #expect(!model.isUnlocked)
        env.onAuthenticate = nil; env.storage.fail = true
        await model.unlock(reason: "disk error")
        #expect(!model.isUnlocked && model.errorKey == "error.unlock")
    }

    @Test func lostOrDamagedLocalKeyAllowsRecoveryOnly() async throws {
        for missingKey in [true, false] {
            let env = TestEnvironment()
            let a = try sampleAccount()
            let recovery = VaultCrypto.newKey()
            let backup = try VaultCrypto.seal([a], key: recovery)
            env.storage.data = backup
            env.local = missingKey ? nil : VaultCrypto.newKey()
            let model = env.model()
            await model.unlock(reason: "test")
            #expect(model.needsRecovery && model.isUnlocked)
            #expect(model.errorKey == "error.missingKey")
            #expect(throws: ApplicationError.locked) { try model.add(a) }
            model.prepareBackup()
            #expect(model.backupData == nil)
            await model.sync(restoreOnly: false)
            #expect(model.errorKey == "error.missingKey")
            #expect(env.remote == nil && env.storage.data == backup)
            env.remote = backup; env.cloud = recovery
            await model.sync(restoreOnly: false)
            #expect(env.storage.data == backup)
            try model.importBackup(backup, recovery: RecoveryKey.encode(recovery))
            #expect(!model.needsRecovery && model.vault.accounts == [a])
        }
    }

    @Test func cloudFailuresNeverOverwriteLocalOrCreateMissingCloudKey() async throws {
        let env = TestEnvironment(), sut = TestEnvironment().model()
        await sut.unlock(reason: "test")
        await sut.sync(restoreOnly: true)
        #expect(sut.errorKey == "error.noCloudBackup")
        let model = env.model()
        await model.unlock(reason: "test")
        let a = try sampleAccount()
        try model.add(a)
        let before = env.storage.data
        env.cloudError = true
        await model.sync(restoreOnly: false)
        #expect(model.errorKey == "error.sync" && model.syncKey == "sync.failed")
        env.cloudError = false
        env.remote = try VaultCrypto.seal([a], key: VaultCrypto.newKey())
        await model.sync(restoreOnly: true)
        #expect(env.cloud == nil && model.errorKey == "error.cloudKey")
        env.cloud = VaultCrypto.newKey()
        await model.sync(restoreOnly: false)
        #expect(model.errorKey == "error.cloudDecrypt")
        #expect(env.storage.data == before && model.vault.accounts == [a])
        env.onFetch = { throw ApplicationTestFailure.disk }
        await model.sync(restoreOnly: true)
        #expect(model.errorKey == "error.restoreCloud")
    }

    @Test func actionableCloudErrorsArePreserved() async {
        let env = TestEnvironment()
        let model = env.model()
        await model.unlock(reason: "test")
        let cases: [(ApplicationError, String)] = [
            (.cloudAccount, "error.cloudAccount"), (.cloudNetwork, "error.cloudNetwork"),
            (.cloudQuota, "error.cloudQuota"), (.cloudConfiguration, "error.cloudConfiguration"),
            (.cloudUnavailable, "error.cloudUnavailable"), (.locked, "error.missingKey")
        ]
        for (failure, message) in cases {
            env.onFetch = { throw failure }
            await model.sync(restoreOnly: false)
            #expect(model.errorKey == message)
            #expect(model.syncKey == "sync.failed")
        }
    }

    @Test func editsDuringSyncStayPendingAndKeepNewAccounts() async throws {
        let env = TestEnvironment()
        let sut = env.model()
        await sut.unlock(reason: "test")
        try sut.add(sampleAccount())
        env.onSave = { try sut.add(sampleAccount(name: "during await")) }
        await sut.sync(restoreOnly: false)
        #expect(sut.vault.accounts.count == 2)
        #expect(sut.syncKey == "sync.pending")
        env.onSave = nil
        await sut.sync(restoreOnly: false)
        #expect(sut.syncKey == "sync.complete")
        sut.selectedID = sut.vault.accounts.last?.id
        sut.delete(sut.vault.accounts[0].id)
        #expect(sut.selectedID == sut.vault.accounts.last?.id)
        sut.delete(UUID())
        sut.restoreDeleted(UUID())
        #expect(sut.errorKey == "error.save")
    }

    @Test func lockingDuringCloudWorkDoesNotRepopulateSecrets() async throws {
        for stage in ["fetch", "save", "error"] {
            let env = TestEnvironment(), sut = env.model()
            await sut.unlock(reason: "test")
            try sut.add(sampleAccount())
            if stage == "fetch" {
                env.onFetch = { await sut.sync(restoreOnly: true); await sut.unlock(reason: "busy"); sut.lock() }
            } else {
                env.onSave = { sut.lock(); if stage == "error" { throw ApplicationTestFailure.disk } }
            }
            await sut.sync(restoreOnly: false)
            #expect(!sut.isUnlocked && sut.vault.accounts.isEmpty && !sut.isBusy)
        }
    }

    @Test func cloudCanRestoreOverMissingLocalKeyAndWriteFailureIsReported() async throws {
        let env = TestEnvironment()
        env.cloud = VaultCrypto.newKey()
        let account = try sampleAccount()
        env.remote = try VaultCrypto.seal([account], key: env.cloud!)
        env.storage.data = env.remote // Local ciphertext exists, but its local key was lost.
        let sut = env.model()
        await sut.unlock(reason: "test")
        await sut.sync(restoreOnly: true)
        #expect(!sut.needsRecovery && sut.vault.accounts == [account])
        env.onSave = { throw ApplicationError.conflict }
        await sut.sync(restoreOnly: false)
        #expect(sut.errorKey == "error.cloudConflict")
    }

    @Test func backupEncryptionFailureCanBeRetried() async throws {
        let env = TestEnvironment()
        env.backupFailure = true
        let sut = env.model()
        await sut.unlock(reason: "test")
        try sut.add(sampleAccount())
        sut.prepareBackup()
        #expect(sut.backupData == nil && sut.errorKey == "error.backup")
        env.backupFailure = false
        sut.prepareBackup()
        #expect(sut.backupData != nil)
    }

    @Test func canUnlockAgainWithoutWaitingForOldCloudRequest() async throws {
        let env = TestEnvironment(), sut = env.model()
        await sut.unlock(reason: "first")
        let account = try sampleAccount()
        try sut.add(account)
        env.onSave = {
            sut.lock()
            #expect(!sut.isBusy)
            await sut.unlock(reason: "new session")
            #expect(sut.isUnlocked)
        }
        await sut.sync(restoreOnly: false)
        #expect(sut.vault.accounts == [account])
    }
}

enum ApplicationTestFailure: Error { case disk }
final class TestStorage: VaultStorage {
    var data: Data?
    var fail = false
    func read() throws -> Data? { if fail { throw ApplicationTestFailure.disk }; return data }
    func write(_ data: Data) throws { if fail { throw ApplicationTestFailure.disk }; self.data = data }
}
@MainActor final class TestEnvironment {
    let storage = TestStorage()
    var local: Data?
    var cloud: Data?
    var remote: Data?
    var authenticated = true
    var authError = false
    var cloudError = false
    var backupFailure = false
    var onAuthenticate: (() async -> Void)?
    var onFetch: (() async throws -> Void)?
    var onSave: (() async throws -> Void)?
    func model() -> AppModel {
        AppModel(dependencies: AppDependencies(
            authenticate: { _ in await self.onAuthenticate?(); if self.authError { throw ApplicationTestFailure.disk }; return self.authenticated },
            openStorage: { self.storage },
            readKey: { $0 ? self.cloud : self.local },
            createKey: { sync in let key = VaultCrypto.newKey(); if sync { self.cloud = key } else { self.local = key }; return key },
            fetchCloud: { try await self.onFetch?(); if self.cloudError { throw ApplicationTestFailure.disk }; return CloudSnapshot(data: self.remote, version: self.remote == nil ? nil : "v1") },
            saveCloud: { data, _ in try await self.onSave?(); if self.cloudError { throw ApplicationTestFailure.disk }; self.remote = data },
            backupEncoder: { accounts, key in if self.backupFailure { throw ApplicationTestFailure.disk }; return try VaultCrypto.seal(accounts, key: key) }
        ))
    }
}
func sampleAccount(name: String = "phil") throws -> OTPAccount { try OTPAccount(issuer: "Google", name: name, secret: "JBSWY3DPEHPK3PXP") }
