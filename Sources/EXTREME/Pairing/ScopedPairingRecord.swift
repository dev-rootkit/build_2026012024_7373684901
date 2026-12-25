import Foundation

/// Pairing metadata bound to a complete Telegram account/peer identity.
/// The legacy PairingRecord remains untouched and is never auto-upgraded.
struct ScopedPairingRecord: Codable, Equatable {
    let pairingID: UUID
    let chat: TelegramChatIdentity
    let keyID: String
    let localPublicKey: Data
    let remotePublicKey: Data
    let fingerprint: String
    var status: PairingStatus
    let createdAt: Date
    var updatedAt: Date

    init(
        pairingID: UUID,
        chat: TelegramChatIdentity,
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
              fingerprint.utf8.count == 32,
              fingerprint.unicodeScalars.allSatisfy({
                  (48...57).contains($0.value) ||
                  (65...70).contains($0.value) ||
                  (97...102).contains($0.value)
              }) else {
            throw EXTREMEError.invalidConfiguration
        }

        let expected = try PairingFingerprint.generate(
            pairingID: pairingID,
            publicKeyA: localPublicKey,
            publicKeyB: remotePublicKey
        )
        guard fingerprint.uppercased() == expected else {
            throw EXTREMEError.invalidConfiguration
        }

        self.pairingID = pairingID
        self.chat = chat
        self.keyID = keyID
        self.localPublicKey = localPublicKey
        self.remotePublicKey = remotePublicKey
        self.fingerprint = expected
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case pairingID, chat, keyID, localPublicKey, remotePublicKey
        case fingerprint, status, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let createdAt = try container.decode(Date.self, forKey: .createdAt)
        let updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        guard updatedAt >= createdAt else {
            throw EXTREMEError.invalidConfiguration
        }
        try self.init(
            pairingID: container.decode(UUID.self, forKey: .pairingID),
            chat: container.decode(TelegramChatIdentity.self, forKey: .chat),
            keyID: container.decode(String.self, forKey: .keyID),
            localPublicKey: container.decode(Data.self, forKey: .localPublicKey),
            remotePublicKey: container.decode(Data.self, forKey: .remotePublicKey),
            fingerprint: container.decode(String.self, forKey: .fingerprint),
            status: container.decode(PairingStatus.self, forKey: .status),
            createdAt: createdAt
        )
        self.updatedAt = updatedAt
    }
}
