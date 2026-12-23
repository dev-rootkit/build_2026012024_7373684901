import XCTest
@testable import EXTREME

final class PairingFingerprintTests: XCTestCase {

    func testBothDevicesGenerateSameFingerprint() throws {
        let pairingID = UUID()

        let publicKeyA = Data(repeating: 1, count: 32)
        let publicKeyB = Data(repeating: 2, count: 32)

        let fingerprintA = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: publicKeyA,
            publicKeyB: publicKeyB
        )

        let fingerprintB = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: publicKeyB,
            publicKeyB: publicKeyA
        )

        XCTAssertEqual(fingerprintA, fingerprintB)
    }

    func testDifferentPairingIDsProduceDifferentFingerprints() throws {
        let publicKeyA = Data(repeating: 1, count: 32)
        let publicKeyB = Data(repeating: 2, count: 32)

        let fingerprintA = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: publicKeyA,
            publicKeyB: publicKeyB
        )

        let fingerprintB = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: publicKeyA,
            publicKeyB: publicKeyB
        )

        XCTAssertNotEqual(fingerprintA, fingerprintB)
    }

    func testFingerprintHas32HexCharacters() throws {
        let fingerprint = try PairingFingerprint.generate(
            pairingID: UUID(),
            publicKeyA: Data(repeating: 1, count: 32),
            publicKeyB: Data(repeating: 2, count: 32)
        )

        XCTAssertEqual(fingerprint.count, 32)

        XCTAssertTrue(
            fingerprint.allSatisfy {
                $0.isHexDigit
            }
        )
    }

    func testInvalidPublicKeyLengthIsRejected() {
        XCTAssertThrowsError(
            try PairingFingerprint.generate(
                pairingID: UUID(),
                publicKeyA: Data(repeating: 1, count: 16),
                publicKeyB: Data(repeating: 2, count: 32)
            )
        )
    }
}
