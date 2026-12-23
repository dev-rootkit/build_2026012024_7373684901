import Foundation

struct PairingInitiation {

    let invitation: PairingInvitation
    let session: PairingInitiatorSession

    init(
        invitation: PairingInvitation,
        session: PairingInitiatorSession
    ) {
        self.invitation = invitation
        self.session = session
    }
}
