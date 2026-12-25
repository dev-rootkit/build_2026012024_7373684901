import XCTest
@testable import EXTREME

final class TelegramChatIdentityTests: XCTestCase {
    func testIdentitySeparatesAccounts() throws {
        let first = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let second = try TelegramChatIdentity(
            accountID: 1002, peerNamespace: .user, peerID: 42
        )

        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first.authenticatedContext, second.authenticatedContext)
    }

    func testIdentitySeparatesPeerNamespaces() throws {
        let user = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let channel = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .channel, peerID: 42
        )

        XCTAssertNotEqual(user, channel)
        XCTAssertNotEqual(user.authenticatedContext, channel.authenticatedContext)
    }

    func testCanonicalContextIsDeterministic() throws {
        let lhs = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .legacyGroup, peerID: -42
        )
        let rhs = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .legacyGroup, peerID: -42
        )

        XCTAssertEqual(lhs.authenticatedContext, rhs.authenticatedContext)
    }

    func testInvalidIdentityIsRejected() {
        XCTAssertThrowsError(
            try TelegramChatIdentity(
                accountID: 0, peerNamespace: .user, peerID: 42
            )
        )
        XCTAssertThrowsError(
            try TelegramChatIdentity(
                accountID: 1001, peerNamespace: .user, peerID: 0
            )
        )
    }

    func testDecodingRejectsInvalidIdentityValues() {
        let invalidIdentity = Data(
            #"{"accountID":0,"peerNamespace":"user","peerID":42}"#.utf8
        )
        XCTAssertThrowsError(
            try JSONDecoder().decode(TelegramChatIdentity.self, from: invalidIdentity)
        )

        let invalidKeyReference = Data(
            #"{"chat":{"accountID":1001,"peerNamespace":"user","peerID":42},"keyID":""}"#.utf8
        )
        XCTAssertThrowsError(
            try JSONDecoder().decode(ScopedChatKeyReference.self, from: invalidKeyReference)
        )
    }

    func testScopedKeyReferenceSeparatesChatAndKey() throws {
        let chat = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let first = try ScopedChatKeyReference(chat: chat, keyID: "key-a")
        let second = try ScopedChatKeyReference(chat: chat, keyID: "key-b")
        XCTAssertNotEqual(first, second)
    }
}
