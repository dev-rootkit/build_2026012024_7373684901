import XCTest
@testable import EXTREME

final class PairingInvitationTests: XCTestCase {

    private func makeInvitation(
        createdAt: Date = Date()
    ) throws -> PairingInvitation {

        try PairingInvitation(
            pairingID: UUID(),
            publicKey: Data(repeating: 1, count: 32),
            salt: Data(repeating: 2, count: 32),
            createdAt: createdAt
        )
    }

    func testValidInvitationIsAccepted() throws {
        let manager = PairingInvitationManager()
        let invitation = try makeInvitation()

        XCTAssertNoThrow(
            try manager.accept(invitation)
        )

        XCTAssertTrue(
            manager.hasBeenUsed(invitation.invitationID)
        )
    }

    func testInvitationCannotBeAcceptedTwice() throws {
        let manager = PairingInvitationManager()
        let invitation = try makeInvitation()

        try manager.accept(invitation)

        XCTAssertThrowsError(
            try manager.accept(invitation)
        ) { error in
            XCTAssertEqual(
                error as? EXTREMEError,
                .pairingAlreadyUsed
            )
        }
    }

    func testExpiredInvitationIsRejected() throws {
        let manager = PairingInvitationManager()
        let oldDate = Date().addingTimeInterval(-700)
        let invitation = try makeInvitation(
            createdAt: oldDate
        )

        XCTAssertThrowsError(
            try manager.accept(invitation)
        ) { error in
            XCTAssertEqual(
                error as? EXTREMEError,
                .pairingExpired
            )
        }
    }

    func testInvitationWithFutureCreationDateIsRejected() throws {
        let manager = PairingInvitationManager()
        let futureDate = Date().addingTimeInterval(60)
        let invitation = try makeInvitation(
            createdAt: futureDate
        )

        XCTAssertThrowsError(
            try manager.accept(invitation)
        )
    }

    func testInvitationIsNotMarkedUsedWhenRejected() throws {
        let manager = PairingInvitationManager()
        let oldDate = Date().addingTimeInterval(-700)
        let invitation = try makeInvitation(
            createdAt: oldDate
        )

        XCTAssertThrowsError(
            try manager.accept(invitation)
        )

        XCTAssertFalse(
            manager.hasBeenUsed(invitation.invitationID)
        )
    }
}
