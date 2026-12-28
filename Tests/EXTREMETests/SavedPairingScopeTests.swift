import Foundation
import XCTest
@testable import EXTREME

final class SavedPairingScopeTests: XCTestCase {
    private func fixture(
        _ chat: TelegramChatIdentity, id: String = "shared-label",
        status: PairingStatus = .verified, trust: KeyTrustState = .verified,
        lifecycle: KeyLifecycleState = .active
    ) throws -> (ScopedPairingRecord, ScopedManagedKey) {
        let uuid = UUID()
        let first = Data(repeating: 1, count: 32)
        let second = Data(repeating: 2, count: 32)
        let fingerprint = try PairingFingerprint.generate(
            pairingID: uuid, publicKeyA: first, publicKeyB: second
        )
        let record = try ScopedPairingRecord(
            pairingID: uuid, chat: chat, keyID: id, localPublicKey: first,
            remotePublicKey: second, fingerprint: fingerprint, status: status
        )
        let now = Date()
        let key = try ScopedManagedKey(
            reference: ScopedChatKeyReference(chat: chat, keyID: id),
            state: KeyState(keyID: id, lifecycle: lifecycle, trust: trust, createdAt: now, updatedAt: now),
            fingerprint: String(repeating: "A", count: 64)
        )
        return (record, key)
    }

    func testSameKeyLabelDoesNotCrossScopes() throws {
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let (record, key) = try fixture(chat)
        let others = [
            try TelegramChatIdentity(accountID: 3, peerNamespace: .user, peerID: 2),
            try TelegramChatIdentity(accountID: 1, peerNamespace: .channel, peerID: 2),
            try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 3)
        ]
        for other in others {
            let (foreign, otherKey) = try fixture(other)
            let keys = [key.reference: key, otherKey.reference: otherKey]
            let list = try EXTREMESavedPairing.candidates(in: chat, records: [foreign, record], keys: keys)
            XCTAssertEqual(list.map { $0.pairingID }, [record.pairingID])
            XCTAssertEqual(list.first?.fingerprint, record.fingerprint)
            XCTAssertTrue(try EXTREMESavedPairing.candidates(
                in: chat, records: [record], keys: [otherKey.reference: otherKey]
            ).isEmpty)
        }
    }

    func testBothTrustChecksAndMetadataAreRequired() throws {
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        for (record, key) in [try fixture(chat, status: .pending), try fixture(chat, trust: .paired)] {
            XCTAssertTrue(try EXTREMESavedPairing.candidates(
                in: chat, records: [record], keys: [key.reference: key]
            ).isEmpty)
        }
        let (record, _) = try fixture(chat)
        XCTAssertTrue(try EXTREMESavedPairing.candidates(in: chat, records: [record], keys: [:]).isEmpty)
    }

    func testHistoryRemainsSelectableWithoutSendPermission() throws {
        let chat = try TelegramChatIdentity(accountID: 1, peerNamespace: .user, peerID: 2)
        let pairs = [
            try fixture(chat, id: "old", lifecycle: .archived),
            try fixture(chat, id: "revoked", lifecycle: .revoked),
            try fixture(chat, id: "current")
        ]
        let list = try EXTREMESavedPairing.candidates(
            in: chat, records: pairs.map { $0.0 },
            keys: Dictionary(uniqueKeysWithValues: pairs.map { ($0.1.reference, $0.1) })
        )
        XCTAssertEqual(list.map { $0.canEncrypt }, [true, false, false])
        XCTAssertEqual(list.first?.pairingID, pairs[2].0.pairingID)
        XCTAssertEqual(Set(list.map { $0.pairingID }), Set(pairs.map { $0.0.pairingID }))
    }
}
