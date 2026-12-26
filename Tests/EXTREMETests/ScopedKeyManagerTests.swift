import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedKeyManagerTests: XCTestCase {
    private func makeRepository() throws -> ScopedKeyMetadataRepository {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("scoped-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x31, count: 32))
        )
    }

    private func makeIdentity(
        accountID: Int64 = 10,
        namespace: TelegramPeerNamespace = .user,
        peerID: Int64 = 99
    ) throws -> TelegramChatIdentity {
        try TelegramChatIdentity(
            accountID: accountID,
            peerNamespace: namespace,
            peerID: peerID
        )
    }

    private func makeKey(
        chat: TelegramChatIdentity,
        keyID: String = "same-key",
        trust: KeyTrustState = .pending
    ) throws -> ScopedManagedKey {
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        return try ScopedManagedKey(
            reference: reference,
            state: KeyState(
                keyID: keyID,
                lifecycle: .active,
                trust: trust,
                createdAt: now,
                updatedAt: now
            ),
            fingerprint: "1234567890ABCDEF1234567890ABCDEF1234567890ABCDEF1234567890ABCDEF"
        )
    }

    func testScopedManagerRequiresPersistentRepositoryBeforeAddingKey() throws {
        let manager = KeyManager()
        let key = try makeKey(chat: makeIdentity())
        XCTAssertThrowsError(try manager.addScopedKey(key)) { error in
            XCTAssertEqual(error as? EXTREMEError, .persistenceUnavailable)
        }
    }

    func testScopedKeysAreIsolatedByAccountAndPeerNamespace() throws {
        let manager = KeyManager()
        try manager.restoreScoped(from: makeRepository())
        let userA = try makeIdentity(accountID: 10)
        let userB = try makeIdentity(accountID: 20)
        let channelA = try makeIdentity(namespace: .channel)

        try manager.addScopedKey(makeKey(chat: userA, trust: .verified))
        try manager.addScopedKey(makeKey(chat: userB, trust: .pending))
        try manager.addScopedKey(makeKey(chat: channelA, trust: .verified))

        XCTAssertTrue(manager.canEncrypt(in: userA, using: "same-key"))
        XCTAssertFalse(manager.canEncrypt(in: userB, using: "same-key"))
        XCTAssertTrue(manager.canEncrypt(in: channelA, using: "same-key"))
        XCTAssertFalse(manager.canEncrypt(in: try makeIdentity(accountID: 30), using: "same-key"))
    }

    func testScopedPairingRequiresVerificationBeforeEncryption() throws {
        let manager = KeyManager()
        try manager.restoreScoped(from: makeRepository())
        let chat = try makeIdentity()
        try manager.addScopedKey(makeKey(chat: chat))

        XCTAssertFalse(manager.canEncrypt(in: chat, using: "same-key"))
        XCTAssertFalse(manager.canDecrypt(in: chat, using: "same-key"))
        try manager.markScopedPaired(in: chat, keyID: "same-key")
        XCTAssertFalse(manager.canEncrypt(in: chat, using: "same-key"))
        try manager.markScopedVerified(in: chat, keyID: "same-key")
        XCTAssertTrue(manager.canEncrypt(in: chat, using: "same-key"))
    }

    func testArchivedScopedKeyCanDecryptButCannotEncrypt() throws {
        let manager = KeyManager()
        try manager.restoreScoped(from: makeRepository())
        let chat = try makeIdentity()
        try manager.addScopedKey(makeKey(chat: chat, trust: .verified))

        try manager.archiveScopedKey(in: chat, keyID: "same-key")

        XCTAssertFalse(manager.canEncrypt(in: chat, using: "same-key"))
        XCTAssertTrue(manager.canDecrypt(in: chat, using: "same-key"))
    }

    func testRevokedScopedKeyRemainsDecryptOnly() throws {
        let manager = KeyManager()
        try manager.restoreScoped(from: makeRepository())
        let chat = try makeIdentity()
        try manager.addScopedKey(makeKey(chat: chat, trust: .verified))

        try manager.revokeScopedKey(in: chat, keyID: "same-key")

        XCTAssertFalse(manager.canEncrypt(in: chat, using: "same-key"))
        XCTAssertTrue(manager.canDecrypt(in: chat, using: "same-key"))
    }

    func testScopedManagerRestoresTrustAndLifecycleState() throws {
        let repository = try makeRepository()
        let chat = try makeIdentity()
        let manager = KeyManager()
        try manager.restoreScoped(from: repository)
        try manager.addScopedKey(makeKey(chat: chat))
        try manager.markScopedPaired(in: chat, keyID: "same-key")
        try manager.markScopedVerified(in: chat, keyID: "same-key")
        try manager.archiveScopedKey(in: chat, keyID: "same-key")

        let relaunched = KeyManager()
        try relaunched.restoreScoped(from: repository)

        XCTAssertFalse(relaunched.canEncrypt(in: chat, using: "same-key"))
        XCTAssertTrue(relaunched.canDecrypt(in: chat, using: "same-key"))
        XCTAssertEqual(
            try relaunched.scopedKey(for: chat, keyID: "same-key").state.lifecycle,
            .archived
        )
        XCTAssertEqual(
            try relaunched.scopedKey(for: chat, keyID: "same-key").state.trust,
            .verified
        )
    }

    func testExplicitScopedKeyRemovalDeletesArchivedMetadata() throws {
        let repository = try makeRepository()
        let manager = KeyManager()
        try manager.restoreScoped(from: repository)
        let chat = try makeIdentity()
        let key = try makeKey(chat: chat, trust: .verified)
        try manager.addScopedKey(key)
        try manager.archiveScopedKey(in: chat, keyID: "same-key")

        XCTAssertTrue(manager.canDecrypt(in: chat, using: "same-key"))
        try manager.removeScopedKey(key.reference)

        XCTAssertFalse(manager.canDecrypt(in: chat, using: "same-key"))
        XCTAssertTrue(try repository.loadAll().isEmpty)
    }

    func testFailedPersistenceDoesNotMutateInMemoryScopedState() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("not-a-directory")
        try Data("block".utf8).write(to: fileURL)
        let repository = try ScopedKeyMetadataRepository(
            fileURL: fileURL.appendingPathComponent("metadata.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x52, count: 32))
        )
        let manager = KeyManager()
        try manager.restoreScoped(from: repository)
        let chat = try makeIdentity()
        let key = try makeKey(chat: chat)

        XCTAssertThrowsError(try manager.addScopedKey(key))
        XCTAssertNil(manager.scopedKeys[key.reference])
    }
}
