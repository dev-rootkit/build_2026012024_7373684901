import Foundation

/// Registers one completed pairing across authenticated pairing metadata,
/// scoped key metadata, and device-local Keychain material.
final class ScopedKeyRegistrationService {
    private let keyManager: KeyManager
    private let materialRepository: KeyMaterialRepository
    private let pairingRecordStore: ScopedPairingRecordStore

    init(
        keyManager: KeyManager,
        materialRepository: KeyMaterialRepository,
        pairingRecordStore: ScopedPairingRecordStore
    ) {
        self.keyManager = keyManager
        self.materialRepository = materialRepository
        self.pairingRecordStore = pairingRecordStore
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
        let pairingRecord = try pairing.makeRecord(keyID: keyID, status: .paired)

        guard keyManager.scopedKeys[material.reference] == nil,
              !(try pairingRecordStore.loadAll().contains {
                  $0.pairingID == pairing.result.pairingID
              }) else {
            throw EXTREMEError.invalidConfiguration
        }

        // Persist the authenticated pairing transcript first. If any later
        // operation fails, remove this record and any newly stored key material.
        try pairingRecordStore.save(pairingRecord)
        do {
            try materialRepository.save(material)
        } catch {
            try? pairingRecordStore.delete(pairingID: pairing.result.pairingID)
            throw error
        }

        do {
            try keyManager.addScopedKey(managedKey)
        } catch {
            try? materialRepository.delete(for: material.reference)
            try? pairingRecordStore.delete(pairingID: pairing.result.pairingID)
            throw error
        }

        return managedKey
    }
}
