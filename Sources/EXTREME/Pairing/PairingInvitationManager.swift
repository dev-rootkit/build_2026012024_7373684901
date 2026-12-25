import Foundation

final class PairingInvitationManager {

    private let store: UsedInvitationStore

    init(
        store: UsedInvitationStore? = nil
    ) throws {

        if let store {
            self.store = store
        } else {
            self.store = try UsedInvitationStore()
        }
    }

    func accept(
        _ invitation: PairingInvitation,
        now: Date = Date()
    ) throws {

        try invitation.validate(now: now)

        try store.markUsed(
            invitation.invitationID
        )
    }

    func ensureNotUsed(_ invitationID: UUID) throws {
        guard try !store.contains(invitationID) else {
            throw EXTREMEError.pairingAlreadyUsed
        }
    }

    func hasBeenUsed(
        _ invitationID: UUID
    ) -> Bool {

        do {
            return try store.contains(invitationID)
        } catch {
            // При ошибке хранилища действуем осторожно.
            return true
        }
    }
}
