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
        let pairingID = UUID()
        let localKey = Data(repeating: 1, count: 32)
        let remoteKey = Data(repeating: 2, count: 32)
        return try PairingRecord(
            pairingID: pairingID,
            chatID: 100,
            keyID: "test-key",
            localPublicKey: localKey,
            remotePublicKey: remoteKey,
            fingerprint: PairingFingerprint.generate(
                pairingID: pairingID,
                publicKeyA: localKey,
                publicKeyB: remoteKey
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


    func testConcurrentSavesDoNotLosePairingRecords() throws {
        let temporary = try makeTemporaryStore()
        defer {
            try? FileManager.default.removeItem(
                at: temporary.directory
            )
        }

        let errorsLock = NSLock()
        var errors: [Error] = []

        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                let pairingID = UUID()
                let localKey = Data(repeating: 1, count: 32)
                let remoteKey = Data(repeating: 2, count: 32)
                let record = try PairingRecord(
                    pairingID: pairingID,
                    chatID: Int64(index + 1),
                    keyID: "key-\(index)",
                    localPublicKey: localKey,
                    remotePublicKey: remoteKey,
                    fingerprint: PairingFingerprint.generate(
                        pairingID: pairingID,
                        publicKeyA: localKey,
                        publicKeyB: remoteKey
                    )
                )
                try temporary.store.save(record)
            } catch {
                errorsLock.lock()
                errors.append(error)
                errorsLock.unlock()
            }
        }

        XCTAssertTrue(errors.isEmpty, "Concurrent saves failed: \\(errors)")
        XCTAssertEqual(try temporary.store.loadAll().count, 12)
    }

    func testSeparateStoreInstancesDoNotLoseConcurrentUpdates() throws {
        let temporary = try makeTemporaryStore()
        defer { try? FileManager.default.removeItem(at: temporary.directory) }

        let keyService = UUID().uuidString
        let keyStore = PairingIntegrityKeyStore(service: keyService)
        _ = try keyStore.loadOrCreateKey()
        let fileURL = temporary.directory.appendingPathComponent("shared.json")
        let first = try PairingRecordStore(fileURL: fileURL, keyStore: keyStore)
        let second = try PairingRecordStore(fileURL: fileURL, keyStore: keyStore)
        let errorsLock = NSLock()
        var errors: [Error] = []

        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                let pairingID = UUID()
                let localKey = Data(repeating: UInt8(index + 1), count: 32)
                let remoteKey = Data(repeating: 2, count: 32)
                let record = try PairingRecord(
                    pairingID: pairingID,
                    chatID: Int64(index + 1),
                    keyID: "separate-\\(index)",
                    localPublicKey: localKey,
                    remotePublicKey: remoteKey,
                    fingerprint: PairingFingerprint.generate(
                        pairingID: pairingID,
                        publicKeyA: localKey,
                        publicKeyB: remoteKey
                    )
                )
                try (index.isMultiple(of: 2) ? first : second).save(record)
            } catch {
                errorsLock.lock()
                errors.append(error)
                errorsLock.unlock()
            }
        }

        XCTAssertTrue(errors.isEmpty, "Concurrent saves failed: \\(errors)")
        XCTAssertEqual(try first.loadAll().count, 12)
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
