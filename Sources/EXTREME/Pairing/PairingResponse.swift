import Foundation

struct PairingResponse: Codable, Equatable {

    let version: UInt8
    let pairingID: UUID
    let invitationID: UUID

    let responderPublicKey: Data

    let createdAt: Date

    init(
        pairingID: UUID,
        invitationID: UUID,
        responderPublicKey: Data,
        createdAt: Date = Date()
    ) throws {

        guard responderPublicKey.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        self.version = EXTREMEConfiguration.ProtocolInfo.currentVersion
        self.pairingID = pairingID
        self.invitationID = invitationID
        self.responderPublicKey = responderPublicKey
        self.createdAt = createdAt
    }

    func validate(
        for invitation: PairingInvitation,
        now: Date = Date()
    ) throws {

        guard version == invitation.version,
              pairingID == invitation.pairingID,
              invitationID == invitation.invitationID,
              responderPublicKey.count == 32 else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        try invitation.validate(now: now)

        // The response must have been created during this invitation's
        // validity window and cannot claim a timestamp in the future.
        guard createdAt >= invitation.createdAt,
              createdAt < invitation.expiresAt,
              createdAt <= now else {
            throw EXTREMEError.invalidConfiguration
        }

        // The response must have been created during this invitation's valid window.
        guard createdAt >= invitation.createdAt,
              createdAt < invitation.expiresAt,
              createdAt <= now else {
            throw EXTREMEError.invalidMessageEnvelope
        }
    }
}
