import Foundation
import CryptoKit

/// Pairing result tagged with this installation's local Telegram chat identity.
/// The identity is deliberately NOT mixed into the shared KDF: account IDs and
/// peer IDs are local-view identifiers and differ between the two participants.
struct ScopedPairingResult {
    let chat: TelegramChatIdentity
    let result: PairingResult

    /// Shared conversation binding used by both participants in V2 message AAD.
    var conversationID: UUID {
        result.pairingID
    }

    func makeRecord(keyID: String, status: PairingStatus = .paired) throws -> ScopedPairingRecord {
        try ScopedPairingRecord(
            pairingID: result.pairingID,
            chat: chat,
            keyID: keyID,
            localPublicKey: result.localPublicKey,
            remotePublicKey: result.remotePublicKey,
            fingerprint: PairingFingerprint.generate(
                pairingID: result.pairingID,
                publicKeyA: result.localPublicKey,
                publicKeyB: result.remotePublicKey
            ),
            status: status
        )
    }

    /// Converts the negotiated secret into device-local Keychain material.
    func makeKeyMaterial(keyID: String) throws -> ScopedKeyMaterial {
        let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
        let secret = result.sharedKey.withUnsafeBytes { Data($0) }
        return try ScopedKeyMaterial(reference: reference, secret: secret)
    }

    /// A completed pairing is paired, not verified. Encryption remains disabled
    /// until users compare the full fingerprint out of band.
    func makeManagedKey(keyID: String, now: Date = Date()) throws -> ScopedManagedKey {
        let material = try makeKeyMaterial(keyID: keyID)
        let digest = SHA256.hash(data: material.secret)
        let fingerprint = digest.map { String(format: "%02X", $0) }.joined()
        let state = KeyState(
            keyID: keyID,
            lifecycle: .active,
            trust: .paired,
            createdAt: now,
            updatedAt: now
        )
        return try ScopedManagedKey(
            reference: material.reference,
            state: state,
            fingerprint: fingerprint
        )
    }
}

struct ScopedPairingInitiation {
    let chat: TelegramChatIdentity
    let invitation: PairingInvitation
    fileprivate let session: PairingInitiatorSession
}

final class ScopedPairingInitiatorSession {
    let chat: TelegramChatIdentity
    private let session: PairingInitiatorSession

    fileprivate init(chat: TelegramChatIdentity, session: PairingInitiatorSession) {
        self.chat = chat
        self.session = session
    }

    func complete(with response: PairingResponse, now: Date = Date()) throws -> ScopedPairingResult {
        ScopedPairingResult(
            chat: chat,
            result: try session.complete(with: response, now: now)
        )
    }
}

final class ScopedPairingResponderSession {
    let chat: TelegramChatIdentity
    let response: PairingResponse
    private let session: PairingResponderSession

    fileprivate init(chat: TelegramChatIdentity, session: PairingResponderSession) {
        self.chat = chat
        self.session = session
        self.response = session.response
    }

    func complete(now: Date = Date()) throws -> ScopedPairingResult {
        ScopedPairingResult(chat: chat, result: try session.complete(now: now))
    }
}

/// Composite-identity facade over the existing X25519/HKDF pairing protocol.
/// Each device records its own local chat identity alongside the shared pairing.
final class ScopedPairingManager {
    private let baseManager: PairingManager

    init(baseManager: PairingManager) {
        self.baseManager = baseManager
    }

    func startInitiation(for chat: TelegramChatIdentity, now: Date = Date()) throws -> ScopedPairingInitiation {
        let agreement = PairingKeyAgreement()
        let invitation = try PairingInvitation(
            pairingID: UUID(),
            publicKey: agreement.publicKey,
            salt: PairingKeyAgreement.generateSalt(),
            createdAt: now
        )
        let session = try PairingInitiatorSession(
            invitation: invitation,
            agreement: agreement,
            now: now
        )
        return ScopedPairingInitiation(chat: chat, invitation: invitation, session: session)
    }

    func initiatorSession(for initiation: ScopedPairingInitiation) -> ScopedPairingInitiatorSession {
        ScopedPairingInitiatorSession(chat: initiation.chat, session: initiation.session)
    }

    func createResponderSession(
        from invitation: PairingInvitation,
        for localChat: TelegramChatIdentity,
        now: Date = Date()
    ) throws -> ScopedPairingResponderSession {
        let session = try baseManager.createResponderSession(from: invitation, now: now)
        return ScopedPairingResponderSession(chat: localChat, session: session)
    }
}
