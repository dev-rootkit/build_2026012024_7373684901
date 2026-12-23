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

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        let fileData = try Data(contentsOf: fileURL)

        do {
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

            return try JSONDecoder().decode(
                [PairingRecord].self,
                from: authenticatedFile.payload
            )

        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    // MARK: - Save

    func save(_ record: PairingRecord) throws {

        var records = try loadAll()

        if let index = records.firstIndex(
            where: { $0.pairingID == record.pairingID }
        ) {
            records[index] = record
        } else {
            records.append(record)
        }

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

        let fileData = try encoder.encode(authenticatedFile)

        try fileData.write(
            to: fileURL,
            options: .atomic
        )
    }

    // MARK: - Delete

    func delete(pairingID: UUID) throws {

        var records = try loadAll()

        records.removeAll {
            $0.pairingID == pairingID
        }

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

        try encoder.encode(authenticatedFile).write(
            to: fileURL,
            options: .atomic
        )
    }
}
