import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedPairingManagerTests: XCTestCase {
    private func makeManager() throws -> ScopedPairingManager {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let usedStore = try UsedInvitationStore(
            fileURL: directory.appendingPathComponent("used-invitations.json")
        )
        let invitationManager = try PairingInvitationManager(store: usedStore)
        return ScopedPairingManager(baseManager: PairingManager(invitationManager: invitationManager))
    }

    private func identity(
        accountID: Int64,
        namespace: TelegramPeerNamespace = .user,
        peerID: Int64
    ) throws -> TelegramChatIdentity {
        try TelegramChatIdentity(
            accountID: accountID,
            peerNamespace: namespace,
            peerID: peerID
        )
    }

    func testBothParticipantsDeriveSameKeyWithDifferentLocalChatIdentities() throws {
        let manager = try makeManager()
        let initiatorChat = try identity(accountID: 101, peerID: 202)
        let responderChat = try identity(accountID: 303, peerID: 404)

        let initiation = try manager.startInitiation(for: initiatorChat)
        let initiatorSession = manager.initiatorSession(for: initiation)
        let responder = try manager.createResponderSession(
            from: initiation.invitation,
            for: responderChat
        )

        let responderResult = try responder.complete()
        let initiatorResult = try initiatorSession.complete(with: responder.response)

        let firstKey = initiatorResult.result.sharedKey.withUnsafeBytes { Data($0) }
        let secondKey = responderResult.result.sharedKey.withUnsafeBytes { Data($0) }

        XCTAssertEqual(firstKey, secondKey)
        XCTAssertEqual(initiatorResult.chat, initiatorChat)
        XCTAssertEqual(responderResult.chat, responderChat)
        XCTAssertNotEqual(initiatorResult.chat, responderResult.chat)
    }

    func testScopedResultsCreateLocallyScopedPairingRecords() throws {
        let manager = try makeManager()
        let initiatorChat = try identity(accountID: 11, peerID: 22)
        let responderChat = try identity(accountID: 33, peerID: 44)

        let initiation = try manager.startInitiation(for: initiatorChat)
        let responder = try manager.createResponderSession(
            from: initiation.invitation,
            for: responderChat
        )
        let responderResult = try responder.complete()
        let initiatorResult = try manager.initiatorSession(for: initiation)
            .complete(with: responder.response)

        let initiatorRecord = try initiatorResult.makeRecord(keyID: "shared-key")
        let responderRecord = try responderResult.makeRecord(keyID: "shared-key")

        XCTAssertEqual(initiatorRecord.pairingID, responderRecord.pairingID)
        XCTAssertEqual(initiatorRecord.fingerprint, responderRecord.fingerprint)
        XCTAssertEqual(initiatorRecord.chat, initiatorChat)
        XCTAssertEqual(responderRecord.chat, responderChat)
    }

    func testInitiatorScopedSessionCannotCompleteTwice() throws {
        let manager = try makeManager()
        let chat = try identity(accountID: 1, peerID: 2)
        let initiation = try manager.startInitiation(for: chat)
        let initiatorSession = manager.initiatorSession(for: initiation)
        let responder = try manager.createResponderSession(
            from: initiation.invitation,
            for: try identity(accountID: 3, peerID: 4)
        )
        _ = try responder.complete()

        _ = try initiatorSession.complete(with: responder.response)
        XCTAssertThrowsError(try initiatorSession.complete(with: responder.response)) { error in
            XCTAssertEqual(error as? EXTREMEError, .pairingAlreadyUsed)
        }
    }
}
