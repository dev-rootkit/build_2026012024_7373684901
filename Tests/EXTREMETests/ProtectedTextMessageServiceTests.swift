import XCTest
import CryptoKit
@testable import EXTREME

final class ProtectedTextMessageServiceTests: XCTestCase {
    private struct Fixture {
        let service: ProtectedTextMessageService
        let materials: KeyMaterialRepository
        let reference: ChatKeyReference
    }

    private func makeFixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let metadata = try KeyMetadataRepository(
            fileURL: directory.appendingPathComponent("metadata.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x31, count: 32))
        )
        let manager = KeyManager()
        try manager.restore(from: metadata)

        let reference = try ChatKeyReference(chatID: 501, keyID: "roundtrip-key")
        let now = Date()
        try manager.addKey(
            ManagedKey(
                chatID: 501,
                state: KeyState(
                    keyID: "roundtrip-key",
                    lifecycle: .active,
                    trust: .verified,
                    createdAt: now,
                    updatedAt: now
                ),
                fingerprint: String(repeating: "B", count: 64)
            )
        )

        let materials = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        try materials.save(
            KeyMaterial(reference: reference, secret: Data(repeating: 0x5c, count: 32))
        )
        let access = KeyAccessService(
            keyManager: manager,
            materialRepository: materials
        )
        return Fixture(
            service: ProtectedTextMessageService(keyAccess: access),
            materials: materials,
            reference: reference
        )
    }

    func testEncryptedTextRoundTrips() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        let original = "Привет, EXTREME 👋"
        let protected = try fixture.service.protect(
            original,
            chatID: 501,
            keyID: "roundtrip-key",
            mode: .encrypted
        )
        XCTAssertTrue(protected.hasPrefix("EXTREME1:"))
        XCTAssertNotEqual(protected, original)

        let restored = try fixture.service.unprotect(
            protected,
            chatID: 501,
            keyID: "roundtrip-key"
        )
        XCTAssertEqual(restored, original)
    }

    func testEncryptedAndCustomEncodedTextRoundTrips() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        let original = "Текст на русском — привет"
        let protected = try fixture.service.protect(
            original,
            chatID: 501,
            keyID: "roundtrip-key",
            mode: .encryptedAndCustomEncoded
        )
        let restored = try fixture.service.unprotect(
            protected,
            chatID: 501,
            keyID: "roundtrip-key"
        )
        XCTAssertEqual(restored, original)
    }

    func testEnvelopeCannotBeMovedToAnotherChat() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        let protected = try fixture.service.protect(
            "chat-bound",
            chatID: 501,
            keyID: "roundtrip-key",
            mode: .encrypted
        )
        XCTAssertThrowsError(
            try fixture.service.unprotect(
                protected,
                chatID: 502,
                keyID: "roundtrip-key"
            )
        )
    }



    func testModifiedCiphertextFailsAuthentication() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        let protected = try fixture.service.protect(
            "authenticated-content",
            chatID: 501,
            keyID: "roundtrip-key",
            mode: .encrypted
        )
        let prefix = "EXTREME1:"
        let encoded = String(protected.dropFirst(prefix.count))
        var bytes = [UInt8](try XCTUnwrap(Data(base64Encoded: encoded)))
        // Flip a byte inside ciphertext, leaving the envelope structure valid.
        let ciphertextStart = 7 + 1 + 1 + 2 + "roundtrip-key".utf8.count + 12 + 4
        bytes[ciphertextStart] ^= 0x01
        let modified = prefix + Data(bytes).base64EncodedString()

        XCTAssertThrowsError(
            try fixture.service.unprotect(
                modified,
                chatID: 501,
                keyID: "roundtrip-key"
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .authenticationFailed)
        }
    }

    func testWrongKeyIdentifierIsRejected() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        let protected = try fixture.service.protect(
            "key-bound-content",
            chatID: 501,
            keyID: "roundtrip-key",
            mode: .encrypted
        )
        XCTAssertThrowsError(
            try fixture.service.unprotect(
                protected,
                chatID: 501,
                keyID: "another-key"
            )
        )
    }

    func testOversizedPlaintextIsRejectedBeforeTransportEncoding() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        XCTAssertThrowsError(
            try fixture.service.protect(
                String(repeating: "A", count: 3073),
                chatID: 501,
                keyID: "roundtrip-key",
                mode: .encrypted
            )
        )
    }

    func testProtectedTransportEnforcesTelegramTextLimit() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        XCTAssertThrowsError(
            try fixture.service.protect(
                String(repeating: "A", count: 5000),
                chatID: 501,
                keyID: "roundtrip-key",
                mode: .encrypted
            )
        )
    }

    func testTransportRejectsNonCanonicalBase64() throws {
        let fixture = try makeFixture()
        defer { try? fixture.materials.delete(for: fixture.reference) }

        XCTAssertThrowsError(
            try fixture.service.unprotect(
                "EXTREME1:not*base64",
                chatID: 501,
                keyID: "roundtrip-key"
            )
        )
    }

    func testCompositeIdentityTextRoundTripsAndBindsAccountAndNamespace() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let metadata = try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("scoped-metadata-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x41, count: 32))
        )
        let manager = KeyManager()
        try manager.restoreScoped(from: metadata)

        let chatA = try TelegramChatIdentity(
            accountID: 1001,
            peerNamespace: .user,
            peerID: 77
        )
        let chatB = try TelegramChatIdentity(
            accountID: 2002,
            peerNamespace: .user,
            peerID: 77
        )
        let channel = try TelegramChatIdentity(
            accountID: 1001,
            peerNamespace: .channel,
            peerID: 77
        )
        let conversationID = UUID()
        let keyID = "composite-roundtrip"
        let secret = Data(repeating: 0x5c, count: 32)
        let secretFingerprint = SHA256.hash(data: secret)
            .map { String(format: "%02X", $0) }
            .joined()
        let now = Date()

        for chat in [chatA, chatB] {
            let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
            try manager.addScopedKey(
                ScopedManagedKey(
                    reference: reference,
                    state: KeyState(
                        keyID: keyID,
                        lifecycle: .active,
                        trust: .verified,
                        createdAt: now,
                        updatedAt: now
                    ),
                    fingerprint: secretFingerprint
                )
            )
        }

        let materials = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        for chat in [chatA, chatB] {
            let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
            try materials.save(ScopedKeyMaterial(reference: reference, secret: secret))
        }
        defer {
            for chat in [chatA, chatB, channel] {
                if let reference = try? ScopedChatKeyReference(chat: chat, keyID: keyID) {
                    try? materials.delete(for: reference)
                }
            }
        }

        let service = ProtectedTextMessageService(
            keyAccess: KeyAccessService(
                keyManager: manager,
                materialRepository: materials
            )
        )
        let original = "Scoped identity — привет 👋"
        let protected = try service.protect(
            original,
            chat: chatA,
            conversationID: conversationID,
            keyID: keyID,
            mode: .encryptedAndCustomEncoded
        )

        XCTAssertEqual(
            try service.unprotect(
                protected,
                chat: chatA,
                conversationID: conversationID,
                keyID: keyID
            ),
            original
        )
        // The recipient has a different local Telegram account/peer identity,
        // but the shared pairing UUID binds both ends to the same conversation.
        XCTAssertEqual(
            try service.unprotect(
                protected,
                chat: chatB,
                conversationID: conversationID,
                keyID: keyID
            ),
            original
        )
        XCTAssertThrowsError(
            try service.unprotect(
                protected,
                chat: chatA,
                conversationID: UUID(),
                keyID: keyID
            )
        )
        XCTAssertThrowsError(
            try service.unprotect(
                protected,
                chat: channel,
                conversationID: conversationID,
                keyID: keyID
            )
        )
    }

    func testCompositeIdentityRequiresVerifiedScopedKey() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let metadata = try ScopedKeyMetadataRepository(
            fileURL: directory.appendingPathComponent("scoped-metadata-v2.json"),
            integrityKey: SymmetricKey(data: Data(repeating: 0x42, count: 32))
        )
        let manager = KeyManager()
        try manager.restoreScoped(from: metadata)
        let chat = try TelegramChatIdentity(
            accountID: 303,
            peerNamespace: .legacyGroup,
            peerID: 404
        )
        let reference = try ScopedChatKeyReference(chat: chat, keyID: "pending-key")
        let now = Date()
        try manager.addScopedKey(
            ScopedManagedKey(
                reference: reference,
                state: KeyState(
                    keyID: "pending-key",
                    lifecycle: .active,
                    trust: .paired,
                    createdAt: now,
                    updatedAt: now
                ),
                fingerprint: String(repeating: "C", count: 64)
            )
        )
        let materials = KeyMaterialRepository(
            store: KeychainKeyStore(service: "com.extreme.tests.\(UUID().uuidString)")
        )
        try materials.save(
            ScopedKeyMaterial(
                reference: reference,
                secret: Data(repeating: 0x2a, count: 32)
            )
        )
        defer { try? materials.delete(for: reference) }

        let service = ProtectedTextMessageService(
            keyAccess: KeyAccessService(
                keyManager: manager,
                materialRepository: materials
            )
        )
        XCTAssertThrowsError(
            try service.protect(
                "not-yet-verified",
                chat: chat,
                conversationID: UUID(),
                keyID: "pending-key",
                mode: .encrypted
            )
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotVerified)
        }
    }

}
