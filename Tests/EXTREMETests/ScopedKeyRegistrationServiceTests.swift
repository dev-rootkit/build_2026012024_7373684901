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

    private func makePairingStore(at directory: URL) throws -> ScopedPairingRecordStore {
        try ScopedPairingRecordStore(
            fileURL: directory.appendingPathComponent("pairings-v2.json"),
            keyStore: PairingIntegrityKeyStore(
                service: "com.extreme.tests.\(UUID().uuidString)"
            )
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func testRegistrationStoresPairedKeyButDoesNotEnableEncryption() throws {
        let (manager, directory) = try makeManager()
        let serviceName = "com.extreme.tests.\(UUID().uuidString)"
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: serviceName)
        )
        let pairingStore = try makePairingStore(at: directory)
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository,
            pairingRecordStore: pairingStore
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
        XCTAssertFalse(manager.canDecrypt(in: chat, using: "registered-key"))

        let storedPairings = try pairingStore.loadAll()
        XCTAssertEqual(storedPairings.count, 1)
        XCTAssertEqual(storedPairings[0].pairingID, pairing.conversationID)
        XCTAssertEqual(storedPairings[0].chat, chat)
        XCTAssertEqual(storedPairings[0].keyID, "registered-key")

        let loadedSecret = try materialRepository.load(for: managed.reference)
        let expectedSecret = pairing.result.sharedKey.withUnsafeBytes { Data($0) }
        XCTAssertEqual(loadedSecret.withUnsafeBytes { Data($0) }, expectedSecret)

        let verification = ScopedPairingVerificationService(
            keyManager: manager,
            pairingRecordStore: pairingStore
        )
        XCTAssertThrowsError(
            try verification.verify(
                pairingID: pairing.conversationID,
                in: chat,
                enteredFingerprint: String(repeating: "0", count: 32)
            )
        )
        XCTAssertFalse(manager.canEncrypt(in: chat, using: "registered-key"))

        try verification.verify(
            pairingID: pairing.conversationID,
            in: chat,
            enteredFingerprint: storedPairings[0].fingerprint
        )
        XCTAssertTrue(manager.canEncrypt(in: chat, using: "registered-key"))
        XCTAssertTrue(manager.canDecrypt(in: chat, using: "registered-key"))
        XCTAssertEqual(try pairingStore.loadAll().first?.status, .verified)

        let session = try ScopedConversationSession.open(
            pairingID: pairing.conversationID,
            in: chat,
            pairingRecordStore: pairingStore,
            keyManager: manager,
            materialRepository: materialRepository
        )
        XCTAssertEqual(session.chat, chat)
        XCTAssertEqual(session.conversationID, pairing.conversationID)
        XCTAssertEqual(session.keyID, "registered-key")

        let textService = ProtectedTextMessageService(
            keyAccess: KeyAccessService(
                keyManager: manager,
                materialRepository: materialRepository
            )
        )
        let originalText = "Проверка сессии EXTREME 🔐"
        let protectedText = try textService.protect(
            originalText,
            in: session,
            mode: .encryptedAndCustomEncoded
        )
        XCTAssertEqual(
            try textService.unprotect(protectedText, in: session),
            originalText
        )

        // A replaced Keychain item with the right length must not open a session.
        try materialRepository.save(
            ScopedKeyMaterial(
                reference: managed.reference,
                secret: Data(repeating: 0x7b, count: 32)
            )
        )
        XCTAssertThrowsError(
            try ScopedConversationSession.open(
                pairingID: pairing.conversationID,
                in: chat,
                pairingRecordStore: pairingStore,
                keyManager: manager,
                materialRepository: materialRepository
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotVerified)
        }
        // A session opened before replacement must not keep authorizing access.
        XCTAssertThrowsError(
            try textService.protect(
                originalText,
                in: session,
                mode: .encrypted
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotVerified)
        }
        XCTAssertThrowsError(
            try textService.unprotect(protectedText, in: session)
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotVerified)
        }

        let wrongChat = try TelegramChatIdentity(
            accountID: 999,
            peerNamespace: .user,
            peerID: 200
        )
        XCTAssertThrowsError(
            try ScopedConversationSession.open(
                pairingID: pairing.conversationID,
                in: wrongChat,
                pairingRecordStore: pairingStore,
                keyManager: manager,
                materialRepository: materialRepository
            )
        )
        XCTAssertThrowsError(
            try ScopedConversationSession.open(
                pairingID: UUID(),
                in: chat,
                pairingRecordStore: pairingStore,
                keyManager: manager,
                materialRepository: materialRepository
            )
        )
        try materialRepository.delete(for: managed.reference)
    }

    func testRegistrationRequiresPersistentScopedMetadata() throws {
        let manager = KeyManager()
        let directory = try makeTemporaryDirectory()
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository,
            pairingRecordStore: try makePairingStore(at: directory)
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
        let (manager, directory) = try makeManager()
        let materialRepository = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        let service = ScopedKeyRegistrationService(
            keyManager: manager,
            materialRepository: materialRepository,
            pairingRecordStore: try makePairingStore(at: directory)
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

    func testExistingKeychainItemSurvivesRegistrationAndRestore() throws {
        let (manager, directory) = try makeManager()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        let materials = KeyMaterialRepository(store: store)
        let records = try makePairingStore(at: directory)
        let service = ScopedKeyRegistrationService(
            keyManager: manager, materialRepository: materials, pairingRecordStore: records
        )
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let pairing = try makePairing(chat: chat)
        let id = pairing.conversationID.uuidString.lowercased()
        let material = try pairing.makeKeyMaterial(keyID: id)
        let original = Data(repeating: 0x37, count: 32)
        try store.insert(original, for: material.reference)
        defer { try? store.delete(for: material.reference) }

        XCTAssertThrowsError(try service.register(pairing, keyID: id)) { error in
            XCTAssertEqual(error as? EXTREMEError, .persistenceUnavailable)
        }
        XCTAssertEqual(try store.load(for: material.reference), original)
        XCTAssertTrue(try records.loadAll().isEmpty)

        let paired = try pairing.makeManagedKey(keyID: id)
        var verified = paired.state
        verified.trust = .verified
        let backup = try KeyExportService.ImportedBackup(
            material: material,
            managedKey: ScopedManagedKey(reference: material.reference, state: verified, fingerprint: paired.fingerprint),
            pairingRecord: pairing.makeRecord(keyID: id, status: .verified)
        )
        XCTAssertThrowsError(try service.restore(backup))
        XCTAssertEqual(try store.load(for: material.reference), original)
        XCTAssertTrue(try records.loadAll().isEmpty)
        XCTAssertTrue(manager.scopedKeys.isEmpty)
    }

    func testInterruptedPairingCannotBeOverwrittenByAnotherTranscript() throws {
        let (manager, directory) = try makeManager()
        defer { try? FileManager.default.removeItem(at: directory) }
        let records = try makePairingStore(at: directory)
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let orphan = try makePairing(chat: chat).makeRecord(keyID: "occupied")
        try records.insert(orphan)
        let materials = KeyMaterialRepository(store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)"))
        let service = ScopedKeyRegistrationService(
            keyManager: manager, materialRepository: materials, pairingRecordStore: records
        )
        XCTAssertThrowsError(try service.register(makePairing(chat: chat), keyID: "occupied"))
        XCTAssertEqual(try records.loadAll(), [orphan])
        XCTAssertTrue(manager.scopedKeys.isEmpty)
    }

    func testVerificationFailureLeavesKeyDisabledAndRetryable() throws {
        let (manager, directory) = try makeManager()
        defer { try? FileManager.default.removeItem(at: directory) }
        let records = try makePairingStore(at: directory)
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let pairing = try makePairing(chat: chat)
        let key = try pairing.makeManagedKey(keyID: "retry")
        let record = try pairing.makeRecord(keyID: "retry")
        try manager.addScopedKey(key)
        try records.insert(record)
        let verification = ScopedPairingVerificationService(keyManager: manager, pairingRecordStore: records)
        let url = directory.appendingPathComponent("metadata-v2.json")
        let original = try Data(contentsOf: url)
        try Data([0]).write(to: url, options: .atomic)
        func verify() throws {
            try verification.verify(pairingID: record.pairingID, in: chat, enteredFingerprint: record.fingerprint)
        }
        XCTAssertThrowsError(try verify())
        XCTAssertEqual(try records.loadAll().first?.status, .verified)
        XCTAssertFalse(manager.canEncrypt(in: chat, using: "retry"))
        XCTAssertFalse(manager.canDecrypt(in: chat, using: "retry"))
        try original.write(to: url, options: .atomic)
        try verify()
        try verify()
        XCTAssertTrue(manager.canEncrypt(in: chat, using: "retry"))
        XCTAssertEqual(try records.loadAll().count, 1)
    }

    func testStaleManagerCannotReplaceRevokedMetadata() throws {
        let (manager, directory) = try makeManager()
        defer { try? FileManager.default.removeItem(at: directory) }
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let key = try makePairing(chat: chat).makeManagedKey(keyID: "existing")
        try manager.addScopedKey(key)
        let repository = try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x61, count: 32))
        )
        let other = KeyManager()
        try other.restoreScoped(from: repository)
        try other.revokeScopedKey(in: chat, keyID: "existing")
        XCTAssertThrowsError(try manager.markScopedVerified(in: chat, keyID: "existing"))
        XCTAssertFalse(manager.canEncrypt(in: chat, using: "existing"))
        XCTAssertEqual(try repository.loadAll().first?.state.lifecycle, .revoked)
    }

    func testRollbackDoesNotRemoveUpdatedRecord() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let records = try makePairingStore(at: directory)
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let original = try makePairing(chat: chat).makeRecord(keyID: "changed")
        try records.insert(original)
        var updated = original
        updated.status = .verified
        try records.replace(original, with: updated)
        XCTAssertThrowsError(try records.rollbackInsertion(original))
        XCTAssertEqual(try records.loadAll(), [updated])
    }
}
