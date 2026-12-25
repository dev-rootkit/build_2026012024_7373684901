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
}
