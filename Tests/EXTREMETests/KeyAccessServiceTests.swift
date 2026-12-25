import XCTest
import CryptoKit
@testable import EXTREME

final class KeyAccessServiceTests: XCTestCase {
    private func makeManager(trust: KeyTrustState, lifecycle: KeyLifecycleState = .active) throws -> KeyManager {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let repository = try KeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x71, count: 32))
        )
        let manager = KeyManager()
        try manager.restore(from: repository)
        let now = Date()
        try manager.addKey(
            ManagedKey(
                chatID: 55,
                state: KeyState(
                    keyID: "access-test",
                    lifecycle: lifecycle,
                    trust: trust,
                    createdAt: now,
                    updatedAt: now
                ),
                fingerprint: String(repeating: "A", count: 64)
            )
        )
        return manager
    }

    private func makeMaterialRepository() -> (KeyMaterialRepository, ChatKeyReference) {
        let service = "com.extreme.tests.\(UUID().uuidString)"
        let store = KeychainKeyStore(service: service)
        return (
            KeyMaterialRepository(store: store),
            try! ChatKeyReference(chatID: 55, keyID: "access-test")
        )
    }

    func testPendingKeyCannotBeLoadedForEncryption() throws {
        let manager = try makeManager(trust: .pending)
        let (materials, _) = makeMaterialRepository()
        let access = KeyAccessService(keyManager: manager, materialRepository: materials)

        XCTAssertThrowsError(try access.encryptionKey(for: 55, keyID: "access-test")) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotVerified)
        }
    }

    func testVerifiedKeyStillRequiresKeychainMaterial() throws {
        let manager = try makeManager(trust: .verified)
        let (materials, _) = makeMaterialRepository()
        let access = KeyAccessService(keyManager: manager, materialRepository: materials)

        XCTAssertThrowsError(try access.encryptionKey(for: 55, keyID: "access-test"))
    }

    func testVerifiedKeyCanLoadEncryptionMaterial() throws {
        let manager = try makeManager(trust: .verified)
        let (materials, reference) = makeMaterialRepository()
        let material = try KeyMaterial(
            reference: reference,
            secret: Data(repeating: 0x39, count: 32)
        )
        try materials.save(material)
        defer { try? materials.delete(for: reference) }

        let access = KeyAccessService(keyManager: manager, materialRepository: materials)
        XCTAssertNoThrow(try access.encryptionKey(for: 55, keyID: "access-test"))
    }

    func testArchivedKeyCanLoadMaterialForDecryptionButNotEncryption() throws {
        let manager = try makeManager(trust: .verified)
        try manager.archiveKey(in: 55, keyID: "access-test")
        let (materials, reference) = makeMaterialRepository()
        try materials.save(
            KeyMaterial(reference: reference, secret: Data(repeating: 0x42, count: 32))
        )
        defer { try? materials.delete(for: reference) }

        let access = KeyAccessService(keyManager: manager, materialRepository: materials)
        XCTAssertThrowsError(try access.encryptionKey(for: 55, keyID: "access-test"))
        XCTAssertNoThrow(try access.decryptionKey(for: 55, keyID: "access-test"))
    }
}
