import XCTest
import CryptoKit
@testable import EXTREME

final class PairingManagerTests: XCTestCase {

    func testStartInitiationCreatesValidInvitation() throws {
        let manager = PairingManager()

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

    func testCompleteInitiationDerivesSameKey() throws {
        let manager = PairingManager()

        let initiation = try manager.startInitiation()

        let invitationManager = try PairingInvitationManager(
            store: makeInvitationStore()
        )

        let responder = try PairingResponderSession(
            invitation: initiation.invitation,
            invitationManager: invitationManager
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

        XCTAssertEqual(initiatorKey, responderKey)
    }

    func testInitiationCannotBeCompletedTwice() throws {
        let manager = PairingManager()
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
        )
    }

    private func makeInvitationStore() throws -> UsedInvitationStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        return try UsedInvitationStore(
            fileURL: directory.appendingPathComponent("used.json")
        )
    }
}
