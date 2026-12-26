import XCTest
import CryptoKit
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

    func testRevokedVerifiedKeyRemainsDecryptOnly() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey(trust: .verified))

        try manager.revokeKey(in: 100, keyID: "test-key")

        XCTAssertFalse(manager.canEncrypt(in: 100, using: "test-key"))
        XCTAssertTrue(manager.canDecrypt(in: 100, using: "test-key"))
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
    func testManagerRestoresAndPersistsTrustState() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let metadataURL = directory.appendingPathComponent("metadata.json")
        let integrityKey = SymmetricKey(data: Data(repeating: 0x6d, count: 32))
        let repository = try KeyMetadataRepository(
            fileURL: metadataURL,
            integrityKey: integrityKey
        )

        let firstManager = KeyManager()
        try firstManager.restore(from: repository)
        try firstManager.addKey(makeKey())
        try firstManager.markPaired(in: 100, keyID: "test-key")
        try firstManager.markVerified(in: 100, keyID: "test-key")

        let relaunchedManager = KeyManager()
        try relaunchedManager.restore(from: repository)

        XCTAssertTrue(relaunchedManager.canEncrypt(in: 100, using: "test-key"))
        XCTAssertEqual(
            try relaunchedManager.key(for: 100, keyID: "test-key").state.trust,
            .verified
        )
    }

    func testManagerDoesNotEnableEncryptionForUnverifiedRestoredKey() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let repository = try KeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x4a, count: 32))
        )

        let original = KeyManager()
        try original.restore(from: repository)
        try original.addKey(makeKey(trust: .pending))

        let restored = KeyManager()
        try restored.restore(from: repository)
        XCTAssertFalse(restored.canEncrypt(in: 100, using: "test-key"))
    }

}
