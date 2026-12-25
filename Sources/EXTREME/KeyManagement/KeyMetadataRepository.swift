import Foundation
import CryptoKit

/// Authenticated persistence for non-secret key metadata.
/// Secret key bytes remain exclusively in KeychainKeyStore.
final class KeyMetadataRepository {
    private struct AuthenticatedFile: Codable {
        let payload: Data
        let authenticationCode: Data
    }

    private let fileURL: URL
    private let fileManager: FileManager
    private let integrityKey: SymmetricKey
    // Multiple KeyManager instances may share this repository file.
    private static let sharedLock = NSLock()

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        integrityKey: SymmetricKey? = nil
    ) throws {
        self.fileManager = fileManager
        if let integrityKey {
            self.integrityKey = integrityKey
        } else {
            self.integrityKey = try PairingIntegrityKeyStore().loadOrCreateKey()
        }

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
            self.fileURL = directory.appendingPathComponent("key-metadata.json")
        }
    }

    func loadAll() throws -> [ManagedKey] {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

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
            let keys = try JSONDecoder().decode([ManagedKey].self, from: file.payload)
            try validateUniqueReferences(keys)
            return keys
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    func save(_ key: ManagedKey) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var keys = try loadAllUnlocked()
        if let index = keys.firstIndex(where: {
            $0.chatID == key.chatID && $0.state.keyID == key.state.keyID
        }) {
            keys[index] = key
        } else {
            keys.append(key)
        }
        try write(keys)
    }

    func delete(reference: ChatKeyReference) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var keys = try loadAllUnlocked()
        keys.removeAll {
            $0.chatID == reference.chatID && $0.state.keyID == reference.keyID
        }
        try write(keys)
    }

    private func loadAllUnlocked() throws -> [ManagedKey] {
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
            let keys = try JSONDecoder().decode([ManagedKey].self, from: file.payload)
            try validateUniqueReferences(keys)
            return keys
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    private func write(_ keys: [ManagedKey]) throws {
        try validateUniqueReferences(keys)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(keys)
        let code = HMAC<SHA256>.authenticationCode(for: payload, using: integrityKey)
        let file = AuthenticatedFile(
            payload: payload,
            authenticationCode: Data(code)
        )
        let data = try encoder.encode(file)
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func validateUniqueReferences(_ keys: [ManagedKey]) throws {
        var seen = Set<ChatKeyReference>()
        for key in keys {
            let reference = try ChatKeyReference(
                chatID: key.chatID,
                keyID: key.state.keyID
            )
            guard seen.insert(reference).inserted else {
                throw EXTREMEError.invalidConfiguration
            }
        }
    }
}
