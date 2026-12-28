import Foundation
import CryptoKit

final class KeyMaterialRepository {

    private let store: KeychainKeyStore

    init(store: KeychainKeyStore = KeychainKeyStore()) {
        self.store = store
    }

    func save(_ material: KeyMaterial) throws {
        try store.save(
            material.secret,
            for: material.reference
        )
    }

    func insert(_ material: ScopedKeyMaterial) throws {
        try store.insert(material.secret, for: material.reference)
    }

    /// Persists material under the composite identity's isolated v2 Keychain namespace.
    func save(_ material: ScopedKeyMaterial) throws {
        try store.save(material.secret, for: material.reference)
    }

    func load(
        for reference: ScopedChatKeyReference
    ) throws -> SymmetricKey {
        let data = try store.load(for: reference)
        guard data.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }
        return SymmetricKey(data: data)
    }

    func delete(
        for reference: ScopedChatKeyReference
    ) throws {
        try store.delete(for: reference)
    }

    func load(
        for reference: ChatKeyReference
    ) throws -> SymmetricKey {

        let data = try store.load(for: reference)

        guard data.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        return SymmetricKey(data: data)
    }

    func delete(
        for reference: ChatKeyReference
    ) throws {
        try store.delete(for: reference)
    }
}
