import XCTest
@testable import EXTREME

final class PairingFingerprintTests: XCTestCase {

    func testBothDevicesGenerateSameFingerprint() throws {
        let first = PairingKeyAgreement()
        let second = PairingKeyAgreement()

        let pairingID = UUID()

        let firstFingerprint = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: first.publicKey,
            publicKeyB: second.publicKey
        )

        let secondFingerprint = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: second.publicKey,
            publicKeyB: first.publicKey
        )

        XCTAssertEqual(
            firstFingerprint,
            secondFingerprint
        )
    }

    func testFingerprintContainsOnlyHexCharacters() throws {
        let first = PairingKeyAgreement()
        let second = PairingKeyAgreement()

        let fingerprint = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: first.publicKey,
            publicKeyB: second.publicKey
        )

        XCTAssertEqual(fingerprint.count, 32)

        XCTAssertTrue(
            fingerprint.allSatisfy {
                $0.isHexDigit && !$0.isLowercase
            }
        )
    }

    func testDifferentPairingIDsProduceDifferentFingerprints() throws {
        let first = PairingKeyAgreement()
        let second = PairingKeyAgreement()

        let firstFingerprint = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: first.publicKey,
            publicKeyB: second.publicKey
        )

        let secondFingerprint = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: first.publicKey,
            publicKeyB: second.publicKey
        )

        XCTAssertNotEqual(
            firstFingerprint,
            secondFingerprint
        )
    }

    func testInvalidPublicKeyIsRejected() {
        XCTAssertThrowsError(
            try PairingFingerprint.generate(
                pairingID: UUID(),
                publicKeyA: Data([1, 2, 3]),
                publicKeyB: Data(repeating: 1, count: 32)
            )
        )
    }
}
