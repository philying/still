import Foundation
import CryptoKit

public enum AuthenticatorError: Error, Equatable, Sendable {
    case invalidSecret, invalidURI, invalidParameters, invalidTime, invalidKey
    case unsupportedVersion, duplicateAccount, accountNotFound
}

public enum OTPAlgorithm: String, Codable, CaseIterable, Sendable {
    case sha1 = "SHA1", sha256 = "SHA256", sha512 = "SHA512"
}

public struct OTPAccount: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let issuer: String
    public let name: String
    public let secret: String
    public let algorithm: OTPAlgorithm
    public let digits: Int
    public let period: Int
    public var modifiedAt: Date
    public var deletedAt: Date?

    public init(id: UUID = UUID(), issuer: String, name: String, secret: String,
                algorithm: OTPAlgorithm = .sha1, digits: Int = 6, period: Int = 30,
                modifiedAt: Date = .now) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, [6, 8].contains(digits), (1...300).contains(period) else {
            throw AuthenticatorError.invalidParameters
        }
        self.id = id
        self.issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = name
        self.secret = Base32.encode(try Base32.decode(secret))
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
        self.modifiedAt = modifiedAt
    }

    public var displayName: String { issuer.isEmpty ? name : issuer }

    /// Decoding untrusted backups must enforce the same invariants as account creation.
    public func validated() throws -> OTPAccount {
        var copy = try OTPAccount(id: id, issuer: issuer, name: name, secret: secret,
                                 algorithm: algorithm, digits: digits, period: period, modifiedAt: modifiedAt)
        copy.deletedAt = deletedAt
        return copy
    }
}

public enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".utf8)

    public static func encode(_ data: Data) -> String {
        var buffer = 0, bits = 0
        var result: [UInt8] = []
        for byte in data {
            buffer = (buffer << 8 | Int(byte)) & 0xffff
            bits += 8
            while bits >= 5 {
                bits -= 5
                result.append(alphabet[(buffer >> bits) & 31])
            }
        }
        if bits > 0 { result.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return String(decoding: result, as: UTF8.self)
    }

    public static func decode(_ input: String) throws -> Data {
        let clean = input.uppercased().filter { !$0.isWhitespace }
        let raw = String(clean.prefix { $0 != "=" })
        let padding = clean.count - raw.count
        guard !raw.isEmpty, [0, 2, 4, 5, 7].contains(raw.count % 8),
              padding == 0 || (padding == (8 - raw.count % 8) % 8 && clean.dropFirst(raw.count).allSatisfy { $0 == "=" }) else {
            throw AuthenticatorError.invalidSecret
        }
        var buffer = 0, bits = 0
        var result = Data()
        for byte in raw.utf8 {
            guard let value = alphabet.firstIndex(of: byte) else { throw AuthenticatorError.invalidSecret }
            buffer = (buffer << 5 | value) & 0xffff
            bits += 5
            if bits >= 8 {
                bits -= 8
                result.append(UInt8((buffer >> bits) & 255))
            }
        }
        guard buffer & ((1 << bits) - 1) == 0 else { throw AuthenticatorError.invalidSecret }
        return result
    }
}

public enum TOTP {
    public static func code(for account: OTPAccount, at time: TimeInterval) throws -> String {
        let counter = try counter(account, time)
        var value = counter.bigEndian
        let message = withUnsafeBytes(of: &value) { Data($0) }
        let key = SymmetricKey(data: try Base32.decode(account.secret))
        let digest: [UInt8]
        switch account.algorithm {
        case .sha1: digest = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: digest = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: digest = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        let offset = Int(digest[digest.count - 1] & 15)
        let binary = digest[offset..<offset + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } & 0x7fffffff
        let divisor: UInt32 = account.digits == 8 ? 100_000_000 : 1_000_000
        return String(format: "%0*u", account.digits, binary % divisor)
    }

    public static func remaining(for account: OTPAccount, at time: TimeInterval) throws -> Int {
        _ = try counter(account, time)
        return account.period - Int(time.truncatingRemainder(dividingBy: Double(account.period)))
    }

    private static func counter(_ account: OTPAccount, _ time: TimeInterval) throws -> UInt64 {
        guard time.isFinite, time >= 0, time / Double(account.period) < 18_446_744_073_709_551_616 else {
            throw AuthenticatorError.invalidTime
        }
        return UInt64(time / Double(account.period))
    }
}

public enum OTPURI {
    public static func parse(_ value: String) throws -> OTPAccount {
        guard let url = URLComponents(string: value), url.scheme?.lowercased() == "otpauth",
              url.host?.lowercased() == "totp", url.user == nil, url.port == nil, url.fragment == nil else {
            throw AuthenticatorError.invalidURI
        }
        var query: [String: String] = [:]
        for item in url.queryItems ?? [] {
            guard query[item.name] == nil, let value = item.value else { throw AuthenticatorError.invalidURI }
            query[item.name] = value
        }
        guard let secret = query["secret"] else { throw AuthenticatorError.invalidURI }
        let label = String(url.path.dropFirst())
        let parts = label.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let issuer = parts.count == 2 ? String(parts[0]) : ""
        let name = parts.count == 2 ? String(parts[1]) : label
        if let specified = query["issuer"], !issuer.isEmpty, specified != issuer { throw AuthenticatorError.invalidURI }
        guard let algorithm = OTPAlgorithm(rawValue: (query["algorithm"] ?? "SHA1").uppercased()),
              let digits = Int(query["digits"] ?? "6"), let period = Int(query["period"] ?? "30") else {
            throw AuthenticatorError.invalidParameters
        }
        return try OTPAccount(issuer: query["issuer"] ?? issuer, name: name, secret: secret,
                              algorithm: algorithm, digits: digits, period: period)
    }
}
