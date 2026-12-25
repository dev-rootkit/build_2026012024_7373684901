import Foundation
import CryptoKit

/// Central gate that requires both trusted metadata and locally available key material.
final class KeyAccessService {
    private let keyManager: KeyManager
    private let materialRepository: KeyMaterialRepository

    init(
        keyManager: KeyManager,
        materialRepository: KeyMaterialRepository
    ) {
        self.keyManager = keyManager
        self.materialRepository = materialRepository
    }

    func encryptionKey(
        for chatID: Int64,
        keyID: String
    ) throws -> SymmetricKey {
        guard keyManager.hasPersistentMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard keyManager.canEncrypt(in: chatID, using: keyID) else {
            throw EXTREMEError.keyNotVerified
        }

        let reference = try ChatKeyReference(chatID: chatID, keyID: keyID)
        return try materialRepository.load(for: reference)
    }

    func decryptionKey(
        for chatID: Int64,
        keyID: String
    ) throws -> SymmetricKey {
        guard keyManager.hasPersistentMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard keyManager.canDecrypt(in: chatID, using: keyID) else {
            throw EXTREMEError.keyRevoked
        }

        let reference = try ChatKeyReference(chatID: chatID, keyID: keyID)
        return try materialRepository.load(for: reference)
    }

    // MARK: - Composite-identity v2 access

    func encryptionKey(
        for chat: TelegramChatIdentity,
        keyID: String
    ) throws -> SymmetricKey {
        guard keyManager.hasPersistentScopedMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard keyManager.canEncrypt(in: chat, using: keyID) else {
            throw EXTREMEError.keyNotVerified
        }
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        guard let managedKey = keyManager.scopedKeys[reference] else {
            throw EXTREMEError.keyNotFound
        }
        let key = try materialRepository.load(for: reference)
        try validate(key, against: managedKey)
        return key
    }

    func decryptionKey(
        for chat: TelegramChatIdentity,
        keyID: String
    ) throws -> SymmetricKey {
        guard keyManager.hasPersistentScopedMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard keyManager.canDecrypt(in: chat, using: keyID) else {
            throw EXTREMEError.keyRevoked
        }
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        guard let managedKey = keyManager.scopedKeys[reference] else {
            throw EXTREMEError.keyNotFound
        }
        let key = try materialRepository.load(for: reference)
        try validate(key, against: managedKey)
        return key
    }

    /// Revalidate the loaded secret on every access, not only when a session opens.
    /// This also catches a Keychain item being replaced after session creation.
    private func validate(_ key: SymmetricKey, against managedKey: ScopedManagedKey) throws {
        let secret = key.withUnsafeBytes { Data($0) }
        let fingerprint = SHA256.hash(data: secret)
            .map { String(format: "%02X", $0) }
            .joined()
        guard fingerprint == managedKey.fingerprint else {
            throw EXTREMEError.keyNotVerified
        }
    }
}
