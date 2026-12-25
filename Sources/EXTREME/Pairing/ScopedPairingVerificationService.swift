import Foundation

/// Confirms the complete pairing fingerprint and advances both local records.
/// The key manager remains the encryption gate: if its durable update fails,
/// the key stays non-encryptable even if the pairing display record was saved.
final class ScopedPairingVerificationService {
    private let keyManager: KeyManager
    private let pairingRecordStore: ScopedPairingRecordStore

    init(
        keyManager: KeyManager,
        pairingRecordStore: ScopedPairingRecordStore
    ) {
        self.keyManager = keyManager
        self.pairingRecordStore = pairingRecordStore
    }

    func verify(
        pairingID: UUID,
        in chat: TelegramChatIdentity,
        enteredFingerprint: String,
        now: Date = Date()
    ) throws {
        guard let record = try pairingRecordStore.loadAll().first(where: {
            $0.pairingID == pairingID
        }), record.chat == chat, record.status == .paired else {
            throw EXTREMEError.keyNotFound
        }

        let normalized = enteredFingerprint
            .filter { !$0.isWhitespace && $0 != ":" }
            .uppercased()
        guard normalized.utf8.count == 32,
              normalized == record.fingerprint.uppercased() else {
            throw EXTREMEError.keyNotVerified
        }

        var verifiedRecord = record
        verifiedRecord.status = .verified
        verifiedRecord.updatedAt = max(now, record.createdAt)
        try pairingRecordStore.save(verifiedRecord)

        // This is the authoritative send gate. It only transitions paired -> verified.
        try keyManager.markScopedVerified(in: chat, keyID: record.keyID)
    }
}
