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

    private func makeManager(
        in directory: URL
    ) throws -> PairingInvitationManager {

        let store = try UsedInvitationStore(
            fileURL: directory.appendingPathComponent(
                "used-invitations.json"
            )
        )

        return try PairingInvitationManager(store: store)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        return directory
    }

    func testValidInvitationIsAccepted() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let manager = try makeManager(in: directory)
        let invitation = try makeInvitation()

        XCTAssertNoThrow(try manager.accept(invitation))

        XCTAssertTrue(
            manager.hasBeenUsed(invitation.invitationID)
        )
    }

    func testInvitationCannotBeAcceptedTwice() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let manager = try makeManager(in: directory)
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

    func testUsedInvitationSurvivesManagerRecreation() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let invitation = try makeInvitation()

        let firstManager = try makeManager(in: directory)
        try firstManager.accept(invitation)

        let secondManager = try makeManager(in: directory)

        XCTAssertTrue(
            secondManager.hasBeenUsed(invitation.invitationID)
        )

        XCTAssertThrowsError(
            try secondManager.accept(invitation)
        )
    }

    func testExpiredInvitationIsRejected() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let manager = try makeManager(in: directory)
        let invitation = try makeInvitation(
            createdAt: Date().addingTimeInterval(-700)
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

    func testFutureInvitationIsRejected() throws {
        let directory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let manager = try makeManager(in: directory)
        let invitation = try makeInvitation(
            createdAt: Date().addingTimeInterval(60)
        )

        XCTAssertThrowsError(
            try manager.accept(invitation)
        )
    }
}
