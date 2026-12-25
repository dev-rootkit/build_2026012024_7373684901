import Foundation
import CryptoKit

final class PairingRecordStore {

    private struct AuthenticatedFile: Codable {
        let payload: Data
        let authenticationCode: Data
    }

    private let fileURL: URL
    private let fileManager: FileManager
    private let integrityKey: SymmetricKey
    // Shared across instances to prevent lost updates when multiple stores target the same file.
    private static let sharedLock = NSLock()

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        keyStore: PairingIntegrityKeyStore =
            PairingIntegrityKeyStore()
    ) throws {

        self.fileManager = fileManager
        self.integrityKey = try keyStore.loadOrCreateKey()

        if let fileURL {
            self.fileURL = fileURL
        } else {
            let directory = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )

            let extremeDirectory = directory.appendingPathComponent(
                "EXTREME",
                isDirectory: true
            )

            try fileManager.createDirectory(
                at: extremeDirectory,
                withIntermediateDirectories: true
            )

            self.fileURL = extremeDirectory.appendingPathComponent(
                "pairings.json"
            )
        }
    }

    // MARK: - Load

    func loadAll() throws -> [PairingRecord] {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        return try loadAllUnlocked()
    }

    private func loadAllUnlocked() throws -> [PairingRecord] {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        do {
            let fileData = try Data(contentsOf: fileURL)
            let authenticatedFile = try JSONDecoder().decode(
                AuthenticatedFile.self,
                from: fileData
            )

            guard HMAC<SHA256>.isValidAuthenticationCode(
                authenticatedFile.authenticationCode,
                authenticating: authenticatedFile.payload,
                using: integrityKey
            ) else {
                throw EXTREMEError.backupIntegrityFailure
            }

            let records = try JSONDecoder().decode(
                [PairingRecord].self,
                from: authenticatedFile.payload
            )
            try validateUniquePairingIDs(records)
            return records
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    // MARK: - Save

    func save(_ record: PairingRecord) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var records = try loadAllUnlocked()

        if let index = records.firstIndex(
            where: { $0.pairingID == record.pairingID }
        ) {
            records[index] = record
        } else {
            records.append(record)
        }

        try write(records)
    }

    // MARK: - Delete

    func delete(pairingID: UUID) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var records = try loadAllUnlocked()
        records.removeAll { $0.pairingID == pairingID }
        try write(records)
    }

    // MARK: - Private

    private func validateUniquePairingIDs(
        _ records: [PairingRecord]
    ) throws {
        var seen = Set<UUID>()
        for record in records {
            guard seen.insert(record.pairingID).inserted else {
                throw EXTREMEError.invalidConfiguration
            }
        }
    }

    private func write(_ records: [PairingRecord]) throws {
        try validateUniquePairingIDs(records)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(records)
        let authenticationCode = HMAC<SHA256>.authenticationCode(
            for: payload,
            using: integrityKey
        )
        let authenticatedFile = AuthenticatedFile(
            payload: payload,
            authenticationCode: Data(authenticationCode)
        )

        do {
            let fileData = try encoder.encode(authenticatedFile)
            try fileData.write(to: fileURL, options: .atomic)
        } catch {
            throw EXTREMEError.operationUnavailable
        }
    }
}
