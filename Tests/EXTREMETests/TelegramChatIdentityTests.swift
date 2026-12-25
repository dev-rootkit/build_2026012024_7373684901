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

    func testIdentityCodableRoundTripPreservesCanonicalContext() throws {
        let original = try TelegramChatIdentity(
            accountID: 1001,
            peerNamespace: .legacyGroup,
            peerID: -42
        )
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(
            TelegramChatIdentity.self,
            from: encoded
        )

        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.authenticatedContext, original.authenticatedContext)
    }

    func testScopedReferenceCodableRoundTrip() throws {
        let chat = try TelegramChatIdentity(
            accountID: 1001,
            peerNamespace: .channel,
            peerID: 42
        )
        let original = try ScopedChatKeyReference(chat: chat, keyID: "key-roundtrip")
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(
            ScopedChatKeyReference.self,
            from: encoded
        )

        XCTAssertEqual(decoded, original)
    }

    func testAuthenticatedContextHasVersionedDomainAndStableFieldOrder() throws {
        let identity = try TelegramChatIdentity(
            accountID: 1,
            peerNamespace: .user,
            peerID: 2
        )
        let bytes = [UInt8](identity.authenticatedContext)

        let domain = Array("EXTREME-CHAT-IDENTITY-V1".utf8)
        XCTAssertEqual(Array(bytes.prefix(domain.count)), domain)
        XCTAssertEqual(bytes[domain.count], 0x01)

        let accountStart = domain.count + 1
        XCTAssertEqual(
            Array(bytes[accountStart..<(accountStart + 8)]),
            [0, 0, 0, 0, 0, 0, 0, 1]
        )

        let namespaceLengthStart = accountStart + 8
        XCTAssertEqual(
            Array(bytes[namespaceLengthStart..<(namespaceLengthStart + 2)]),
            [0, 4]
        )
        XCTAssertEqual(
            Array(bytes[(namespaceLengthStart + 2)..<(namespaceLengthStart + 6)]),
            Array("user".utf8)
        )

        let peerStart = namespaceLengthStart + 6
        XCTAssertEqual(
            Array(bytes[peerStart..<(peerStart + 8)]),
            [0, 0, 0, 0, 0, 0, 0, 2]
        )
        XCTAssertEqual(bytes.count, peerStart + 8)
    }
}
