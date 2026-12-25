import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedKeyRegistrationServiceTests: XCTestCase {
    private func makePairing(chat: TelegramChatIdentity) throws -> ScopedPairingResult {
        let local = Data(repeating: 0x11, count: 32)
        let remote = Data(repeating: 0x22, count: 32)
        let result = try PairingResult(
            pairingID: UUID(),
            sharedKey: SymmetricKey(data: Data(repeating: 0x5a, count: 32)),
            localPublicKey: local,
            remotePublicKey: remote
        )
        return ScopedPairingResult(chat: chat, result: result)
    }

    private func makeManager() throws -> (KeyManager, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let repository = try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x61, count: 32))
        )
        let manager = KeyManager()
        try manager.restoreScoped(from: repository)
        return (manager, directory)
    }

    func testRegistrationStoresPairedKeyButDoesNotEnableEncryption() throws {
        let (manager, _) = try makeManager()
        let serviceName = "com.extreme.tests.\(UUID().uuidString)"
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: serviceName)
        )
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository
        )
        let chat = try TelegramChatIdentity(
            accountID: 100,
            peerNamespace: .user,
            peerID: 200
        )
        let pairing = try makePairing(chat: chat)

        let managed = try service.register(pairing, keyID: "registered-key")

        XCTAssertEqual(managed.state.trust, .paired)
        XCTAssertFalse(manager.canEncrypt(in: chat, using: "registered-key"))
        XCTAssertTrue(manager.canDecrypt(in: chat, using: "registered-key"))

        let loadedSecret = try materialRepository.load(for: managed.reference)
        let expectedSecret = pairing.result.sharedKey.withUnsafeBytes { Data($0) }
        XCTAssertEqual(loadedSecret.withUnsafeBytes { Data($0) }, expectedSecret)

        try manager.markScopedVerified(in: chat, keyID: "registered-key")
        XCTAssertTrue(manager.canEncrypt(in: chat, using: "registered-key"))
        try materialRepository.delete(for: managed.reference)
    }

    func testRegistrationRequiresPersistentScopedMetadata() throws {
        let manager = KeyManager()
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository
        )
        let chat = try TelegramChatIdentity(
            accountID: 1,
            peerNamespace: .user,
            peerID: 2
        )

        XCTAssertThrowsError(
            try service.register(makePairing(chat: chat), keyID: "no-store")
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .persistenceUnavailable)
        }
    }

    func testDuplicateRegistrationDoesNotOverwriteExistingKey() throws {
        let (manager, _) = try makeManager()
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository
        )
        let chat = try TelegramChatIdentity(
            accountID: 8,
            peerNamespace: .channel,
            peerID: 9
        )
        let pairing = try makePairing(chat: chat)
        _ = try service.register(pairing, keyID: "same-key")

        XCTAssertThrowsError(try service.register(pairing, keyID: "same-key"))
        XCTAssertEqual(manager.scopedKeys.count, 1)
    }
}
