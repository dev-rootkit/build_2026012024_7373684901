import Foundation

struct PairingInvitation: Codable, Equatable {

    let version: UInt8
    let pairingID: UUID
    let publicKey: Data
    let salt: Data
    let createdAt: Date
    let expiresAt: Date
    let invitationID: UUID

    init(
        pairingID: UUID,
        publicKey: Data,
        salt: Data,
        createdAt: Date = Date(),
        invitationID: UUID = UUID()
    ) throws {

        guard publicKey.count == 32,
              salt.count >= 16,
              salt.count <= 64 else {
            throw EXTREMEError.invalidConfiguration
        }

        self.version = 1
        self.pairingID = pairingID
        self.publicKey = publicKey
        self.salt = salt
        self.createdAt = createdAt
        self.expiresAt = createdAt.addingTimeInterval(
            EXTREMEConfiguration.Pairing.invitationLifetime
        )
        self.invitationID = invitationID
    }

    func validate(
        now: Date = Date()
    ) throws {

        guard version == EXTREMEConfiguration.ProtocolInfo.currentVersion,
              publicKey.count == 32,
              salt.count >= 16,
              salt.count <= 64 else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        guard expiresAt > createdAt,
              expiresAt.timeIntervalSince(createdAt)
                <= EXTREMEConfiguration.Pairing.invitationLifetime else {
            throw EXTREMEError.invalidConfiguration
        }

        guard now >= createdAt,
              now < expiresAt else {
            throw EXTREMEError.pairingExpired
        }
    }
}
