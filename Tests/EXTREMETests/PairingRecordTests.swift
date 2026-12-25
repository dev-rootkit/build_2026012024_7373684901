import XCTest
@testable import EXTREME

final class PairingRecordTests: XCTestCase {

    func testNewPairingRecordStartsAsPending() throws {
        let record = try makeRecord()

        XCTAssertEqual(record.status, .pending)
    }

    func testPairingRecordStoresFingerprint() throws {
        let fingerprint = "7A3F91C25D80B4E6A1B2C3D4E5F60718"

        let record = try makeRecord(
            fingerprint: fingerprint
        )

        XCTAssertEqual(
            record.fingerprint,
            fingerprint
        )
    }

    func testPairingRecordNormalizesFingerprintToUppercase() throws {
        let record = try makeRecord(
            fingerprint: "7a3f91c25d80b4e6a1b2c3d4e5f60718"
        )

        XCTAssertEqual(
            record.fingerprint,
            "7A3F91C25D80B4E6A1B2C3D4E5F60718"
        )
    }

    func testInvalidFingerprintIsRejected() {
        XCTAssertThrowsError(
            try makeRecord(fingerprint: "INVALID")
        )
    }

    func testPairingRecordStoresBothPublicKeys() throws {
        let localKey = Data(repeating: 1, count: 32)
        let remoteKey = Data(repeating: 2, count: 32)

        let record = try PairingRecord(
            pairingID: UUID(),
            chatID: 100,
            keyID: "test-key",
            localPublicKey: localKey,
            remotePublicKey: remoteKey,
            fingerprint: "7A3F91C25D80B4E6A1B2C3D4E5F60718"
        )

        XCTAssertEqual(record.localPublicKey, localKey)
        XCTAssertEqual(record.remotePublicKey, remoteKey)
    }


    func testDecodingRejectsInvalidChatIdentityAndFingerprint() throws {
        let invalidChat: [String: Any] = [
            "pairingID": UUID().uuidString,
            "chatID": 0,
            "keyID": "test-key",
            "localPublicKey": Data(repeating: 1, count: 32).base64EncodedString(),
            "remotePublicKey": Data(repeating: 2, count: 32).base64EncodedString(),
            "fingerprint": "7A3F91C25D80B4E6A1B2C3D4E5F60718",
            "status": "pending",
            "createdAt": 0.0,
            "updatedAt": 0.0
        ]
        let invalidFingerprint: [String: Any] = [
            "pairingID": UUID().uuidString,
            "chatID": 100,
            "keyID": "test-key",
            "localPublicKey": Data(repeating: 1, count: 32).base64EncodedString(),
            "remotePublicKey": Data(repeating: 2, count: 32).base64EncodedString(),
            "fingerprint": "７A3F91C25D80B4E6A1B2C3D4E5F6071",
            "status": "pending",
            "createdAt": 0.0,
            "updatedAt": 0.0
        ]

        XCTAssertThrowsError(
            try JSONDecoder().decode(
                PairingRecord.self,
                from: JSONSerialization.data(withJSONObject: invalidChat)
            )
        )
        XCTAssertThrowsError(
            try JSONDecoder().decode(
                PairingRecord.self,
                from: JSONSerialization.data(withJSONObject: invalidFingerprint)
            )
        )
    }

    func testCodableRoundTripPreservesUpdatedAt() throws {
        var record = try makeRecord()
        record.status = .verified
        record.updatedAt = Date(timeIntervalSince1970: 1_700_000_123)

        let decoded = try JSONDecoder().decode(
            PairingRecord.self,
            from: JSONEncoder().encode(record)
        )
        XCTAssertEqual(decoded, record)
    }

    // MARK: - Helpers

    private func makeRecord(
        fingerprint: String = "7A3F91C25D80B4E6A1B2C3D4E5F60718"
    ) throws -> PairingRecord {

        try PairingRecord(
            pairingID: UUID(),
            chatID: 100,
            keyID: "test-key",
            localPublicKey: Data(repeating: 1, count: 32),
            remotePublicKey: Data(repeating: 2, count: 32),
            fingerprint: fingerprint
        )
    }
}
