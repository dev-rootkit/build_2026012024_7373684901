import Foundation
import CryptoKit

final class KeyCreationService {

    private let keyManager: KeyManager
    private let repository: KeyMaterialRepository

    init(
        keyManager: KeyManager,
        repository: KeyMaterialRepository
    ) {
        self.keyManager = keyManager
        self.repository = repository
    }

    func createPendingKey(
        for chatID: Int64
    ) throws -> ManagedKey {

        guard keyManager.hasPersistentMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }

        let keyID = KeyGenerator.generateKeyID()

        let reference = try ChatKeyReference(
            chatID: chatID,
            keyID: keyID
        )

        let material = try KeyGenerator.generateKeyMaterial(
            for: reference
        )

        let fingerprint = Self.makeFingerprint(
            from: material.secret
        )

        let now = Date()

        let state = KeyState(
            keyID: keyID,
            lifecycle: .active,
            trust: .pending,
            createdAt: now,
            updatedAt: now
        )

        let managedKey = ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: fingerprint
        )

        try repository.save(material)
        do {
            try keyManager.addKey(managedKey)
        } catch {
            try? repository.delete(for: reference)
            throw error
        }

        return managedKey
    }

    private static func makeFingerprint(
        from secret: Data
    ) -> String {

        let digest = SHA256.hash(data: secret)

        return digest
            .map { String(format: "%02X", $0) }
            .joined()
    }
}
