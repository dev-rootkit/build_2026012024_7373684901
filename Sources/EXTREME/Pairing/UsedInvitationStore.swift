import Foundation
import CryptoKit

final class UsedInvitationStore {

    private struct AuthenticatedFile: Codable {
        let payload: Data
        let authenticationCode: Data
    }

    private let fileURL: URL
    private let fileManager: FileManager
    private let integrityKey: SymmetricKey
    // Shared across instances so separate managers in this process cannot race on the same file.
    private static let sharedLock = NSLock()

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default,
        keyStore: PairingIntegrityKeyStore = PairingIntegrityKeyStore()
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
                "used-invitations.json"
            )
        }
    }

    func contains(_ id: UUID) throws -> Bool {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }
        return try loadUnlocked().contains(id)
    }

    func markUsed(_ id: UUID) throws {
        Self.sharedLock.lock()
        defer { Self.sharedLock.unlock() }

        var identifiers = try loadUnlocked()
        guard !identifiers.contains(id) else {
            throw EXTREMEError.pairingAlreadyUsed
        }
        identifiers.append(id)
        try write(identifiers)
    }

    private func loadUnlocked() throws -> [UUID] {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let file = try JSONDecoder().decode(
                AuthenticatedFile.self,
                from: data
            )
            guard HMAC<SHA256>.isValidAuthenticationCode(
                file.authenticationCode,
                authenticating: file.payload,
                using: integrityKey
            ) else {
                throw EXTREMEError.backupIntegrityFailure
            }
            let identifiers = try JSONDecoder().decode(
                [UUID].self,
                from: file.payload
            )
            try validateUniqueIdentifiers(identifiers)
            return identifiers
        } catch let error as EXTREMEError {
            throw error
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }

    private func validateUniqueIdentifiers(_ identifiers: [UUID]) throws {
        guard Set(identifiers).count == identifiers.count else {
            throw EXTREMEError.invalidConfiguration
        }
    }

    private func write(_ identifiers: [UUID]) throws {
        try validateUniqueIdentifiers(identifiers)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            let payload = try encoder.encode(identifiers)
            let code = HMAC<SHA256>.authenticationCode(
                for: payload,
                using: integrityKey
            )
            let file = AuthenticatedFile(
                payload: payload,
                authenticationCode: Data(code)
            )
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            throw EXTREMEError.operationUnavailable
        }
    }
}
