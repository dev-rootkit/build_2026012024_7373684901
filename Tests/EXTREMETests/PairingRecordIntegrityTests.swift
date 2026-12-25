import XCTest
@testable import EXTREME

final class PairingRecordIntegrityTests: XCTestCase {

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        return directory
    }

    private func makeRecord() throws -> PairingRecord {
        let pairingID = UUID()
        let localKey = Data(repeating: 1, count: 32)
        let remoteKey = Data(repeating: 2, count: 32)
        return try PairingRecord(
            pairingID: pairingID,
            chatID: 100,
            keyID: "integrity-test",
            localPublicKey: localKey,
            remotePublicKey: remoteKey,
            fingerprint: PairingFingerprint.generate(
                pairingID: pairingID,
                publicKeyA: localKey,
                publicKeyB: remoteKey
            )
        )
    }

    func testSignedRecordCanBeLoaded() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let keyStore = PairingIntegrityKeyStore(
            service: UUID().uuidString
        )

        let fileURL = directory.appendingPathComponent(
            "pairings.json"
        )

        let store = try PairingRecordStore(
            fileURL: fileURL,
            keyStore: keyStore
        )

        let record = try makeRecord()

        try store.save(record)

        XCTAssertEqual(
            try store.loadAll(),
            [record]
        )
    }

    func testModifiedFileIsRejected() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let keyStore = PairingIntegrityKeyStore(
            service: UUID().uuidString
        )

        let fileURL = directory.appendingPathComponent(
            "pairings.json"
        )

        let store = try PairingRecordStore(
            fileURL: fileURL,
            keyStore: keyStore
        )

        try store.save(try makeRecord())

        var data = try Data(contentsOf: fileURL)

        data.append(0xFF)

        try data.write(to: fileURL)

        XCTAssertThrowsError(
            try store.loadAll()
        )
    }

    func testRecordSurvivesStoreRecreation() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let service = UUID().uuidString

        let keyStore = PairingIntegrityKeyStore(
            service: service
        )

        let fileURL = directory.appendingPathComponent(
            "pairings.json"
        )

        let firstStore = try PairingRecordStore(
            fileURL: fileURL,
            keyStore: keyStore
        )

        let record = try makeRecord()

        try firstStore.save(record)

        let secondStore = try PairingRecordStore(
            fileURL: fileURL,
            keyStore: keyStore
        )

        XCTAssertEqual(
            try secondStore.loadAll(),
            [record]
        )
    }

    func testRecordCanBeDeleted() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let keyStore = PairingIntegrityKeyStore(
            service: UUID().uuidString
        )

        let store = try PairingRecordStore(
            fileURL: directory.appendingPathComponent(
                "pairings.json"
            ),
            keyStore: keyStore
        )

        let record = try makeRecord()

        try store.save(record)
        try store.delete(pairingID: record.pairingID)

        XCTAssertTrue(
            try store.loadAll().isEmpty
        )
    }
}
