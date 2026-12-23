import Foundation
import CryptoKit

final class PairingInitiatorSession {

    private let invitation: PairingInvitation
    private let agreement: PairingKeyAgreement

    private var completed = false

    init(
        invitation: PairingInvitation,
        agreement: PairingKeyAgreement,
        now: Date = Date()
    ) throws {

        try invitation.validate(now: now)

        guard agreement.publicKey.count == 32,
              agreement.publicKey == invitation.publicKey else {
            throw EXTREMEError.invalidConfiguration
        }

        self.invitation = invitation
        self.agreement = agreement
    }

    // MARK: - Complete

    func complete(
        with response: PairingResponse,
        now: Date = Date()
    ) throws -> PairingResult {

        guard !completed else {
            throw EXTREMEError.pairingAlreadyUsed
        }

        try response.validate(
            for: invitation,
            now: now
        )

        let sharedKey = try agreement.deriveSharedKey(
            peerPublicKey: response.responderPublicKey,
            salt: invitation.salt,
            pairingID: invitation.pairingID
        )

        let result = try PairingResult(
            pairingID: invitation.pairingID,
            sharedKey: sharedKey,
            localPublicKey: agreement.publicKey,
            remotePublicKey: response.responderPublicKey
        )

        completed = true

        return result
    }
}
