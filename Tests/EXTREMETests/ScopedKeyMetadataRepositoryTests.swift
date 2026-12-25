import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedKeyMetadataRepositoryTests: XCTestCase {
    private func makeRepository() throws -> (ScopedKeyMetadataRepository, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("scoped-metadata-v2.json")
        let key = SymmetricKey(data: Data(repeating: 0x6d, count: 32))
        return (
            try ScopedKeyMetadataRepository(fileURL: url, integrityKey: key),
            url
        )
    }

    private func makeKey(
        accountID: Int64 = 1001,
        namespace: TelegramPeerNamespace = .user,
        peerID: Int64 = 42,
        keyID: String = "scoped-key",
        trust: KeyTrustState = .pending
    ) throws -> ScopedManagedKey {
        let chat = try TelegramChatIdentity(
            accountID: accountID,
            peerNamespace: namespace,
            peerID: peerID
        )
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let state = KeyState(
            keyID: keyID,
            lifecycle: .active,
            trust: trust,
            createdAt: now,
            updatedAt: now
        )
        return try ScopedManagedKey(
            reference: reference,
            state: state,
            fingerprint: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
        )
    }

    func testSavesAndRestoresVersionedScopedMetadata() throws {
        let (repository, _) = try makeRepository()
        let key = try makeKey(trust: .verified)

        try repository.save(key)

        XCTAssertEqual(try repository.loadAll(), [key])
    }

    func testSamePeerAndKeyIDAreSeparatedAcrossAccountsAndNamespaces() throws {
        let (repository, _) = try makeRepository()
        let userAccountA = try makeKey(accountID: 1001)
        let userAccountB = try makeKey(accountID: 1002)
        let channelAccountA = try makeKey(namespace: .channel)

        try repository.save(userAccountA)
        try repository.save(userAccountB)
        try repository.save(channelAccountA)

        let loaded = try repository.loadAll()
        XCTAssertEqual(loaded.count, 3)
        XCTAssertTrue(loaded.contains(userAccountA))
        XCTAssertTrue(loaded.contains(userAccountB))
        XCTAssertTrue(loaded.contains(channelAccountA))
    }

    func testSaveUpdatesOnlyExactCompositeReference() throws {
        let (repository, _) = try makeRepository()
        let first = try makeKey(accountID: 1001)
        let second = try makeKey(accountID: 1002)
        try repository.save(first)
        try repository.save(second)

        let updated = try makeKey(accountID: 1001, trust: .verified)
        try repository.save(updated)

        let loaded = try repository.loadAll()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertTrue(loaded.contains(updated))
        XCTAssertTrue(loaded.contains(second))
    }

    func testDeleteRemovesOnlyExactCompositeReference() throws {
        let (repository, _) = try makeRepository()
        let first = try makeKey(accountID: 1001)
        let second = try makeKey(accountID: 1002)
        try repository.save(first)
        try repository.save(second)

        try repository.delete(reference: first.reference)

        XCTAssertEqual(try repository.loadAll(), [second])
    }

    func testTamperedScopedMetadataFailsAuthentication() throws {
        let (repository, url) = try makeRepository()
        try repository.save(makeKey())

        var data = try Data(contentsOf: url)
        data[data.count / 2] ^= 0x01
        try data.write(to: url, options: .atomic)

        XCTAssertThrowsError(try repository.loadAll()) { error in
            XCTAssertEqual(error as? EXTREMEError, .backupIntegrityFailure)
        }
    }

    func testInvalidFingerprintIsRejected() throws {
        let chat = try TelegramChatIdentity(
            accountID: 1001,
            peerNamespace: .user,
            peerID: 42
        )
        let reference = try ScopedChatKeyReference(chat: chat, keyID: "scoped-key")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let state = KeyState(
            keyID: "scoped-key",
            lifecycle: .active,
            trust: .pending,
            createdAt: now,
            updatedAt: now
        )

        XCTAssertThrowsError(
            try ScopedManagedKey(
                reference: reference,
                state: state,
                fingerprint: "not-a-fingerprint"
            )
        )
    }
}
