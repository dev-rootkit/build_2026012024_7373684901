import Foundation

final class UsedInvitationStore {

    private let fileURL: URL
    private let fileManager: FileManager

    init(
        fileURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws {

        self.fileManager = fileManager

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
        try load().contains(id)
    }

    func markUsed(_ id: UUID) throws {
        var identifiers = try load()

        guard !identifiers.contains(id) else {
            throw EXTREMEError.pairingAlreadyUsed
        }

        identifiers.append(id)

        let data = try JSONEncoder().encode(identifiers)

        try data.write(
            to: fileURL,
            options: .atomic
        )
    }

    private func load() throws -> [UUID] {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)

        do {
            return try JSONDecoder().decode(
                [UUID].self,
                from: data
            )
        } catch {
            throw EXTREMEError.invalidConfiguration
        }
    }
}
