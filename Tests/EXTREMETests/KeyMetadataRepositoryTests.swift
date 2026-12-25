import XCTest
import CryptoKit
@testable import EXTREME

final class KeyMetadataRepositoryTests: XCTestCase {
    private func makeRepository() throws -> (KeyMetadataRepository, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("metadata.json")
        let key = SymmetricKey(data: Data(repeating: 0x7c, count: 32))
        return (try KeyMetadataRepository(fileURL: url, integrityKey: key), url)
    }

    private func makeKey(
        chatID: Int64 = 10,
        keyID: String = "metadata-key",
        trust: KeyTrustState = .pending
    ) -> ManagedKey {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        return ManagedKey(
            chatID: chatID,
            state: KeyState(
                keyID: keyID,
                lifecycle: .active,
                trust: trust,
                createdAt: now,
                updatedAt: now
            ),
            fingerprint: "0123456789ABCDEF"
        )
    }

    func testSavesAndReloadsKeyMetadata() throws {
        let (repository, _) = try makeRepository()
        let key = makeKey(trust: .verified)
        try repository.save(key)
        XCTAssertEqual(try repository.loadAll(), [key])
    }

    func testUpdatesExistingChatAndKeyReference() throws {
        let (repository, _) = try makeRepository()
        try repository.save(makeKey())
        let updated = makeKey(trust: .verified)
        try repository.save(updated)
        XCTAssertEqual(try repository.loadAll(), [updated])
    }

    func testSameKeyIDInDifferentChatsIsIsolated() throws {
        let (repository, _) = try makeRepository()
        let first = makeKey(chatID: 10)
        let second = makeKey(chatID: 20)
        try repository.save(first)
        try repository.save(second)
        let loaded = try repository.loadAll()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertTrue(loaded.contains(first))
        XCTAssertTrue(loaded.contains(second))
    }

    func testDeleteRemovesOnlyMatchingReference() throws {
        let (repository, _) = try makeRepository()
        let first = makeKey(chatID: 10)
        let second = makeKey(chatID: 20)
        try repository.save(first)
        try repository.save(second)
        try repository.delete(reference: ChatKeyReference(chatID: 10, keyID: "metadata-key"))
        XCTAssertEqual(try repository.loadAll(), [second])
    }

    func testTamperedMetadataFailsAuthentication() throws {
        let (repository, url) = try makeRepository()
        try repository.save(makeKey())
        var data = try Data(contentsOf: url)
        data[data.count / 2] ^= 0x01
        try data.write(to: url, options: .atomic)

        XCTAssertThrowsError(try repository.loadAll()) { error in
            XCTAssertEqual(error as? EXTREMEError, .backupIntegrityFailure)
        }
    }
}
