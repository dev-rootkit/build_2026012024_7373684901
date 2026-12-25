import XCTest
import CryptoKit
@testable import EXTREME

final class PairingSessionTests: XCTestCase {

    func testBothDevicesDeriveSameKey() throws {
        let agreementA = PairingKeyAgreement()

        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreementA.publicKey,
            salt: PairingKeyAgreement.generateSalt()
        )

        let initiator = try PairingInitiatorSession(
            invitation: invitation,
            agreement: agreementA
        )

        let (invitationManager, directory) =
            try makeInvitationManager()

        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let responder = try PairingResponderSession(
            invitation: invitation,
            invitationManager: invitationManager
        )

        let responderResult = try responder.complete()

        let initiatorResult = try initiator.complete(
            with: responder.response
        )

        let responderKey = responderResult.sharedKey
            .withUnsafeBytes { Data($0) }

        let initiatorKey = initiatorResult.sharedKey
            .withUnsafeBytes { Data($0) }

        XCTAssertEqual(initiatorKey, responderKey)
    }

    func testResponseWithFutureTimestampIsRejected() throws {
        let now = Date()
        let agreement = PairingKeyAgreement()
        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt(),
            createdAt: now
        )
        let response = try PairingResponse(
            pairingID: invitation.pairingID,
            invitationID: invitation.invitationID,
            responderPublicKey: PairingKeyAgreement().publicKey,
            createdAt: now.addingTimeInterval(30)
        )

        XCTAssertThrowsError(try response.validate(
            for: invitation,
            now: now
        ))
    }

    func testResponseCreatedBeforeInvitationIsRejected() throws {
        let invitationTime = Date()
        let agreement = PairingKeyAgreement()
        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt(),
            createdAt: invitationTime
        )
        let response = try PairingResponse(
            pairingID: invitation.pairingID,
            invitationID: invitation.invitationID,
            responderPublicKey: PairingKeyAgreement().publicKey,
            createdAt: invitationTime.addingTimeInterval(-1)
        )

        XCTAssertThrowsError(try response.validate(
            for: invitation,
            now: invitationTime
        ))
    }

    func testResponderCannotCompleteTwice() throws {
        let agreement = PairingKeyAgreement()

        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt()
        )

        let (manager, directory) = try makeInvitationManager()

        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let responder = try PairingResponderSession(
            invitation: invitation,
            invitationManager: manager
        )

        _ = try responder.complete()

        XCTAssertThrowsError(
            try responder.complete()
        )
    }

    func testResponderSessionRejectsPreviouslyUsedInvitation() throws {
        let agreement = PairingKeyAgreement()
        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt()
        )
        let (manager, directory) = try makeInvitationManager()
        defer { try? FileManager.default.removeItem(at: directory) }

        try manager.accept(invitation)

        XCTAssertThrowsError(
            try PairingResponderSession(
                invitation: invitation,
                invitationManager: manager
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .pairingAlreadyUsed)
        }
    }

    func testResponderRejectsResponseTimestampOutsideInvitationWindow() throws {
        let agreement = PairingKeyAgreement()
        let createdAt = Date()
        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt(),
            createdAt: createdAt
        )
        let remote = PairingKeyAgreement()
        let response = try PairingResponse(
            pairingID: invitation.pairingID,
            invitationID: invitation.invitationID,
            responderPublicKey: remote.publicKey,
            createdAt: createdAt.addingTimeInterval(-1)
        )

        XCTAssertThrowsError(
            try response.validate(
                for: invitation,
                now: createdAt.addingTimeInterval(1)
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .invalidMessageEnvelope)
        }
    }

    func testInitiatorCannotCompleteTwice() throws {
        let agreement = PairingKeyAgreement()

        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt()
        )

        let initiator = try PairingInitiatorSession(
            invitation: invitation,
            agreement: agreement
        )

        let remote = PairingKeyAgreement()

        let response = try PairingResponse(
            pairingID: invitation.pairingID,
            invitationID: invitation.invitationID,
            responderPublicKey: remote.publicKey
        )

        _ = try initiator.complete(with: response)

        XCTAssertThrowsError(
            try initiator.complete(with: response)
        )
    }

    private func makeInvitationManager() throws -> (
        PairingInvitationManager,
        URL
    ) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let store = try UsedInvitationStore(
            fileURL: directory.appendingPathComponent("used.json")
        )

        let manager = try PairingInvitationManager(store: store)

        return (manager, directory)
    }
}
