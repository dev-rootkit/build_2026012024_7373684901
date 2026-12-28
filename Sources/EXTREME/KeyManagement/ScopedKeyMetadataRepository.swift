import Foundation
import CryptoKit

/// Versioned, authenticated metadata store for composite chat identities.
/// It intentionally uses a separate file from the legacy numeric-chat store.
final class ScopedKeyMetadataRepository {
    private struct Payload: Codable {
        let schemaVersion: Int
        let keys: [ScopedManagedKey]
    }

    private struct AuthenticatedFile: Codable {
        let payload: Data
        let authenticationCode: Data
    }

    private static let schemaVersion = 2
    private static let sharedLock = NSLock()

    private let fileURL: URL
    private let fileManager: FileManager
    private let integrityKey: SymmetricKey

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        integrityKey: SymmetricKey? = nil
    ) throws {
        self.fileManager = fileManager
        let masterKey: SymmetricKey
        if let integrityKey {
            masterKey = integrityKey
        } else {
            masterKey = try PairingIntegrityKeyStore().loadOrCreateKey()
        }
        // Domain-separate the v2 metadata MAC key from pairing/replay stores.
        self.integrityKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: masterKey,
            salt: Data("EXTREME-METADATA-V2-SALT".utf8),
            info: Data("EXTREME-SCOPED-KEY-METADATA-HMAC".utf8),
            outputByteCount: 32
        )

        if let fileURL {
            self.fileURL = fileURL
        } else {
            let directory = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            ).appendingPathComponent("EXTREME", isDirectory: true)
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            self.fileURL = directory.appendingPathComponent("scoped-key-metadata-v2.json")
        }
    }

    func loadAll() throws -> [ScopedManagedKey] {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        return try loadAllUnlocked()
    }

    /// Recheck disk under the same lock as the write, even for stale managers.
    func insert(_ key: ScopedManagedKey) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        var keys = try loadAllUnlocked()
        guard !keys.contains(where: { $0.reference == key.reference }) else {
            throw EXTREMEError.persistenceUnavailable
        }
        keys.append(key)
        try write(keys)
    }

    func replace(_ previous: ScopedManagedKey, with updated: ScopedManagedKey) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        var keys = try loadAllUnlocked()
        guard previous.reference == updated.reference,
              let index = keys.firstIndex(of: previous) else {
            throw EXTREMEError.persistenceUnavailable
        }
        keys[index] = updated
        try write(keys)
    }

    func save(_ key: ScopedManagedKey) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var keys = try loadAllUnlocked()
        if let index = keys.firstIndex(where: { $0.reference == key.reference }) {
            keys[index] = key
        } else {
            keys.append(key)
        }
        try write(keys)
    }

    func delete(reference: ScopedChatKeyReference) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var keys = try loadAllUnlocked()
        keys.removeAll { $0.reference == reference }
        try write(keys)
    }

    private func loadAllUnlocked() throws -> [ScopedManagedKey] {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let file = try JSONDecoder().decode(AuthenticatedFile.self, from: data)
            guard HMAC<SHA256>.isValidAuthenticationCode(
                file.authenticationCode,
                authenticating: file.payload,
                using: integrityKey
            ) else {
                throw EXTREMEError.backupIntegrityFailure
            }

            let payload = try JSONDecoder().decode(Payload.self, from: file.payload)
            guard payload.schemaVersion == Self.schemaVersion else {
                throw EXTREMEError.unsupportedProtocolVersion
            }
            try validateUniqueReferences(payload.keys)
            return payload.keys
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    private func write(_ keys: [ScopedManagedKey]) throws {
        try validateUniqueReferences(keys)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(
            Payload(schemaVersion: Self.schemaVersion, keys: keys)
        )
        let code = HMAC<SHA256>.authenticationCode(for: payload, using: integrityKey)
        let file = AuthenticatedFile(
            payload: payload,
            authenticationCode: Data(code)
        )

        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func validateUniqueReferences(_ keys: [ScopedManagedKey]) throws {
        var seen = Set<ScopedChatKeyReference>()
        for key in keys {
            guard seen.insert(key.reference).inserted else {
                throw EXTREMEError.invalidConfiguration
            }
        }
    }
}
