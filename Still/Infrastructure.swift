import Foundation
import Security
import CloudKit
import LocalAuthentication
import AuthenticatorCore
import AuthenticatorApplication

enum PlatformFailure: Error { case keychain(OSStatus), inconsistentCloud }

struct KeyStore {
    private let service = "design.still.authenticator.v1"

    func read(synchronized: Bool) throws -> Data? {
        var query = attributes(synchronized: synchronized)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw PlatformFailure.keychain(status) }
        guard data.count == 32 else { throw AuthenticatorError.invalidKey }
        return data
    }

    /// Adds only; never replaces a key which may protect existing data.
    func create(synchronized: Bool) throws -> Data {
        if let existing = try read(synchronized: synchronized) { return existing }
        let key = VaultCrypto.newKey()
        var query = attributes(synchronized: synchronized)
        query[kSecValueData as String] = key
        query[kSecAttrAccessible as String] = synchronized ? kSecAttrAccessibleWhenUnlocked : kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem, let existing = try read(synchronized: synchronized) { return existing }
        guard status == errSecSuccess else { throw PlatformFailure.keychain(status) }
        return key
    }

    private func attributes(synchronized: Bool) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: synchronized ? "cloud-root" : "local-root",
         kSecAttrSynchronizable as String: synchronized]
    }
}

enum TrialClock {
    static func firstUse() throws -> Date {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return ProcessInfo.processInfo.arguments.contains("--expired-trial") ? .distantPast : testStart
        }
        #endif
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "design.still.authenticator.membership",
            kSecAttrAccount as String: "first-use",
            kSecAttrSynchronizable as String: true
        ]
        var query = identity
        query[kSecReturnData as String] = true
        func read() throws -> Date? {
            var item: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &item)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = item as? Data else { throw PlatformFailure.keychain(status) }
            return try JSONDecoder().decode(Date.self, from: data)
        }
        if let existing = try read() { return existing }
        let start = Date()
        var entry = identity
        entry[kSecValueData as String] = try JSONEncoder().encode(start)
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(entry as CFDictionary, nil)
        if status == errSecDuplicateItem, let existing = try read() { return existing }
        guard status == errSecSuccess else { throw PlatformFailure.keychain(status) }
        return start
    }

    #if DEBUG && targetEnvironment(simulator)
    private static let testStart = Date()
    #endif
}

struct DiskVaultStorage: VaultStorage {
    let url: URL
    static func application() throws -> DiskVaultStorage {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("STILL", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var resource = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try resource.setResourceValues(values)
        return DiskVaultStorage(url: directory.appendingPathComponent("vault.still"))
    }
    func read() throws -> Data? { FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil }
    func write(_ data: Data) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}

/// One encrypted snapshot with compare-and-swap writes. Conflicts never silently overwrite.
actor CloudVault {
    private lazy var container = CKContainer(identifier: "iCloud.design.still.authenticator")
    private let recordID = CKRecord.ID(recordName: "vault-v1")

    func snapshot() async throws -> CloudSnapshot {
        switch try await container.accountStatus() {
        case .available: break
        case .noAccount, .restricted: throw ApplicationError.cloudAccount
        default: throw ApplicationError.cloudUnavailable
        }
        do {
            let record = try await container.privateCloudDatabase.record(for: recordID)
            guard let data = record["payload"] as? Data else { throw PlatformFailure.inconsistentCloud }
            return CloudSnapshot(data: data, version: record.recordChangeTag)
        } catch let error as CKError where error.code == .unknownItem { return CloudSnapshot(data: nil, version: nil) }
    }

    func save(_ data: Data, version: String?) async throws {
        let record: CKRecord
        if let version {
            record = try await container.privateCloudDatabase.record(for: recordID)
            guard record.recordChangeTag == version else { throw ApplicationError.conflict }
        } else { record = CKRecord(recordType: "EncryptedVault", recordID: recordID) }
        record["payload"] = data
        let result = try await container.privateCloudDatabase.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let saved = result.saveResults[recordID] else { throw PlatformFailure.inconsistentCloud }
        _ = try saved.get()
    }
}

private extension CKError {
    var syncFailure: ApplicationError {
        switch code {
        case .notAuthenticated, .managedAccountRestricted: return .cloudAccount
        case .networkFailure, .networkUnavailable: return .cloudNetwork
        case .quotaExceeded: return .cloudQuota
        case .serverRecordChanged, .unknownItem: return .conflict
        case .badContainer, .missingEntitlement, .badDatabase, .invalidArguments, .serverRejectedRequest:
            return .cloudConfiguration
        case .partialFailure:
            let failures = partialErrorsByItemID?.values.compactMap { $0 as? CKError }
            return failures?.first { $0.code != .batchRequestFailed }?.syncFailure ?? .cloudUnavailable
        default: return .cloudUnavailable
        }
    }
}

extension AppDependencies {
    static var live: AppDependencies {
        let keys = KeyStore(), cloud = CloudVault()
        return AppDependencies(
            authenticate: { try await DeviceAuthentication.unlock(reason: $0) },
            openStorage: { try DiskVaultStorage.application() },
            readKey: { try keys.read(synchronized: $0) },
            createKey: { try keys.create(synchronized: $0) },
            fetchCloud: {
                do { return try await cloud.snapshot() }
                catch let error as CKError { throw error.syncFailure }
            },
            saveCloud: { data, version in
                do { try await cloud.save(data, version: version) }
                catch let error as CKError { throw error.syncFailure }
            }
        )
    }
}

enum DeviceAuthentication {
    static func unlock(reason: String) async throws -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            throw error ?? LAError(.passcodeNotSet)
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }
}
