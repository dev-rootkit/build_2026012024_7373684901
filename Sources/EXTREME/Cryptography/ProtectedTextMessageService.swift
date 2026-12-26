import Foundation
import CryptoKit

/// Converts verified text messages to a transport-safe EXTREME envelope.
/// This service is not wired into TelegramUI yet; callers must not use it as
/// evidence that the Telegram send/receive pipeline is integrated.
final class ProtectedTextMessageService {
    enum Mode {
        case encrypted
        case encryptedAndCustomEncoded
    }

    private static let transportPrefix = "EXTREME1:"
    // Reject oversized source text before encoding/encryption. The final wire-size
    // check remains authoritative because Base64 and CE can expand the payload.
    private static let maximumPlaintextUTF8Length = 3072
    private static let maximumTransportUTF8Length = 4096
    private static let contextDomain = Data("EXTREME-CHAT-TEXT-V1".utf8)

    private let keyAccess: KeyAccessService
    private let algorithmOverride: EncryptionAlgorithm?
    private let algorithmPreference: EncryptionAlgorithmPreferenceStore

    init(
        keyAccess: KeyAccessService,
        algorithm: EncryptionAlgorithm? = nil,
        algorithmPreference: EncryptionAlgorithmPreferenceStore = .shared
    ) {
        self.keyAccess = keyAccess
        self.algorithmOverride = algorithm
        self.algorithmPreference = algorithmPreference
    }

    /// Legacy V1 only. Do not use for new integrations; it binds only a numeric chat ID.
    @available(*, deprecated, message: "Use the session-bound V2 API with ScopedConversationSession.")
    func protect(
        _ plaintext: String,
        chatID: Int64,
        keyID: String,
        mode: Mode
    ) throws -> String {
        guard !plaintext.isEmpty,
              plaintext.utf8.count <= Self.maximumPlaintextUTF8Length else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let modeMarker: String
        let content: String
        switch mode {
        case .encrypted:
            modeMarker = "E"
            content = plaintext
        case .encryptedAndCustomEncoded:
            modeMarker = "E+CE"
            content = try EncodingEngine.encode(plaintext)
        }

        // The authenticated plaintext header lets the receiver determine
        // the decoding mode without relying on its current composer setting.
        let payload = Data("EXTREME-TEXT-V1\n\(modeMarker)\n\(content)".utf8)
        let key = try keyAccess.encryptionKey(for: chatID, keyID: keyID)
        let envelope = try EncryptionEngine.encrypt(
            payload,
            using: key,
            algorithm: algorithmOverride ?? algorithmPreference.currentAlgorithm,
            keyID: keyID,
            context: Self.context(for: chatID)
        )
        let binary = try MessageEnvelopeCodec.encode(envelope)
        let transportText = Self.transportPrefix + binary.base64EncodedString()
        guard transportText.utf8.count <= Self.maximumTransportUTF8Length else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        return transportText
    }

    /// Legacy V1 only. Do not use for new integrations; it binds only a numeric chat ID.
    @available(*, deprecated, message: "Use the session-bound V2 API with ScopedConversationSession.")
    func unprotect(
        _ transportText: String,
        chatID: Int64,
        keyID: String
    ) throws -> String {
        guard transportText.utf8.count <= Self.maximumTransportUTF8Length,
              transportText.hasPrefix(Self.transportPrefix) else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let encoded = String(transportText.dropFirst(Self.transportPrefix.count))
        guard !encoded.isEmpty,
              let binary = Data(base64Encoded: encoded),
              binary.base64EncodedString() == encoded else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let envelope = try MessageEnvelopeCodec.decode(binary)
        guard envelope.keyID == keyID else {
            throw EXTREMEError.keyNotFound
        }

        let key = try keyAccess.decryptionKey(for: chatID, keyID: keyID)
        let plaintext = try EncryptionEngine.decrypt(
            envelope,
            using: key,
            expectedKeyID: keyID,
            context: Self.context(for: chatID)
        )
        guard let payload = String(data: plaintext, encoding: .utf8) else {
            throw EXTREMEError.decodingFailed
        }

        let components = payload.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard components.count == 3, components[0] == "EXTREME-TEXT-V1" else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let content = String(components[2])
        switch components[1] {
        case "E":
            return content
        case "E+CE":
            return try EncodingEngine.decode(content)
        default:
            throw EXTREMEError.unsupportedProtocolVersion
        }
    }

    private static func context(for chatID: Int64) -> Data {
        var identifier = chatID.bigEndian
        var context = contextDomain
        withUnsafeBytes(of: &identifier) {
            context.append(contentsOf: $0)
        }
        return context
    }

    // MARK: - Composite-identity v2 transport

    /// Transitional V2 API. Prefer the overload that accepts a validated session.
    @available(*, deprecated, message: "Use protect(_:in:mode:) with a validated ScopedConversationSession.")
    func protect(
        _ plaintext: String,
        chat: TelegramChatIdentity,
        conversationID: UUID,
        keyID: String,
        mode: Mode
    ) throws -> String {
        guard !plaintext.isEmpty,
              plaintext.utf8.count <= Self.maximumPlaintextUTF8Length else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let modeMarker: String
        let content: String
        switch mode {
        case .encrypted:
            modeMarker = "E"
            content = plaintext
        case .encryptedAndCustomEncoded:
            modeMarker = "E+CE"
            content = try EncodingEngine.encode(plaintext)
        }

        let payload = Data("EXTREME-TEXT-V2\n\(modeMarker)\n\(content)".utf8)
        let key = try keyAccess.encryptionKey(for: chat, keyID: keyID)
        let envelope = try EncryptionEngine.encrypt(
            payload,
            using: key,
            algorithm: algorithmOverride ?? algorithmPreference.currentAlgorithm,
            keyID: keyID,
            context: Self.context(for: conversationID)
        )
        let binary = try MessageEnvelopeCodec.encode(envelope)
        let transportText = Self.transportPrefix + binary.base64EncodedString()
        guard transportText.utf8.count <= Self.maximumTransportUTF8Length else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        return transportText
    }

    /// Transitional V2 API. Prefer the overload that accepts a validated session.
    @available(*, deprecated, message: "Use unprotect(_:in:) with a validated ScopedConversationSession.")
    func unprotect(
        _ transportText: String,
        chat: TelegramChatIdentity,
        conversationID: UUID,
        keyID: String
    ) throws -> String {
        guard transportText.utf8.count <= Self.maximumTransportUTF8Length,
              transportText.hasPrefix(Self.transportPrefix) else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let encoded = String(transportText.dropFirst(Self.transportPrefix.count))
        guard !encoded.isEmpty,
              let binary = Data(base64Encoded: encoded),
              binary.base64EncodedString() == encoded else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let envelope = try MessageEnvelopeCodec.decode(binary)
        guard envelope.keyID == keyID else {
            throw EXTREMEError.keyNotFound
        }
        let key = try keyAccess.decryptionKey(for: chat, keyID: keyID)
        let plaintext = try EncryptionEngine.decrypt(
            envelope,
            using: key,
            expectedKeyID: keyID,
            context: Self.context(for: conversationID)
        )
        guard let payload = String(data: plaintext, encoding: .utf8) else {
            throw EXTREMEError.decodingFailed
        }

        let components = payload.split(
            separator: "\n",
            maxSplits: 2,
            omittingEmptySubsequences: false
        )
        guard components.count == 3, components[0] == "EXTREME-TEXT-V2" else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let content = String(components[2])
        switch components[1] {
        case "E":
            return content
        case "E+CE":
            return try EncodingEngine.decode(content)
        default:
            throw EXTREMEError.unsupportedProtocolVersion
        }
    }

    /// Preferred V2 API: the conversation binding and key identity come from
    /// a validated session, not independently supplied caller parameters.
    func protect(
        _ plaintext: String,
        in session: ScopedConversationSession,
        mode: Mode
    ) throws -> String {
        try protect(
            plaintext,
            chat: session.chat,
            conversationID: session.conversationID,
            keyID: session.keyID,
            mode: mode
        )
    }

    func unprotect(
        _ transportText: String,
        in session: ScopedConversationSession
    ) throws -> String {
        try unprotect(
            transportText,
            chat: session.chat,
            conversationID: session.conversationID,
            keyID: session.keyID
        )
    }

    /// Uses the shared pairing UUID, never a device-local Telegram account/peer ID.
    /// Both participants have different local chat identities but the same pairing ID.
    private static func context(for conversationID: UUID) -> Data {
        var context = Data("EXTREME-SHARED-CONVERSATION-V2".utf8)
        var length = UInt16(16).bigEndian
        withUnsafeBytes(of: &length) {
            context.append(contentsOf: $0)
        }
        var identifier = conversationID.uuid
        withUnsafeBytes(of: &identifier) {
            context.append(contentsOf: $0)
        }
        return context
    }

}
