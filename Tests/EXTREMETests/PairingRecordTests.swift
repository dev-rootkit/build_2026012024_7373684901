import XCTest
@testable import EXTREME

final class PairingRecordTests: XCTestCase {

    private let localKey = Data(repeating: 1, count: 32)
    private let remoteKey = Data(repeating: 2, count: 32)

    func testNewPairingRecordStartsAsPending() throws {
        XCTAssertEqual(try makeRecord().status, .pending)
    }

    func testPairingRecordStoresFingerprint() throws {
        let pairingID = UUID()
        let fingerprint = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: localKey,
            publicKeyB: remoteKey
        )
        let record = try makeRecord(pairingID: pairingID, fingerprint: fingerprint)
        XCTAssertEqual(record.fingerprint, fingerprint)
    }

    func testPairingRecordNormalizesFingerprintToUppercase() throws {
        let pairingID = UUID()
        let fingerprint = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: localKey,
            publicKeyB: remoteKey
        ).lowercased()
        XCTAssertEqual(
            try makeRecord(pairingID: pairingID, fingerprint: fingerprint).fingerprint,
            fingerprint.uppercased()
        )
    }

    func testInvalidFingerprintIsRejected() {
        XCTAssertThrowsError(try makeRecord(fingerprint: "INVALID"))
    }

    func testMismatchedFingerprintIsRejected() throws {
        let pairingID = UUID()
        let otherFingerprint = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: localKey,
            publicKeyB: remoteKey
        )
        XCTAssertThrowsError(
            try makeRecord(pairingID: pairingID, fingerprint: otherFingerprint)
        )
    }

    func testPairingRecordStoresBothPublicKeys() throws {
        let record = try makeRecord()
        XCTAssertEqual(record.localPublicKey, localKey)
        XCTAssertEqual(record.remotePublicKey, remoteKey)
    }

    func testDecodingRejectsInvalidChatIdentityAndFingerprint() throws {
        let pairingID = UUID()
        let validFingerprint = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: localKey,
            publicKeyB: remoteKey
        )
        let common: [String: Any] = [
            "pairingID": pairingID.uuidString,
            "keyID": "test-key",
            "localPublicKey": localKey.base64EncodedString(),
            "remotePublicKey": remoteKey.base64EncodedString(),
            "fingerprint": validFingerprint,
            "status": "pending",
            "createdAt": 0.0,
            "updatedAt": 0.0
        ]
        var invalidChat = common
        invalidChat["chatID"] = 0
        var invalidFingerprint = common
        invalidFingerprint["chatID"] = 100
        invalidFingerprint["fingerprint"] = "７A3F91C25D80B4E6A1B2C3D4E5F6071"

        XCTAssertThrowsError(try JSONDecoder().decode(
            PairingRecord.self,
            from: JSONSerialization.data(withJSONObject: invalidChat)
        ))
        XCTAssertThrowsError(try JSONDecoder().decode(
            PairingRecord.self,
            from: JSONSerialization.data(withJSONObject: invalidFingerprint)
        ))
    }

    func testDecodingRejectsUpdatedAtBeforeCreation() throws {
        let record = try makeRecord()
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(record))
                as? [String: Any]
        )
        object["createdAt"] = 100.0
        object["updatedAt"] = 99.0
        XCTAssertThrowsError(try JSONDecoder().decode(
            PairingRecord.self,
            from: JSONSerialization.data(withJSONObject: object)
        ))
    }

    func testCodableRoundTripPreservesUpdatedAt() throws {
        var record = try makeRecord()
        record.status = .verified
        record.updatedAt = record.createdAt.addingTimeInterval(123)
        let decoded = try JSONDecoder().decode(
            PairingRecord.self,
            from: JSONEncoder().encode(record)
        )
        XCTAssertEqual(decoded, record)
    }

    private func makeRecord(
        pairingID: UUID = UUID(),
        fingerprint: String? = nil
    ) throws -> PairingRecord {
        let actualFingerprint = try fingerprint ?? PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: localKey,
            publicKeyB: remoteKey
        )
        return try PairingRecord(
            pairingID: pairingID,
            chatID: 100,
            keyID: "test-key",
            localPublicKey: localKey,
            remotePublicKey: remoteKey,
            fingerprint: actualFingerprint
        )
    }
}
