import Foundation
import Testing
@testable import AuthenticatorCore

struct OTPTests {
    @Test func base32RFCVectorsAndCanonicalization() throws {
        for (plain, encoded) in [("", ""), ("f", "MY"), ("fo", "MZXQ"), ("foo", "MZXW6"), ("foob", "MZXW6YQ"), ("fooba", "MZXW6YTB"), ("foobar", "MZXW6YTBOI")] {
            #expect(Base32.encode(Data(plain.utf8)) == encoded)
            if !plain.isEmpty { #expect(try Base32.decode(encoded) == Data(plain.utf8)) }
        }
        #expect(try Base32.decode(" mY====== \n") == Data("f".utf8))
        for input in ["", "A", "ABC", "AAAAAA", "M1", "MZ", "M=Y", "MY=", "MY=======", "========", "MZXW6YTB========", "你好"] {
            #expect(throws: AuthenticatorError.invalidSecret) { try Base32.decode(input) }
        }
    }

    @Test func rfc6238AllAlgorithms() throws {
        let times: [TimeInterval] = [59, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000]
        let vectors: [(OTPAlgorithm, String, [String])] = [
            (.sha1, "12345678901234567890", ["94287082", "07081804", "14050471", "89005924", "69279037", "65353130"]),
            (.sha256, "12345678901234567890123456789012", ["46119246", "68084774", "67062674", "91819424", "90698825", "77737706"]),
            (.sha512, "1234567890123456789012345678901234567890123456789012345678901234", ["90693936", "25091201", "99943326", "93441116", "38618901", "47863826"])
        ]
        for (algorithm, secret, codes) in vectors {
            let account = try OTPAccount(issuer: "RFC", name: "test", secret: Base32.encode(Data(secret.utf8)), algorithm: algorithm, digits: 8)
            for (time, expected) in zip(times, codes) { #expect(try TOTP.code(for: account, at: time) == expected) }
        }
        let account = try sample()
        #expect(try TOTP.code(for: account, at: 59) == "287082")
        #expect(try TOTP.remaining(for: account, at: 60) == 30)
        #expect(try TOTP.remaining(for: account, at: 59.1) == 1)
        for time in [-1.0, .nan, .infinity, 1e30] {
            #expect(throws: AuthenticatorError.invalidTime) { try TOTP.code(for: account, at: time) }
            #expect(throws: AuthenticatorError.invalidTime) { try TOTP.remaining(for: account, at: time) }
        }
    }

    @Test func accountValidation() throws {
        let a = try OTPAccount(issuer: " Google ", name: " phil ", secret: "my======")
        #expect(a.issuer == "Google")
        #expect(a.name == "phil")
        #expect(a.secret == "MY")
        #expect(a.displayName == "Google")
        #expect(try OTPAccount(issuer: "", name: "phil", secret: "MY").displayName == "phil")
        for digits in [0, 5, 7, 9] { #expect(throws: AuthenticatorError.invalidParameters) { try OTPAccount(issuer: "", name: "x", secret: "MY", digits: digits) } }
        for period in [0, -1, 301] { #expect(throws: AuthenticatorError.invalidParameters) { try OTPAccount(issuer: "", name: "x", secret: "MY", period: period) } }
        #expect(throws: AuthenticatorError.invalidParameters) { try OTPAccount(issuer: "", name: " ", secret: "MY") }
        #expect(OTPAlgorithm.allCases.count == 3)
    }

    @Test func uriParsing() throws {
        let a = try OTPURI.parse("otpauth://totp/Google:phil%40gmail.com?secret=MY======&issuer=Google&algorithm=SHA256&digits=8&period=60")
        #expect(a.issuer == "Google" && a.name == "phil@gmail.com")
        #expect(a.algorithm == .sha256 && a.digits == 8 && a.period == 60)
        let defaults = try OTPURI.parse("otpauth://totp/me?secret=MY")
        #expect(defaults.issuer.isEmpty && defaults.algorithm == .sha1 && defaults.digits == 6 && defaults.period == 30)
        #expect(try OTPURI.parse("otpauth://totp/A:B?secret=MY").issuer == "A")
        #expect(try OTPURI.parse("otpauth://totp/me?secret=MY&issuer=Work").issuer == "Work")
        for uri in ["bad", "https://totp/me?secret=MY", "otpauth://hotp/me?secret=MY", "otpauth://totp/?secret=MY", "otpauth://totp/me", "otpauth://totp/me?secret", "otpauth://totp/me?secret=MY&secret=MY", "otpauth://totp/me?secret=MY&algorithm=MD5", "otpauth://totp/me?secret=MY&digits=x", "otpauth://totp/me?secret=MY&period=x", "otpauth://totp/A:B?secret=MY&issuer=C", "otpauth://totp/me?secret=MY#fragment", "otpauth://user@totp/me?secret=MY"] {
            #expect(throws: (any Error).self) { try OTPURI.parse(uri) }
        }
    }
}

func sample(id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: String = "phil", modifiedAt: Date = Date(timeIntervalSince1970: 100)) throws -> OTPAccount {
    try OTPAccount(id: id, issuer: "Google", name: name, secret: Base32.encode(Data("12345678901234567890".utf8)), modifiedAt: modifiedAt)
}
