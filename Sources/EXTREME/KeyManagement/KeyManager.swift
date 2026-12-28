
import Foundation

struct ManagedKey: Codable, Equatable {

    let chatID: Int64
    let state: KeyState
    let fingerprint: String
}

final class KeyManager {

    private(set) var keys: [ChatKeyReference: ManagedKey] = [:]
    private var metadataRepository: KeyMetadataRepository?

    var hasPersistentMetadataStore: Bool {
        metadataRepository != nil
    }

    /// Loads authenticated metadata and enables persistence for subsequent changes.
    func restore(from repository: KeyMetadataRepository) throws {
        let restoredKeys = try repository.loadAll()
        var restored: [ChatKeyReference: ManagedKey] = [:]
        for key in restoredKeys {
            let reference = try ChatKeyReference(
                chatID: key.chatID,
                keyID: key.state.keyID
            )
            guard restored[reference] == nil else {
                throw EXTREMEError.invalidConfiguration
            }
            restored[reference] = key
        }
        self.keys = restored
        self.metadataRepository = repository
    }

    private func persist(_ key: ManagedKey) throws {
        try metadataRepository?.save(key)
    }

    // MARK: - Add Key

    func addKey(_ key: ManagedKey) throws {

        let reference = try ChatKeyReference(
            chatID: key.chatID,
            keyID: key.state.keyID
        )

        guard keys[reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }

        try persist(key)
        keys[reference] = key
    }

    // MARK: - Get Key

    func key(
        for chatID: Int64,
        keyID: String
    ) throws -> ManagedKey {

        let reference = try ChatKeyReference(
            chatID: chatID,
            keyID: keyID
        )

        guard let key = keys[reference] else {
            throw EXTREMEError.keyNotFound
        }

        return key
    }

    // MARK: - Permissions

    func canEncrypt(
        in chatID: Int64,
        using keyID: String
    ) -> Bool {

        guard let key = try? key(
            for: chatID,
            keyID: keyID
        ) else {
            return false
        }

        return key.state.canEncrypt
    }

    func canDecrypt(
        in chatID: Int64,
        using keyID: String
    ) -> Bool {

        guard let key = try? key(
            for: chatID,
            keyID: keyID
        ) else {
            return false
        }

        return key.state.canDecrypt
    }

    // MARK: - Pairing

    func markPaired(
        in chatID: Int64,
        keyID: String
    ) throws {

        try updateTrustState(
            in: chatID,
            keyID: keyID,
            expected: .pending,
            newState: .paired
        )
    }

    // MARK: - Verification

    func markVerified(
        in chatID: Int64,
        keyID: String
    ) throws {

        try updateTrustState(
            in: chatID,
            keyID: keyID,
            expected: .paired,
            newState: .verified
        )
    }

    // MARK: - Trust State Update

    private func updateTrustState(
        in chatID: Int64,
        keyID: String,
        expected: KeyTrustState,
        newState: KeyTrustState
    ) throws {

        let reference = try ChatKeyReference(
            chatID: chatID,
            keyID: keyID
        )

        guard var key = keys[reference],
              key.state.lifecycle == .active,
              key.state.trust == expected else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = key.state

        state.trust = newState
        state.updatedAt = Date()

        key = ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: key.fingerprint
        )

        try persist(key)
        keys[reference] = key
    }

    // MARK: - Archive Key

    func archiveKey(
        in chatID: Int64,
        keyID: String
    ) throws {

        let reference = try ChatKeyReference(
            chatID: chatID,
            keyID: keyID
        )

        guard var key = keys[reference],
              key.state.lifecycle == .active else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = key.state

        state.lifecycle = .archived
        state.updatedAt = Date()

        key = ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: key.fingerprint
        )

        try persist(key)
        keys[reference] = key
    }

    // MARK: - Revoke Key

    func revokeKey(
        in chatID: Int64,
        keyID: String
    ) throws {

        let reference = try ChatKeyReference(
            chatID: chatID,
            keyID: keyID
        )

        guard var key = keys[reference] else {
            throw EXTREMEError.keyNotFound
        }

        var state = key.state

        state.lifecycle = .revoked
        state.updatedAt = Date()

        key = ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: key.fingerprint
        )

        try persist(key)
        keys[reference] = key
    }

    // MARK: - Composite-identity v2 keys

    private(set) var scopedKeys: [ScopedChatKeyReference: ScopedManagedKey] = [:]
    private var scopedMetadataRepository: ScopedKeyMetadataRepository?

    var hasPersistentScopedMetadataStore: Bool {
        scopedMetadataRepository != nil
    }

    /// Restores only schema-v2 records. Legacy numeric chat IDs are never inferred.
    func restoreScoped(from repository: ScopedKeyMetadataRepository) throws {
        let restoredKeys = try repository.loadAll()
        var restored: [ScopedChatKeyReference: ScopedManagedKey] = [:]
        for key in restoredKeys {
            guard restored[key.reference] == nil else {
                throw EXTREMEError.invalidConfiguration
            }
            restored[key.reference] = key
        }
        scopedKeys = restored
        scopedMetadataRepository = repository
    }

    func requireUnusedScopedReference(_ reference: ScopedChatKeyReference) throws {
        guard let repository = scopedMetadataRepository else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard scopedKeys[reference] == nil,
              !(try repository.loadAll().contains { $0.reference == reference }) else {
            throw EXTREMEError.persistenceUnavailable
        }
    }

    func addScopedKey(_ key: ScopedManagedKey) throws {
        guard let repository = scopedMetadataRepository else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard scopedKeys[key.reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }
        try repository.insert(key)
        scopedKeys[key.reference] = key
    }

    func scopedKey(for chat: TelegramChatIdentity, keyID: String) throws -> ScopedManagedKey {
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        guard let key = scopedKeys[reference] else {
            throw EXTREMEError.keyNotFound
        }
        return key
    }

    func canEncrypt(in chat: TelegramChatIdentity, using keyID: String) -> Bool {
        (try? scopedKey(for: chat, keyID: keyID).state.canEncrypt) ?? false
    }

    func canDecrypt(in chat: TelegramChatIdentity, using keyID: String) -> Bool {
        (try? scopedKey(for: chat, keyID: keyID).state.canDecrypt) ?? false
    }

    func markScopedPaired(in chat: TelegramChatIdentity, keyID: String) throws {
        try updateScopedTrust(in: chat, keyID: keyID, expected: .pending, newState: .paired)
    }

    func markScopedVerified(in chat: TelegramChatIdentity, keyID: String) throws {
        try updateScopedTrust(in: chat, keyID: keyID, expected: .paired, newState: .verified)
    }

    private func updateScopedTrust(
        in chat: TelegramChatIdentity,
        keyID: String,
        expected: KeyTrustState,
        newState: KeyTrustState
    ) throws {
        guard let repository = scopedMetadataRepository else {
            throw EXTREMEError.persistenceUnavailable
        }
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        guard let existing = scopedKeys[reference],
              existing.state.lifecycle == .active,
              existing.state.trust == expected else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = existing.state
        state.trust = newState
        state.updatedAt = Date()
        let updated = try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: existing.fingerprint
        )
        try repository.replace(existing, with: updated)
        scopedKeys[reference] = updated
    }

    func archiveScopedKey(in chat: TelegramChatIdentity, keyID: String) throws {
        try updateScopedLifecycle(in: chat, keyID: keyID, newState: .archived)
    }

    func revokeScopedKey(in chat: TelegramChatIdentity, keyID: String) throws {
        try updateScopedLifecycle(in: chat, keyID: keyID, newState: .revoked)
    }

    private func updateScopedLifecycle(
        in chat: TelegramChatIdentity,
        keyID: String,
        newState: KeyLifecycleState
    ) throws {
        guard let repository = scopedMetadataRepository else {
            throw EXTREMEError.persistenceUnavailable
        }
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        guard let existing = scopedKeys[reference] else {
            throw EXTREMEError.keyNotFound
        }
        guard existing.state.lifecycle == .active else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = existing.state
        state.lifecycle = newState
        state.updatedAt = Date()
        let updated = try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: existing.fingerprint
        )
        try repository.replace(existing, with: updated)
        scopedKeys[reference] = updated
    }

    /// Permanently removes one scoped key record after its Keychain material has
    /// already been deleted by the owning client. Metadata persistence happens
    /// before the in-memory index changes.
    func removeScopedKey(_ reference: ScopedChatKeyReference) throws {
        guard let repository = scopedMetadataRepository else {
            throw EXTREMEError.persistenceUnavailable
        }
        guard scopedKeys[reference] != nil else {
            throw EXTREMEError.keyNotFound
        }
        try repository.delete(reference: reference)
        scopedKeys.removeValue(forKey: reference)
    }
}
