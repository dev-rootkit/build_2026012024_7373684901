import XCTest
@testable import EXTREME

final class KeyManagerTests: XCTestCase {

    // MARK: - Test Helper

    private func makeKey(
        chatID: Int64 = 100,
        keyID: String = "test-key",
        lifecycle: KeyLifecycleState = .active,
        trust: KeyTrustState = .pending
    ) -> ManagedKey {

        let state = KeyState(
            keyID: keyID,
            lifecycle: lifecycle,
            trust: trust,
            createdAt: Date(),
            updatedAt: Date()
        )

        return ManagedKey(
            chatID: chatID,
            state: state,
            fingerprint: "7A3F91C25D80B4E6"
        )
    }

    // MARK: - Encryption Tests

    func testPendingKeyCannotEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        XCTAssertFalse(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testVerifiedActiveKeyCanEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey(trust: .verified))

        XCTAssertTrue(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testArchivedKeyCannotEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey(trust: .verified))

        try manager.archiveKey(in: 100, keyID: "test-key")

        XCTAssertFalse(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testUnknownKeyCannotEncrypt() {
        let manager = KeyManager()

        XCTAssertFalse(
            manager.canEncrypt(in: 100, using: "missing-key")
        )
    }

    // MARK: - Decryption Tests

    func testRevokedKeyCannotDecrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.revokeKey(in: 100, keyID: "test-key")

        XCTAssertFalse(
            manager.canDecrypt(in: 100, using: "test-key")
        )
    }

    // MARK: - Chat Isolation Tests

    func testSameKeyIDCanExistInDifferentChats() throws {
        let manager = KeyManager()

        try manager.addKey(
            makeKey(chatID: 100, trust: .verified)
        )

        try manager.addKey(
            makeKey(chatID: 200, trust: .pending)
        )

        XCTAssertTrue(
            manager.canEncrypt(in: 100, using: "test-key")
        )

        XCTAssertFalse(
            manager.canEncrypt(in: 200, using: "test-key")
        )
    }

    // MARK: - Verification Tests

    func testPendingKeyBecomesVerified() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())
    
        try manager.markPaired(
            in: 100,
            keyID: "test-key"
        )
    
        try manager.markVerified(
            in: 100,
            keyID: "test-key"
        )
    
        XCTAssertTrue(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testArchivedKeyCannotBeVerified() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.archiveKey(in: 100, keyID: "test-key")

        XCTAssertThrowsError(
            try manager.markVerified(in: 100, keyID: "test-key")
        )
    }

    func testRevokedKeyCannotBeVerified() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.revokeKey(in: 100, keyID: "test-key")

        XCTAssertThrowsError(
            try manager.markVerified(in: 100, keyID: "test-key")
        )
    }

    // MARK: - Pairing Tests

    func testPendingKeyBecomesPaired() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.markPaired(in: 100, keyID: "test-key")

        let key = try manager.key(
            for: 100,
            keyID: "test-key"
        )

        XCTAssertEqual(key.state.trust, .paired)

        XCTAssertFalse(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testPairedKeyBecomesVerified() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.markPaired(in: 100, keyID: "test-key")
        try manager.markVerified(in: 100, keyID: "test-key")

        XCTAssertTrue(
            manager.canEncrypt(in: 100, using: "test-key")
        )
    }

    func testPairedKeyCannotBePairedAgain() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.markPaired(in: 100, keyID: "test-key")

        XCTAssertThrowsError(
            try manager.markPaired(in: 100, keyID: "test-key")
        )
    }
}
