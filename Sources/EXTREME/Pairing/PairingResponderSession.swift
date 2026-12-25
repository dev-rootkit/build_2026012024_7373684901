import Foundation
import CryptoKit

final class PairingResponderSession {

    private let invitation: PairingInvitation
    private let agreement: PairingKeyAgreement
    private let invitationManager: PairingInvitationManager

    let response: PairingResponse

    private var completed = false

    init(
        invitation: PairingInvitation,
        invitationManager: PairingInvitationManager,
        now: Date = Date()
    ) throws {

        try invitation.validate(now: now)

        // Fail closed before exposing a response for an invitation already consumed.
        // Completion still performs an atomic mark-used operation to close races.
        guard !invitationManager.hasBeenUsed(invitation.invitationID) else {
            throw EXTREMEError.pairingAlreadyUsed
        }

        let agreement = PairingKeyAgreement()

        let response = try PairingResponse(
            pairingID: invitation.pairingID,
            invitationID: invitation.invitationID,
            responderPublicKey: agreement.publicKey,
            createdAt: now
        )

        self.invitation = invitation
        self.agreement = agreement
        self.invitationManager = invitationManager
        self.response = response
    }

    // MARK: - Complete

    func complete(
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
            peerPublicKey: invitation.publicKey,
            salt: invitation.salt,
            pairingID: invitation.pairingID
        )

        try invitationManager.accept(
            invitation,
            now: now
        )

        completed = true

        return try PairingResult(
            pairingID: invitation.pairingID,
            sharedKey: sharedKey,
            localPublicKey: agreement.publicKey,
            remotePublicKey: invitation.publicKey
        )
    }
}
