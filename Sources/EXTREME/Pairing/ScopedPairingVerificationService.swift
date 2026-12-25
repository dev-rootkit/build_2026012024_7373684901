import Foundation

/// Confirms the complete pairing fingerprint and advances both local records.
/// The two stores cannot share a filesystem transaction, so this operation is
/// deliberately retryable and the session factory requires both states verified.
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
        }), record.chat == chat,
           record.status == .paired || record.status == .verified else {
            throw EXTREMEError.keyNotFound
        }

        let normalized = enteredFingerprint
            .filter { !$0.isWhitespace && $0 != ":" }
            .uppercased()
        guard normalized.utf8.count == 32,
              normalized == record.fingerprint.uppercased() else {
            throw EXTREMEError.keyNotVerified
        }

        let reference = try ScopedChatKeyReference(chat: chat, keyID: record.keyID)
        guard let managedKey = keyManager.scopedKeys[reference],
              managedKey.state.lifecycle == .active else {
            throw EXTREMEError.keyNotFound
        }

        // Make the KeyManager send gate authoritative first. If record persistence
        // then fails, retry can safely finish the record without weakening the gate.
        switch managedKey.state.trust {
        case .paired:
            try keyManager.markScopedVerified(in: chat, keyID: record.keyID)
        case .verified:
            break
        default:
            throw EXTREMEError.keyNotVerified
        }

        if record.status != .verified {
            var verifiedRecord = record
            verifiedRecord.status = .verified
            verifiedRecord.updatedAt = max(now, record.createdAt)
            try pairingRecordStore.save(verifiedRecord)
        }
    }
}
