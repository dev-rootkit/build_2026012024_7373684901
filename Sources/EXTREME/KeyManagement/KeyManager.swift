import Foundation

struct ManagedKey: Codable, Equatable {

    let chatID: Int64
    let state: KeyState
    let fingerprint: String
}

final class KeyManager {

    private(set) var keys: [ChatKeyReference: ManagedKey] = [:]

    func addKey(_ key: ManagedKey) throws {
        let reference = try ChatKeyReference(
            chatID: key.chatID,
            keyID: key.state.keyID
        )

        guard keys[reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }

        keys[reference] = key
    }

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
            throw EXTREMEError.keyNotFound
        }

        var state = key.state
        state.lifecycle = .archived
        state.updatedAt = Date()

        key = ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: key.fingerprint
        )

        keys[reference] = key
    }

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

        keys[reference] = key
    }
}
