import Foundation

final class PairingRecordStore {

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
                "pairings.json"
            )
        }
    }

    // MARK: - Load

    func loadAll() throws -> [PairingRecord] {

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)

        do {
            return try JSONDecoder().decode(
                [PairingRecord].self,
                from: data
            )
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
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let data = try encoder.encode(records)

        try data.write(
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

        let data = try JSONEncoder().encode(records)

        try data.write(
            to: fileURL,
            options: .atomic
        )
    }
}
