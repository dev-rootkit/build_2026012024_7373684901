import Foundation

/// Registers a completed pairing as a locally stored, paired-but-unverified key.
/// Key material is saved first; metadata registration failure rolls it back.
final class ScopedKeyRegistrationService {
    private let keyManager: KeyManager
    private let materialRepository: KeyMaterialRepository

    init(
        keyManager: KeyManager,
        materialRepository: KeyMaterialRepository
    ) {
        self.keyManager = keyManager
        self.materialRepository = materialRepository
    }

    @discardableResult
    func register(
        _ pairing: ScopedPairingResult,
        keyID: String,
        now: Date = Date()
    ) throws -> ScopedManagedKey {
        guard keyManager.hasPersistentScopedMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }

        let material = try pairing.makeKeyMaterial(keyID: keyID)
        let managedKey = try pairing.makeManagedKey(keyID: keyID, now: now)

        guard keyManager.scopedKeys[material.reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }

        try materialRepository.save(material)
        do {
            try keyManager.addScopedKey(managedKey)
        } catch {
            try? materialRepository.delete(for: material.reference)
            throw error
        }

        return managedKey
    }
}
