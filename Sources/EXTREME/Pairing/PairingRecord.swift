import Foundation

struct PairingRecord: Codable, Equatable {

    let pairingID: UUID
    let chatID: Int64
    let keyID: String

    let localPublicKey: Data
    let remotePublicKey: Data

    let fingerprint: String

    var status: PairingStatus

    let createdAt: Date
    var updatedAt: Date

    init(
        pairingID: UUID,
        chatID: Int64,
        keyID: String,
        localPublicKey: Data,
        remotePublicKey: Data,
        fingerprint: String,
        status: PairingStatus = .pending,
        createdAt: Date = Date()
    ) throws {

        guard !keyID.isEmpty,
              keyID.utf8.count <= 256,
              localPublicKey.count == 32,
              remotePublicKey.count == 32,
              fingerprint.count == 32,
              fingerprint.allSatisfy(\.isHexDigit) else {
            throw EXTREMEError.invalidConfiguration
        }

        self.pairingID = pairingID
        self.chatID = chatID
        self.keyID = keyID
        self.localPublicKey = localPublicKey
        self.remotePublicKey = remotePublicKey
        self.fingerprint = fingerprint.uppercased()
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }
}

enum PairingStatus: String, Codable {
    case pending
    case paired
    case verified
    case revoked
}
