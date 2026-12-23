import Foundation

final class PairingInvitationManager {

    private let store: UsedInvitationStore

    init(
        store: UsedInvitationStore? = nil
    ) {
        if let store {
            self.store = store
        } else {
            do {
                self.store = try UsedInvitationStore()
            } catch {
                fatalError(
                    "EXTREME invitation storage initialization failed"
                )
            }
        }
    }

    // MARK: - Accept Invitation

    func accept(
        _ invitation: PairingInvitation,
        now: Date = Date()
    ) throws {

        try invitation.validate(now: now)

        try store.markUsed(
            invitation.invitationID
        )
    }

    // MARK: - Check Invitation

    func hasBeenUsed(
        _ invitationID: UUID
    ) -> Bool {

        (try? store.contains(invitationID)) ?? true
    }
}
