import Foundation

/// Stable namespace for a Telegram peer identifier.
/// Raw values are part of the EXTREME identity format; do not rename them.
enum TelegramPeerNamespace: String, Codable, CaseIterable {
    case user
    case legacyGroup
    case channel
}

/// Composite identity for one chat in one local Telegram account.
///
/// Telegram peer IDs are not globally unique across accounts or peer
/// namespaces. This value scopes local key lookup and persistent metadata.
/// It is not used as shared message AAD because the two participants have
/// different local account and peer identifiers.
struct TelegramChatIdentity: Codable, Equatable, Hashable {
    private static let contextDomain = Data("EXTREME-CHAT-IDENTITY-V1".utf8)

    let accountID: Int64
    let peerNamespace: TelegramPeerNamespace
    let peerID: Int64

    init(
        accountID: Int64,
        peerNamespace: TelegramPeerNamespace,
        peerID: Int64
    ) throws {
        guard accountID > 0, peerID != 0 else {
            throw EXTREMEError.invalidConfiguration
        }
        self.accountID = accountID
        self.peerNamespace = peerNamespace
        self.peerID = peerID
    }

    /// Canonical, versioned bytes for cryptographic context binding.
    /// Integers use big-endian two's-complement representation; namespace
    /// uses its stable UTF-8 raw value with a UInt16 length prefix.
    private enum CodingKeys: String, CodingKey {
        case accountID
        case peerNamespace
        case peerID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            accountID: container.decode(Int64.self, forKey: .accountID),
            peerNamespace: container.decode(TelegramPeerNamespace.self, forKey: .peerNamespace),
            peerID: container.decode(Int64.self, forKey: .peerID)
        )
    }

    var authenticatedContext: Data {
        var result = Self.contextDomain
        result.append(0x01)

        var account = accountID.bigEndian
        withUnsafeBytes(of: &account) { result.append(contentsOf: $0) }

        let namespace = Data(peerNamespace.rawValue.utf8)
        var namespaceLength = UInt16(namespace.count).bigEndian
        withUnsafeBytes(of: &namespaceLength) { result.append(contentsOf: $0) }
        result.append(namespace)

        var peer = peerID.bigEndian
        withUnsafeBytes(of: &peer) { result.append(contentsOf: $0) }
        return result
    }
}

/// Key identifier scoped to a composite Telegram chat identity.
/// This type is groundwork; legacy ChatKeyReference storage is not migrated yet.
struct ScopedChatKeyReference: Codable, Equatable, Hashable {
    let chat: TelegramChatIdentity
    let keyID: String

    init(chat: TelegramChatIdentity, keyID: String) throws {
        guard !keyID.isEmpty, keyID.utf8.count <= 256 else {
            throw EXTREMEError.invalidConfiguration
        }
        self.chat = chat
        self.keyID = keyID
    }

    private enum CodingKeys: String, CodingKey {
        case chat
        case keyID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            chat: container.decode(TelegramChatIdentity.self, forKey: .chat),
            keyID: container.decode(String.self, forKey: .keyID)
        )
    }
}
