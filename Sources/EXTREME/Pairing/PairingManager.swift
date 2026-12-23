import Foundation

final class PairingManager {

    private let invitationManager: PairingInvitationManager

    init(
        invitationManager: PairingInvitationManager
    ) {
        self.invitationManager = invitationManager
    }

    // MARK: - Start Initiation

    func startInitiation() throws -> PairingInitiation {

        let agreement = PairingKeyAgreement()
        let pairingID = UUID()
        let salt = PairingKeyAgreement.generateSalt()

        let invitation = try PairingInvitation(
            pairingID: pairingID,
            publicKey: agreement.publicKey,
            salt: salt
        )

        let session = try PairingInitiatorSession(
            invitation: invitation,
            agreement: agreement
        )

        return PairingInitiation(
            invitation: invitation,
            session: session
        )
    }

    // MARK: - Complete Initiation

    func completeInitiation(
        _ initiation: PairingInitiation,
        with response: PairingResponse,
        now: Date = Date()
    ) throws -> PairingResult {

        try initiation.session.complete(
            with: response,
            now: now
        )
    }

    // MARK: - Create Responder Session

    func createResponderSession(
        from invitation: PairingInvitation,
        now: Date = Date()
    ) throws -> PairingResponderSession {

        try PairingResponderSession(
            invitation: invitation,
            invitationManager: invitationManager,
            now: now
        )
    }
}
