import Foundation
import CryptoKit
import CommonCrypto
import Security

/// Password-protected export for one chat key. The exported file contains
/// authenticated metadata and AES-GCM ciphertext; raw key bytes never appear
/// outside the encrypted container.
final class KeyExportService {
    private struct Payload: Codable {
        let version: Int
        let keyID: String
        let fingerprint: String
        let createdAt: Date
        let secret: Data
    }

    private struct Container: Codable {
        let format: String
        let version: Int
        let salt: Data
        let combinedCiphertext: Data
    }

    private let keyAccessService: KeyAccessService
    private let iterations: UInt32 = 600_000
    private let derivedKeyByteCount = 32

    init(keyAccessService: KeyAccessService) {
        self.keyAccessService = keyAccessService
    }

    func export(
        reference: ScopedChatKeyReference,
        fingerprint: String,
        createdAt: Date,
        password: String
    ) throws -> Data {
        guard password.utf8.count >= 12 else {
            throw EXTREMEError.invalidConfiguration
        }

        let secretKey = try keyAccessService.decryptionKey(for: reference.chat, keyID: reference.keyID)
        let secret = secretKey.withUnsafeBytes { Data($0) }
        guard secret.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        var salt = Data(count: 16)
        let randomStatus = salt.withUnsafeMutableBytes { bytes in
            SecRandomCopyBytes(kSecRandomDefault, bytes.count, bytes.baseAddress!)
        }
        guard randomStatus == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }

        let passwordData = Data(password.utf8)
        var derived = Data(count: derivedKeyByteCount)
        let outputByteCount = derivedKeyByteCount
        let derivationStatus = derived.withUnsafeMutableBytes { derivedBytes in
            passwordData.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress!,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress!,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        iterations,
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress!,
                        outputByteCount
                    )
                }
            }
        }
        guard derivationStatus == kCCSuccess else {
            throw EXTREMEError.operationUnavailable
        }

        let payload = Payload(
            version: 1,
            keyID: reference.keyID,
            fingerprint: fingerprint,
            createdAt: createdAt,
            secret: secret
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let plaintext = try encoder.encode(payload)
        let wrappingKey = SymmetricKey(data: derived)
        let aad = Data("EXTREME-KEY-EXPORT-V1".utf8)
        let sealed = try AES.GCM.seal(plaintext, using: wrappingKey, authenticating: aad)
        guard let combined = sealed.combined else {
            throw EXTREMEError.operationUnavailable
        }

        let container = Container(
            format: "EXTREMEKEY",
            version: 1,
            salt: salt,
            combinedCiphertext: combined
        )
        return try encoder.encode(container)
    }
}
