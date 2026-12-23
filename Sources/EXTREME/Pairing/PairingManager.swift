import Foundation

final class PairingManager {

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
}
