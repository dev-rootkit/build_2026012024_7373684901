import Foundation
import CryptoKit

/// Versioned authenticated persistence for composite-identity pairing records.
final class ScopedPairingRecordStore {
    private struct Payload: Codable {
        let schemaVersion: Int
        let records: [ScopedPairingRecord]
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
        keyStore: PairingIntegrityKeyStore = PairingIntegrityKeyStore()
    ) throws {
        self.fileManager = fileManager
        let masterKey = try keyStore.loadOrCreateKey()
        self.integrityKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: masterKey,
            salt: Data("EXTREME-PAIRINGS-V2-SALT".utf8),
            info: Data("EXTREME-SCOPED-PAIRING-RECORDS-HMAC".utf8),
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
            self.fileURL = directory.appendingPathComponent("scoped-pairings-v2.json")
        }
    }

    func loadAll() throws -> [ScopedPairingRecord] {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        return try loadAllUnlocked()
    }

    func insert(_ record: ScopedPairingRecord) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        var records = try loadAllUnlocked()
        guard !records.contains(where: {
            $0.pairingID == record.pairingID || ($0.chat == record.chat && $0.keyID == record.keyID)
        }) else {
            throw EXTREMEError.persistenceUnavailable
        }
        records.append(record)
        try write(records)
    }

    /// Never undo a concurrent change made after the initial insertion.
    func rollbackInsertion(_ record: ScopedPairingRecord) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        var records = try loadAllUnlocked()
        guard let index = records.firstIndex(of: record) else {
            throw EXTREMEError.persistenceUnavailable
        }
        records.remove(at: index)
        try write(records)
    }

    func replace(_ previous: ScopedPairingRecord, with updated: ScopedPairingRecord) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        var records = try loadAllUnlocked()
        guard previous.pairingID == updated.pairingID,
              let index = records.firstIndex(of: previous) else {
            throw EXTREMEError.persistenceUnavailable
        }
        records[index] = updated
        try write(records)
    }

    func save(_ record: ScopedPairingRecord) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var records = try loadAllUnlocked()
        if let index = records.firstIndex(where: { $0.pairingID == record.pairingID }) {
            records[index] = record
        } else {
            records.append(record)
        }
        try write(records)
    }

    func delete(pairingID: UUID) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var records = try loadAllUnlocked()
        records.removeAll { $0.pairingID == pairingID }
        try write(records)
    }

    private func loadAllUnlocked() throws -> [ScopedPairingRecord] {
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
            try validateUniquePairingIDs(payload.records)
            return payload.records
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    private func write(_ records: [ScopedPairingRecord]) throws {
        try validateUniquePairingIDs(records)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(
            Payload(schemaVersion: Self.schemaVersion, records: records)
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

    private func validateUniquePairingIDs(_ records: [ScopedPairingRecord]) throws {
        var seen = Set<UUID>()
        for record in records {
            guard seen.insert(record.pairingID).inserted else {
                throw EXTREMEError.invalidConfiguration
            }
        }
    }
}
