import XCTest
@testable import EXTREME

final class ScopedPairingRecordStoreTests: XCTestCase {
    private func makeStore() throws -> (ScopedPairingRecordStore, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("scoped-pairings-v2.json")
        let keyStore = PairingIntegrityKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        return (try ScopedPairingRecordStore(fileURL: url, keyStore: keyStore), url)
    }

    private func makeRecord(
        pairingID: UUID = UUID(),
        accountID: Int64 = 10,
        namespace: TelegramPeerNamespace = .user,
        peerID: Int64 = 99,
        status: PairingStatus = .pending
    ) throws -> ScopedPairingRecord {
        let local = Data(repeating: 0x11, count: 32)
        let remote = Data(repeating: 0x22, count: 32)
        let chat = try TelegramChatIdentity(
            accountID: accountID,
            peerNamespace: namespace,
            peerID: peerID
        )
        return try ScopedPairingRecord(
            pairingID: pairingID,
            chat: chat,
            keyID: "scoped-pairing-key",
            localPublicKey: local,
            remotePublicKey: remote,
            fingerprint: PairingFingerprint.generate(
                pairingID: pairingID,
                publicKeyA: local,
                publicKeyB: remote
            ),
            status: status
        )
    }

    func testScopedPairingRecordRoundTrips() throws {
        let (store, _) = try makeStore()
        let record = try makeRecord()
        try store.save(record)
        XCTAssertEqual(try store.loadAll(), [record])
    }

    func testSamePeerIsolatedAcrossAccountsAndNamespaces() throws {
        let (store, _) = try makeStore()
        let userA = try makeRecord(accountID: 10)
        let userB = try makeRecord(accountID: 20)
        let channel = try makeRecord(namespace: .channel)
        try store.save(userA)
        try store.save(userB)
        try store.save(channel)

        let loaded = try store.loadAll()
        XCTAssertEqual(loaded.count, 3)
        XCTAssertTrue(loaded.contains(userA))
        XCTAssertTrue(loaded.contains(userB))
        XCTAssertTrue(loaded.contains(channel))
    }

    func testSavingSamePairingUpdatesRecord() throws {
        let (store, _) = try makeStore()
        let original = try makeRecord()
        try store.save(original)
        var updated = original
        updated.status = .verified
        updated.updatedAt = Date()
        try store.save(updated)

        XCTAssertEqual(try store.loadAll(), [updated])
    }

    func testDeleteRemovesOnlySelectedPairing() throws {
        let (store, _) = try makeStore()
        let first = try makeRecord()
        let second = try makeRecord()
        try store.save(first)
        try store.save(second)
        try store.delete(pairingID: first.pairingID)

        XCTAssertEqual(try store.loadAll(), [second])
    }

    func testTamperedPairingMetadataFailsAuthentication() throws {
        let (store, url) = try makeStore()
        try store.save(makeRecord())
        var data = try Data(contentsOf: url)
        data[data.count / 2] ^= 0x01
        try data.write(to: url, options: .atomic)

        XCTAssertThrowsError(try store.loadAll()) { error in
            XCTAssertEqual(error as? EXTREMEError, .backupIntegrityFailure)
        }
    }
}
