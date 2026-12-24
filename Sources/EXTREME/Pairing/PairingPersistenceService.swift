import Foundation

final class PairingPersistenceService {

    private let recordStore: PairingRecordStore

    init(recordStore: PairingRecordStore) {
        self.recordStore = recordStore
    }

    // MARK: - Save Pairing

    func savePendingPairing(
        result: PairingResult,
        chatID: Int64,
        keyID: String
    ) throws -> PairingRecord {

        let fingerprint = try PairingFingerprint.generate(
            pairingID: result.pairingID,
            publicKeyA: result.localPublicKey,
            publicKeyB: result.remotePublicKey
        )

        let record = try PairingRecord(
            pairingID: result.pairingID,
            chatID: chatID,
            keyID: keyID,
            localPublicKey: result.localPublicKey,
            remotePublicKey: result.remotePublicKey,
            fingerprint: fingerprint,
            status: .pending
        )

        try recordStore.save(record)

        return record
    }

    // MARK: - Load Pairings

    func loadPairings() throws -> [PairingRecord] {
        try recordStore.loadAll()
    }

    // MARK: - Get Pairing

    func pairing(
        with pairingID: UUID
    ) throws -> PairingRecord {

        let records = try recordStore.loadAll()

        guard let record = records.first(
            where: { $0.pairingID == pairingID }
        ) else {
            throw EXTREMEError.keyNotFound
        }

        return record
    }

    // MARK: - Delete Pairing

    func deletePairing(
        with pairingID: UUID
    ) throws {
        try recordStore.delete(pairingID: pairingID)
    }
}
