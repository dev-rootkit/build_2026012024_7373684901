import Foundation
import CryptoKit

/// Creates key material and metadata under a composite Telegram chat identity.
/// This service does not establish peer trust; newly created keys remain pending.
final class ScopedKeyCreationService {
    private let keyManager: KeyManager
    private let repository: KeyMaterialRepository

    init(keyManager: KeyManager, repository: KeyMaterialRepository) {
        self.keyManager = keyManager
        self.repository = repository
    }

    func createPendingKey(for chat: TelegramChatIdentity) throws -> ScopedManagedKey {
        guard keyManager.hasPersistentScopedMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }

        let keyID = UUID().uuidString.lowercased()
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        let generatedKey = SymmetricKey(size: .bits256)
        let secret = generatedKey.withUnsafeBytes { Data($0) }
        let material = try ScopedKeyMaterial(reference: reference, secret: secret)

        let fingerprint = SHA256.hash(data: secret)
            .map { String(format: "%02X", $0) }
            .joined()

        let now = Date()
        let state = KeyState(
            keyID: keyID,
            lifecycle: .active,
            trust: .pending,
            createdAt: now,
            updatedAt: now
        )
        let managedKey = try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: fingerprint
        )

        try repository.insert(material)
        do {
            try keyManager.addScopedKey(managedKey)
        } catch {
            do { try repository.delete(for: reference) }
            catch { throw EXTREMEError.persistenceUnavailable }
            throw error
        }

        return managedKey
    }
}
