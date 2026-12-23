import Foundation

struct ManagedKey: Codable, Equatable {

    let state: KeyState
    let fingerprint: String
}

final class KeyManager {

    private(set) var keys: [String: ManagedKey] = [:]

    func addKey(_ key: ManagedKey) throws {
        let id = key.state.keyID

        guard !id.isEmpty,
              keys[id] == nil else {
            throw EXTREMEError.invalidConfiguration
        }

        keys[id] = key
    }

    func key(for id: String) throws -> ManagedKey {
        guard let key = keys[id] else {
            throw EXTREMEError.keyNotFound
        }

        return key
    }

    func canEncrypt(using id: String) -> Bool {
        guard let key = keys[id] else {
            return false
        }

        return key.state.canEncrypt
    }

    func canDecrypt(using id: String) -> Bool {
        guard let key = keys[id] else {
            return false
        }

        return key.state.canDecrypt
    }

    func archiveKey(_ id: String) throws {
        guard var key = keys[id] else {
            throw EXTREMEError.keyNotFound
        }

        guard key.state.lifecycle == .active else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = key.state
        state.lifecycle = .archived
        state.updatedAt = Date()

        key = ManagedKey(
            state: state,
            fingerprint: key.fingerprint
        )

        keys[id] = key
    }

    func revokeKey(_ id: String) throws {
        guard var key = keys[id] else {
            throw EXTREMEError.keyNotFound
        }

        var state = key.state
        state.lifecycle = .revoked
        state.updatedAt = Date()

        key = ManagedKey(
            state: state,
            fingerprint: key.fingerprint
        )

        keys[id] = key
    }
}
