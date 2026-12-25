import XCTest
import CryptoKit
@testable import EXTREME

final class ScopedKeyMaterialTests: XCTestCase {
    private func keyData(_ key: SymmetricKey) -> Data {
        key.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else {
                return Data()
            }
            return Data(bytes: baseAddress, count: bytes.count)
        }
    }

    func testScopedKeychainEntriesAreSeparatedByAccountAndPeerNamespace() throws {
        let service = "com.extreme.tests.scoped.\(UUID().uuidString)"
        let store = KeychainKeyStore(service: service)
        let repository = KeyMaterialRepository(store: store)

        let accountA = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let accountB = try TelegramChatIdentity(
            accountID: 1002, peerNamespace: .user, peerID: 42
        )
        let channel = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .channel, peerID: 42
        )

        let referenceA = try ScopedChatKeyReference(chat: accountA, keyID: "shared-key-id")
        let referenceB = try ScopedChatKeyReference(chat: accountB, keyID: "shared-key-id")
        let referenceChannel = try ScopedChatKeyReference(chat: channel, keyID: "shared-key-id")
        let references = [referenceA, referenceB, referenceChannel]
        defer {
            references.forEach { try? repository.delete(for: $0) }
        }

        let secretA = Data(repeating: 0x11, count: 32)
        let secretB = Data(repeating: 0x22, count: 32)
        let secretChannel = Data(repeating: 0x33, count: 32)

        try repository.save(ScopedKeyMaterial(reference: referenceA, secret: secretA))
        try repository.save(ScopedKeyMaterial(reference: referenceB, secret: secretB))
        try repository.save(ScopedKeyMaterial(reference: referenceChannel, secret: secretChannel))

        XCTAssertEqual(
            keyData(try repository.load(for: referenceA)),
            secretA
        )
        XCTAssertEqual(
            keyData(try repository.load(for: referenceB)),
            secretB
        )
        XCTAssertEqual(
            keyData(try repository.load(for: referenceChannel)),
            secretChannel
        )
    }

    func testScopedAndLegacyKeychainNamespacesDoNotOverlap() throws {
        let service = "com.extreme.tests.namespace.\(UUID().uuidString)"
        let store = KeychainKeyStore(service: service)
        let repository = KeyMaterialRepository(store: store)

        let legacy = try ChatKeyReference(chatID: 42, keyID: "same-key-id")
        let identity = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let scoped = try ScopedChatKeyReference(chat: identity, keyID: "same-key-id")
        defer {
            try? repository.delete(for: legacy)
            try? repository.delete(for: scoped)
        }

        let legacySecret = Data(repeating: 0x44, count: 32)
        let scopedSecret = Data(repeating: 0x55, count: 32)

        try repository.save(KeyMaterial(reference: legacy, secret: legacySecret))
        try repository.save(ScopedKeyMaterial(reference: scoped, secret: scopedSecret))

        XCTAssertEqual(
            keyData(try repository.load(for: legacy)),
            legacySecret
        )
        XCTAssertEqual(
            keyData(try repository.load(for: scoped)),
            scopedSecret
        )
    }

    func testScopedKeyMaterialRejectsInvalidSecretLength() throws {
        let identity = try TelegramChatIdentity(
            accountID: 1001, peerNamespace: .user, peerID: 42
        )
        let reference = try ScopedChatKeyReference(chat: identity, keyID: "key")
        XCTAssertThrowsError(
            try ScopedKeyMaterial(reference: reference, secret: Data(repeating: 0, count: 31))
        )
    }
}
