import Foundation

/// A validated handle that binds a local Telegram chat to one verified pairing.
/// Callers cannot supply an arbitrary conversation UUID or key identifier.
final class ScopedConversationSession {
    let chat: TelegramChatIdentity
    let conversationID: UUID
    let keyID: String

    private init(chat: TelegramChatIdentity, conversationID: UUID, keyID: String) {
        self.chat = chat
        self.conversationID = conversationID
        self.keyID = keyID
    }

    /// Opens a session only when the authenticated pairing record, scoped key
    /// metadata, and local Keychain secret agree and the pairing is verified.
    static func open(
        pairingID: UUID,
        in chat: TelegramChatIdentity,
        pairingRecordStore: ScopedPairingRecordStore,
        keyManager: KeyManager,
        materialRepository: KeyMaterialRepository
    ) throws -> ScopedConversationSession {
        guard let record = try pairingRecordStore.loadAll().first(where: {
            $0.pairingID == pairingID
        }), record.chat == chat,
           record.status == .verified else {
            throw EXTREMEError.keyNotVerified
        }

        guard let managedKey = keyManager.scopedKeys[
            try ScopedChatKeyReference(chat: chat, keyID: record.keyID)
        ], managedKey.state.trust == .verified,
           managedKey.state.lifecycle != .revoked else {
            throw EXTREMEError.keyNotVerified
        }

        // Confirm that the device still has the matching 256-bit secret.
        _ = try materialRepository.load(for: managedKey.reference)

        return ScopedConversationSession(
            chat: chat,
            conversationID: record.pairingID,
            keyID: record.keyID
        )
    }
}
