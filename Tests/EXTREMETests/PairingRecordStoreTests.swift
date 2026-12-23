import XCTest
@testable import EXTREME

final class PairingRecordStoreTests: XCTestCase {

    private func makeTemporaryStore() throws -> (
        store: PairingRecordStore,
        directory: URL
    ) {

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let fileURL = directory.appendingPathComponent(
            "pairings.json"
        )

        let store = try PairingRecordStore(
            fileURL: fileURL
        )

        return (store, directory)
    }

    private func makeRecord() throws -> PairingRecord {
        try PairingRecord(
            pairingID: UUID(),
            chatID: 100,
            keyID: "test-key",
            localPublicKey: Data(repeating: 1, count: 32),
            remotePublicKey: Data(repeating: 2, count: 32),
            fingerprint: String(
                repeating: "A",
                count: 32
            )
        )
    }

    func testNewStoreIsEmpty() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        XCTAssertTrue(
            try temporary.store.loadAll().isEmpty
        )
    }

    func testRecordCanBeSavedAndLoaded() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        let record = try makeRecord()

        try temporary.store.save(record)

        let loaded = try temporary.store.loadAll()

        XCTAssertEqual(loaded, [record])
    }

    func testRecordSurvivesStoreRecreation() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        let record = try makeRecord()

        try temporary.store.save(record)

        let reopenedStore = try PairingRecordStore(
            fileURL: temporary.directory
                .appendingPathComponent("pairings.json")
        )

        XCTAssertEqual(
            try reopenedStore.loadAll(),
            [record]
        )
    }

    func testSavingSamePairingUpdatesRecord() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        var record = try makeRecord()

        try temporary.store.save(record)

        record.status = .verified
        record.updatedAt = Date()

        try temporary.store.save(record)

        let loaded = try temporary.store.loadAll()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.status, .verified)
    }

    func testRecordCanBeDeleted() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        let record = try makeRecord()

        try temporary.store.save(record)
        try temporary.store.delete(
            pairingID: record.pairingID
        )

        XCTAssertTrue(
            try temporary.store.loadAll().isEmpty
        )
    }
}
