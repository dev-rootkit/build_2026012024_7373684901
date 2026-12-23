import XCTest
import CryptoKit
@testable import EXTREME

final class PairingManagerTests: XCTestCase {

    // MARK: - Invitation

    func testStartInitiationCreatesValidInvitation() throws {
        let manager = try makePairingManager()

        let initiation = try manager.startInitiation()

        XCTAssertEqual(
            initiation.invitation.publicKey.count,
            32
        )

        XCTAssertEqual(
            initiation.invitation.salt.count,
            32
        )

        XCTAssertNoThrow(
            try initiation.invitation.validate()
        )
    }

    // MARK: - Shared Key

    func testBothDevicesDeriveSameKey() throws {
        let manager = try makePairingManager()
        let initiation = try manager.startInitiation()

        let responder = try manager.createResponderSession(
            from: initiation.invitation
        )

        let responderResult = try responder.complete()

        let initiatorResult = try manager.completeInitiation(
            initiation,
            with: responder.response
        )

        let initiatorKey = initiatorResult.sharedKey
            .withUnsafeBytes { Data($0) }

        let responderKey = responderResult.sharedKey
            .withUnsafeBytes { Data($0) }

        XCTAssertEqual(
            initiatorKey,
            responderKey
        )
    }

    // MARK: - Duplicate Completion

    func testInitiationCannotBeCompletedTwice() throws {
        let manager = try makePairingManager()
        let initiation = try manager.startInitiation()

        let remoteAgreement = PairingKeyAgreement()

        let response = try PairingResponse(
            pairingID: initiation.invitation.pairingID,
            invitationID: initiation.invitation.invitationID,
            responderPublicKey: remoteAgreement.publicKey
        )

        _ = try manager.completeInitiation(
            initiation,
            with: response
        )

        XCTAssertThrowsError(
            try manager.completeInitiation(
                initiation,
                with: response
            )
        ) { error in
            XCTAssertEqual(
                error as? EXTREMEError,
                EXTREMEError.pairingAlreadyUsed
            )
        }
    }

    // MARK: - Invitation Replay

    func testAcceptedInvitationCannotBeUsedAgain() throws {
        let manager = try makePairingManager()
        let initiation = try manager.startInitiation()

        let firstResponder = try manager.createResponderSession(
            from: initiation.invitation
        )

        _ = try firstResponder.complete()

        let secondResponder = try manager.createResponderSession(
            from: initiation.invitation
        )

        XCTAssertThrowsError(
            try secondResponder.complete()
        ) { error in
            XCTAssertEqual(
                error as? EXTREMEError,
                EXTREMEError.pairingAlreadyUsed
            )
        }
    }

    // MARK: - Expiration

    func testExpiredInvitationCannotCompleteInitiation() throws {
        let manager = try makePairingManager()
        let initiation = try manager.startInitiation()

        let expiredDate = initiation.invitation.expiresAt
            .addingTimeInterval(1)

        let remoteAgreement = PairingKeyAgreement()

        let response = try PairingResponse(
            pairingID: initiation.invitation.pairingID,
            invitationID: initiation.invitation.invitationID,
            responderPublicKey: remoteAgreement.publicKey,
            createdAt: expiredDate
        )

        XCTAssertThrowsError(
            try manager.completeInitiation(
                initiation,
                with: response,
                now: expiredDate
            )
        ) { error in
            XCTAssertEqual(
                error as? EXTREMEError,
                EXTREMEError.pairingExpired
            )
        }
    }

    // MARK: - Helpers

    private func makePairingManager() throws -> PairingManager {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let store = try UsedInvitationStore(
            fileURL: directory.appendingPathComponent("used.json")
        )

        let invitationManager = try PairingInvitationManager(
            store: store
        )

        return PairingManager(
            invitationManager: invitationManager
        )
    }
}
