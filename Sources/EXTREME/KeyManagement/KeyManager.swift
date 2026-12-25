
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
}
