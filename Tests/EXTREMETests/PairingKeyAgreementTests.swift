import XCTest
import CryptoKit
@testable import EXTREME

final class PairingKeyAgreementTests: XCTestCase {

    func testBothDevicesDeriveSameSharedKey() throws {
        let deviceA = PairingKeyAgreement()
        let deviceB = PairingKeyAgreement()

        let salt = PairingKeyAgreement.generateSalt()
        let pairingID = UUID()

        let keyA = try deviceA.deriveSharedKey(
            peerPublicKey: deviceB.publicKey,
            salt: salt,
            pairingID: pairingID
        )

        let keyB = try deviceB.deriveSharedKey(
            peerPublicKey: deviceA.publicKey,
            salt: salt,
            pairingID: pairingID
        )

        let dataA = keyA.withUnsafeBytes { Data($0) }
        let dataB = keyB.withUnsafeBytes { Data($0) }

        XCTAssertEqual(dataA, dataB)
    }

    func testDifferentPairingIDsProduceDifferentKeys() throws {
        let deviceA = PairingKeyAgreement()
        let deviceB = PairingKeyAgreement()

        let salt = PairingKeyAgreement.generateSalt()

        let keyA = try deviceA.deriveSharedKey(
            peerPublicKey: deviceB.publicKey,
            salt: salt,
            pairingID: UUID()
        )

        let keyB = try deviceB.deriveSharedKey(
            peerPublicKey: deviceA.publicKey,
            salt: salt,
            pairingID: UUID()
        )

        let dataA = keyA.withUnsafeBytes { Data($0) }
        let dataB = keyB.withUnsafeBytes { Data($0) }

        XCTAssertNotEqual(dataA, dataB)
    }

    func testInvalidPublicKeyLengthIsRejected() {
        let device = PairingKeyAgreement()

        XCTAssertThrowsError(
            try device.deriveSharedKey(
                peerPublicKey: Data(repeating: 0, count: 16),
                salt: PairingKeyAgreement.generateSalt(),
                pairingID: UUID()
            )
        )
    }

    func testTooShortSaltIsRejected() {
        let deviceA = PairingKeyAgreement()
        let deviceB = PairingKeyAgreement()

        XCTAssertThrowsError(
            try deviceA.deriveSharedKey(
                peerPublicKey: deviceB.publicKey,
                salt: Data(repeating: 0, count: 8),
                pairingID: UUID()
            )
        )
    }

    func testGeneratedSaltHasExpectedLength() {
        let salt = PairingKeyAgreement.generateSalt()

        XCTAssertEqual(salt.count, 32)
    }
}
