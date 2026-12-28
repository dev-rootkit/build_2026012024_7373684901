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

        try persist(material: material, managedKey: managedKey, record: pairingRecord)
        return managedKey
    }

    /// The caller has already authenticated and rebound the backup.
    func restore(_ backup: KeyExportService.ImportedBackup) throws {
        try persist(material: backup.material, managedKey: backup.managedKey, record: backup.pairingRecord)
    }

    private static let insertionLock = NSLock()

    private func persist(
        material: ScopedKeyMaterial,
        managedKey: ScopedManagedKey,
        record: ScopedPairingRecord
    ) throws {
        Self.insertionLock.lock()
        defer { Self.insertionLock.unlock() }
        guard keyManager.hasPersistentScopedMetadataStore else {
            throw EXTREMEError.persistenceUnavailable
        }
        let reference = material.reference
        guard managedKey.reference == reference,
              record.chat == reference.chat, record.keyID == reference.keyID,
              keyManager.scopedKeys[reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }

        // Each insert rejects collisions independently. A crash can still leave
        // partial state. Never treat a pre-existing item as ours to roll back.
        try keyManager.requireUnusedScopedReference(reference)
        try pairingRecordStore.insert(record)
        do {
            try materialRepository.insert(material)
        } catch {
            do { try pairingRecordStore.rollbackInsertion(record) }
            catch { throw EXTREMEError.persistenceUnavailable }
            throw error
        }

        do {
            try keyManager.addScopedKey(managedKey)
        } catch {
            do {
                // Keep the transcript for recovery if material cleanup fails.
                try materialRepository.delete(for: reference)
                try pairingRecordStore.rollbackInsertion(record)
            } catch {
                throw EXTREMEError.persistenceUnavailable
            }
            throw error
        }
    }
}
