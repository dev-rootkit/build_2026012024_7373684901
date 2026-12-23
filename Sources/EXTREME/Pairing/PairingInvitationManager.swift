import Foundation

final class PairingInvitationManager {

    private var usedInvitations: Set<UUID> = []

    // MARK: - Accept Invitation

    func accept(
        _ invitation: PairingInvitation,
        now: Date = Date()
    ) throws {

        try invitation.validate(now: now)

        guard !usedInvitations.contains(
            invitation.invitationID
        ) else {
            throw EXTREMEError.pairingAlreadyUsed
        }

        usedInvitations.insert(
            invitation.invitationID
        )
    }

    // MARK: - Check Invitation

    func hasBeenUsed(_ invitationID: UUID) -> Bool {
        usedInvitations.contains(invitationID)
    }
}
