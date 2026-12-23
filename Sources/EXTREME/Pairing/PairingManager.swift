import Foundation
import CryptoKit

final class PairingManager {

    private let invitationManager: PairingInvitationManager

    private var sessions: [
        UUID: PairingKeyAgreement
    ] = [:]

    init(
        invitationManager: PairingInvitationManager =
            PairingInvitationManager()
    ) {
        self.invitationManager = invitationManager
    }

    // MARK: - Create Invitation

    func createInvitation() throws -> PairingInvitation {

        let agreement = PairingKeyAgreement()
        let pairingID = UUID()
        let salt = PairingKeyAgreement.generateSalt()

        let invitation = try PairingInvitation(
            pairingID: pairingID,
            publicKey: agreement.publicKey,
            salt: salt
        )

        sessions[pairingID] = agreement

        return invitation
    }

    // MARK: - Complete Pairing

    func completePairing(
        with invitation: PairingInvitation,
        now: Date = Date()
    ) throws -> SymmetricKey {

        try invitation.validate(now: now)

        guard let agreement = sessions[invitation.pairingID] else {
            throw EXTREMEError.keyNotFound
        }

        try invitationManager.accept(
            invitation,
            now: now
        )

        let sharedKey = try agreement.deriveSharedKey(
            peerPublicKey: invitation.publicKey,
            salt: invitation.salt,
            pairingID: invitation.pairingID
        )

        sessions.removeValue(
            forKey: invitation.pairingID
        )

        return sharedKey
    }
}
