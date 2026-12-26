import Foundation
import CryptoKit
import CommonCrypto
import Security

/// Password-protected export/import of a complete verified chat key.
/// The package carries the shared pairing transcript and lifecycle metadata,
/// while the destination device's Telegram identity is rebound locally.
final class KeyExportService {
    struct ImportedBackup {
        let material: ScopedKeyMaterial
        let managedKey: ScopedManagedKey
        let pairingRecord: ScopedPairingRecord
    }

    private struct Payload: Codable {
        let version: Int
        let managedKey: ScopedManagedKey
        let pairingRecord: ScopedPairingRecord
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
    private let maximumContainerBytes = 1_048_576

    init(keyAccessService: KeyAccessService) {
        self.keyAccessService = keyAccessService
    }

    func export(
        reference: ScopedChatKeyReference,
        managedKey: ScopedManagedKey,
        pairingRecord: ScopedPairingRecord,
        password: String
    ) throws -> Data {
        guard password.utf8.count >= 12,
              managedKey.reference == reference,
              pairingRecord.chat == reference.chat,
              pairingRecord.keyID == reference.keyID,
              UUID(uuidString: pairingRecord.keyID) == pairingRecord.pairingID,
              pairingRecord.status == .verified,
              managedKey.state.trust == .verified else {
            throw EXTREMEError.invalidConfiguration
        }
        let secretKey = try keyAccessService.decryptionKey(for: reference.chat, keyID: reference.keyID)
        let secret = secretKey.withUnsafeBytes { Data($0) }
        guard secret.count == 32, Self.fingerprint(secret) == managedKey.fingerprint else {
            throw EXTREMEError.keyNotVerified
        }

        let salt = try Self.randomData(count: 16)
        let derived = try Self.deriveKey(password: password, salt: salt, iterations: iterations)
        let payload = Payload(version: 2, managedKey: managedKey, pairingRecord: pairingRecord, secret: secret)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let plaintext = try encoder.encode(payload)
        let sealed = try AES.GCM.seal(
            plaintext,
            using: SymmetricKey(data: derived),
            authenticating: Data("EXTREME-KEY-EXPORT-V2".utf8)
        )
        guard let combined = sealed.combined else {
            throw EXTREMEError.operationUnavailable
        }
        let result = try encoder.encode(Container(
            format: "EXTREMEKEY",
            version: 2,
            salt: salt,
            combinedCiphertext: combined
        ))
        guard result.count <= maximumContainerBytes else {
            throw EXTREMEError.invalidConfiguration
        }
        return result
    }

    func importBackup(
        data: Data,
        password: String,
        destinationChat: TelegramChatIdentity
    ) throws -> ImportedBackup {
        guard password.utf8.count >= 12, !data.isEmpty, data.count <= maximumContainerBytes else {
            throw EXTREMEError.invalidConfiguration
        }
        let container = try JSONDecoder().decode(Container.self, from: data)
        guard container.format == "EXTREMEKEY",
              container.version == 2,
              container.salt.count == 16,
              !container.combinedCiphertext.isEmpty else {
            throw EXTREMEError.unsupportedProtocolVersion
        }
        let derived = try Self.deriveKey(password: password, salt: container.salt, iterations: iterations)
        let sealed = try AES.GCM.SealedBox(combined: container.combinedCiphertext)
        let plaintext: Data
        do {
            plaintext = try AES.GCM.open(
                sealed,
                using: SymmetricKey(data: derived),
                authenticating: Data("EXTREME-KEY-EXPORT-V2".utf8)
            )
        } catch {
            throw EXTREMEError.backupDecryptionFailure
        }

        let payload = try JSONDecoder().decode(Payload.self, from: plaintext)
        let sourceReference = payload.managedKey.reference
        let sourceRecord = payload.pairingRecord
        guard payload.version == 2,
              payload.secret.count == 32,
              sourceReference.keyID == payload.managedKey.state.keyID,
              sourceReference.chat == sourceRecord.chat,
              sourceReference.keyID == sourceRecord.keyID,
              sourceRecord.status == .verified,
              UUID(uuidString: sourceRecord.keyID) == sourceRecord.pairingID,
              payload.managedKey.state.trust == .verified,
              payload.managedKey.state.updatedAt >= payload.managedKey.state.createdAt,
              Self.fingerprint(payload.secret) == payload.managedKey.fingerprint else {
            throw EXTREMEError.backupIntegrityFailure
        }

        let destinationReference = try ScopedChatKeyReference(chat: destinationChat, keyID: sourceReference.keyID)
        let destinationManagedKey = try ScopedManagedKey(
            reference: destinationReference,
            state: payload.managedKey.state,
            fingerprint: payload.managedKey.fingerprint
        )
        var destinationRecord = try ScopedPairingRecord(
            pairingID: sourceRecord.pairingID,
            chat: destinationChat,
            keyID: sourceRecord.keyID,
            localPublicKey: sourceRecord.localPublicKey,
            remotePublicKey: sourceRecord.remotePublicKey,
            fingerprint: sourceRecord.fingerprint,
            status: sourceRecord.status,
            createdAt: sourceRecord.createdAt
        )
        destinationRecord.updatedAt = sourceRecord.updatedAt

        return ImportedBackup(
            material: try ScopedKeyMaterial(reference: destinationReference, secret: payload.secret),
            managedKey: destinationManagedKey,
            pairingRecord: destinationRecord
        )
    }

    private static func fingerprint(_ secret: Data) -> String {
        SHA256.hash(data: secret).map { String(format: "%02X", $0) }.joined()
    }

    private static func randomData(count: Int) throws -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { bytes in
            SecRandomCopyBytes(kSecRandomDefault, bytes.count, bytes.baseAddress!)
        }
        guard status == errSecSuccess else { throw EXTREMEError.operationUnavailable }
        return data
    }

    private static func deriveKey(password: String, salt: Data, iterations: UInt32) throws -> Data {
        let passwordData = Data(password.utf8)
        var derived = Data(count: 32)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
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
                        derived.count
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw EXTREMEError.operationUnavailable }
        return derived
    }
}
