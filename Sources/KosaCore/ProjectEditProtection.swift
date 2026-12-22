import Foundation
import CommonCrypto
import Security

public enum ProjectProtectionError: Error, LocalizedError, Equatable {
    case invalidPassword, invalidRecord, derivationFailed
    public var errorDescription: String? {
        switch self {
        case .invalidPassword: return "Use a password of at least 8 characters and no more than 1024 UTF-8 bytes."
        case .invalidRecord: return "The project protection record is invalid or needs a newer version."
        case .derivationFailed: return "The password could not be processed. Try again."
        }
    }
}

/// An application editing guard, not file encryption. No plaintext password is
/// stored. Password derivation must run outside the UI and conductor queues.
public struct ProjectEditProtection: Codable, Equatable, Sendable {
    public private(set) var version: Int
    public private(set) var iterations: UInt32
    public private(set) var salt: Data
    public private(set) var verifier: Data
    public static let defaultIterations: UInt32 = 600_000

    private init(salt: Data, verifier: Data, iterations: UInt32) {
        version = 1; self.iterations = iterations; self.salt = salt; self.verifier = verifier
    }
    private enum CodingKeys: String, CodingKey { case version, iterations, salt, verifier }
    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        version = try fields.decode(Int.self, forKey: .version)
        iterations = try fields.decode(UInt32.self, forKey: .iterations)
        salt = try fields.decode(Data.self, forKey: .salt)
        verifier = try fields.decode(Data.self, forKey: .verifier)
        guard version == 1, (100_000...2_000_000).contains(iterations), salt.count == 16, verifier.count == 32 else {
            throw ProjectProtectionError.invalidRecord
        }
    }
    public static func make(password: String) throws -> Self {
        guard password.count >= 8, password.utf8.count <= 1024 else { throw ProjectProtectionError.invalidPassword }
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard status == errSecSuccess else { throw ProjectProtectionError.derivationFailed }
        let verifier = try derive(password: password, salt: salt, iterations: defaultIterations)
        return Self(salt: salt, verifier: verifier, iterations: defaultIterations)
    }
    public func verifies(password: String) throws -> Bool {
        guard !password.isEmpty, password.utf8.count <= 1024 else { return false }
        let candidate = try Self.derive(password: password, salt: salt, iterations: iterations)
        var difference: UInt8 = 0
        for (a, b) in zip(candidate, verifier) { difference |= a ^ b }
        return difference == 0
    }
    private static func derive(password: String, salt: Data, iterations: UInt32) throws -> Data {
        var output = Data(count: 32)
        let status = password.withCString { bytes in
            salt.withUnsafeBytes { saltBytes in
                output.withUnsafeMutableBytes { result in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), bytes, password.utf8.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                        result.bindMemory(to: UInt8.self).baseAddress, 32)
                }
            }
        }
        guard status == kCCSuccess else { throw ProjectProtectionError.derivationFailed }
        return output
    }
}
