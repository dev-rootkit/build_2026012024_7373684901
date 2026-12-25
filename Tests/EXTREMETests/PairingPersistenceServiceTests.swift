import XCTest
@testable import EXTREME

final class PairingPersistenceServiceTests: XCTestCase {

    func testSavePendingPairingCreatesPendingRecord() throws {
        let service = try makeService()
        let result = try makePairingResult()

        let record = try service.savePendingPairing(
            result: result,
            chatID: 100,
            keyID: "test-key"
        )

        XCTAssertEqual(record.status, .pending)
        XCTAssertEqual(record.chatID, 100)
        XCTAssertEqual(record.keyID, "test-key")
        XCTAssertEqual(record.pairingID, result.pairingID)
    }

    func testSavedPairingCanBeLoaded() throws {
        let service = try makeService()
        let result = try makePairingResult()

        let savedRecord = try service.savePendingPairing(
            result: result,
            chatID: 200,
            keyID: "second-key"
        )

        let loadedRecord = try service.pairing(
            with: result.pairingID
        )

        XCTAssertEqual(
            loadedRecord,
            savedRecord
        )
    }

    func testLoadPairingsReturnsAllRecords() throws {
        let service = try makeService()

        let first = try makePairingResult()
        let second = try makePairingResult()

        _ = try service.savePendingPairing(
            result: first,
            chatID: 100,
            keyID: "first-key"
        )

        _ = try service.savePendingPairing(
            result: second,
            chatID: 200,
            keyID: "second-key"
        )

        let records = try service.loadPairings()

        XCTAssertEqual(records.count, 2)
    }

    func testDeletePairingRemovesRecord() throws {
        let service = try makeService()
        let result = try makePairingResult()

        _ = try service.savePendingPairing(
            result: result,
            chatID: 100,
            keyID: "test-key"
        )

        try service.deletePairing(
            with: result.pairingID
        )

        XCTAssertTrue(
            try service.loadPairings().isEmpty
        )
    }

    func testMissingPairingThrowsError() throws {
        let service = try makeService()

        XCTAssertThrowsError(
            try service.pairing(with: UUID())
        )
    }

    // MARK: - Helpers

    private func makeService() throws -> PairingPersistenceService {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let keyStore = PairingIntegrityKeyStore(
            service: "com.extreme.tests.\(UUID().uuidString)"
        )

        let recordStore = try PairingRecordStore(
            fileURL: directory.appendingPathComponent("pairings.json"),
            keyStore: keyStore
        )

        return PairingPersistenceService(
            recordStore: recordStore
        )
    }

    private func makePairingResult() throws -> PairingResult {
        let first = PairingKeyAgreement()
        let second = PairingKeyAgreement()

        let pairingID = UUID()
        let salt = PairingKeyAgreement.generateSalt()

        let firstKey = try first.deriveSharedKey(
            peerPublicKey: second.publicKey,
            salt: salt,
            pairingID: pairingID
        )

        return try PairingResult(
            pairingID: pairingID,
            sharedKey: firstKey,
            localPublicKey: first.publicKey,
            remotePublicKey: second.publicKey
        )
    }
}
