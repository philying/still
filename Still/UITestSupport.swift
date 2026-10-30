import Foundation
import AuthenticatorCore
import AuthenticatorApplication

extension AppDependencies {
    static var runtime: AppDependencies {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return UITestEnvironment().dependencies }
        #endif
        return .live
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Only compiled in Debug simulator builds. Never accesses real Keychain, disk or cloud.
@MainActor
private final class UITestEnvironment {
    private let storage = UITestStorage()
    private let key = VaultCrypto.newKey()
    private var remote: Data?
    var dependencies: AppDependencies {
        if !ProcessInfo.processInfo.arguments.contains("--empty-vault") {
            let account = try! OTPAccount(issuer: "Google", name: "sample@example.com", secret: "JBSWY3DPEHPK3PXP")
            storage.data = try! VaultCrypto.seal([account], key: key)
        }
        return AppDependencies(authenticate: { _ in true }, openStorage: { self.storage },
                               readKey: { _ in self.key }, createKey: { _ in self.key },
                               fetchCloud: { CloudSnapshot(data: self.remote, version: nil) },
                               saveCloud: { data, _ in self.remote = data })
    }
}
private final class UITestStorage: VaultStorage {
    var data: Data?
    func read() throws -> Data? { data }
    func write(_ data: Data) throws { self.data = data }
}
#endif
