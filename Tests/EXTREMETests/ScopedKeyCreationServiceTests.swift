import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedKeyCreationServiceTests: XCTestCase {
    func testCreatesPendingScopedKeyAndStoresSecretMaterial() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let metadata = try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x71, count: 32))
        )
        let keychainService = "com.extreme.tests.\(UUID().uuidString)"
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: keychainService)
        )
        let manager = KeyManager()
        try manager.restoreScoped(from: metadata)
        let chat = try TelegramChatIdentity(
            accountID: 555,
            peerNamespace: .user,
            peerID: 777
        )
        let service = ScopedKeyCreationService(
            keyManager: manager,
            repository: materialRepository
        )

        let created = try service.createPendingKey(for: chat)
        defer { try? materialRepository.delete(for: created.reference) }

        XCTAssertEqual(created.state.trust, .pending)
        XCTAssertEqual(created.state.lifecycle, .active)
        XCTAssertEqual(created.fingerprint.utf8.count, 64)
        XCTAssertFalse(manager.canEncrypt(in: chat, using: created.reference.keyID))
        XCTAssertEqual(
            try manager.scopedKey(for: chat, keyID: created.reference.keyID),
            created
        )

        let loadedSecret = try materialRepository.load(for: created.reference)
        let secretData = loadedSecret.withUnsafeBytes { Data($0) }
        XCTAssertEqual(
            SHA256.hash(data: secretData).map { String(format: "%02X", $0) }.joined(),
            created.fingerprint
        )
    }

    func testCreationRequiresRestoredScopedMetadataStore() throws {
        let manager = KeyManager()
        let service = ScopedKeyCreationService(
            keyManager: manager,
            repository: KeyMaterialRepository(
                store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
            )
        )
        let chat = try TelegramChatIdentity(
            accountID: 555,
            peerNamespace: .user,
            peerID: 777
        )

        XCTAssertThrowsError(try service.createPendingKey(for: chat)) { error in
            XCTAssertEqual(error as? EXTREMEError, .persistenceUnavailable)
        }
    }
}
