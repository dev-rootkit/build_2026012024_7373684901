import Foundation

/// Lifecycle manager for keys bound to composite Telegram chat identities.
/// Kept separate from the legacy numeric-chat manager until every consumer migrates.
final class ScopedKeyManager {
    private(set) var keys: [ScopedChatKeyReference: ScopedManagedKey] = [:]
    private var metadataRepository: ScopedKeyMetadataRepository?

    var hasPersistentMetadataStore: Bool {
        metadataRepository != nil
    }

    func restore(from repository: ScopedKeyMetadataRepository) throws {
        let restoredKeys = try repository.loadAll()
        var restored: [ScopedChatKeyReference: ScopedManagedKey] = [:]
        for key in restoredKeys {
            guard restored[key.reference] == nil else {
                throw EXTREMEError.invalidConfiguration
            }
            restored[key.reference] = key
        }
        keys = restored
        metadataRepository = repository
    }

    func addKey(_ key: ScopedManagedKey) throws {
        try requirePersistentStore()
        guard keys[key.reference] == nil else {
            throw EXTREMEError.invalidConfiguration
        }
        try metadataRepository?.save(key)
        keys[key.reference] = key
    }

    func key(for reference: ScopedChatKeyReference) throws -> ScopedManagedKey {
        guard let key = keys[reference] else {
            throw EXTREMEError.keyNotFound
        }
        return key
    }

    func canEncrypt(using reference: ScopedChatKeyReference) -> Bool {
        guard let key = keys[reference] else { return false }
        return key.state.canEncrypt
    }

    func canDecrypt(using reference: ScopedChatKeyReference) -> Bool {
        guard let key = keys[reference] else { return false }
        return key.state.canDecrypt
    }

    func markPaired(_ reference: ScopedChatKeyReference) throws {
        try updateTrust(reference, expected: .pending, newValue: .paired)
    }

    func markVerified(_ reference: ScopedChatKeyReference) throws {
        try updateTrust(reference, expected: .paired, newValue: .verified)
    }

    private func updateTrust(
        _ reference: ScopedChatKeyReference,
        expected: KeyTrustState,
        newValue: KeyTrustState
    ) throws {
        try requirePersistentStore()
        guard let existing = keys[reference],
              existing.state.lifecycle == .active,
              existing.state.trust == expected else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = existing.state
        state.trust = newValue
        state.updatedAt = Date()
        let updated = try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: existing.fingerprint
        )
        try metadataRepository?.save(updated)
        keys[reference] = updated
    }

    func archive(_ reference: ScopedChatKeyReference) throws {
        try updateLifecycle(reference, newValue: .archived)
    }

    func revoke(_ reference: ScopedChatKeyReference) throws {
        try updateLifecycle(reference, newValue: .revoked)
    }

    private func updateLifecycle(
        _ reference: ScopedChatKeyReference,
        newValue: KeyLifecycleState
    ) throws {
        try requirePersistentStore()
        guard let existing = keys[reference],
              existing.state.lifecycle == .active else {
            throw EXTREMEError.invalidConfiguration
        }

        var state = existing.state
        state.lifecycle = newValue
        state.updatedAt = Date()
        let updated = try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: existing.fingerprint
        )
        try metadataRepository?.save(updated)
        keys[reference] = updated
    }

    private func requirePersistentStore() throws {
        guard metadataRepository != nil else {
            throw EXTREMEError.persistenceUnavailable
        }
    }
}
