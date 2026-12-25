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
    private static let contextDomain = Data("EXTREME-CHAT-TEXT-V1".utf8)

    private let keyAccess: KeyAccessService
    private let algorithm: EncryptionAlgorithm

    init(
        keyAccess: KeyAccessService,
        algorithm: EncryptionAlgorithm = .chaCha20Poly1305
    ) {
        self.keyAccess = keyAccess
        self.algorithm = algorithm
    }

    func protect(
        _ plaintext: String,
        chatID: Int64,
        keyID: String,
        mode: Mode
    ) throws -> String {
        guard !plaintext.isEmpty else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let content: String
        switch mode {
        case .encrypted:
            content = plaintext
        case .encryptedAndCustomEncoded:
            content = try EncodingEngine.encode(plaintext)
        }

        let key = try keyAccess.encryptionKey(for: chatID, keyID: keyID)
        let envelope = try EncryptionEngine.encrypt(
            Data(content.utf8),
            using: key,
            algorithm: algorithm,
            keyID: keyID,
            context: Self.context(for: chatID)
        )
        let binary = try MessageEnvelopeCodec.encode(envelope)
        return Self.transportPrefix + binary.base64EncodedString()
    }

    func unprotect(
        _ transportText: String,
        chatID: Int64,
        keyID: String,
        mode: Mode
    ) throws -> String {
        guard transportText.hasPrefix(Self.transportPrefix) else {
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
        guard let text = String(data: plaintext, encoding: .utf8) else {
            throw EXTREMEError.decodingFailed
        }

        switch mode {
        case .encrypted:
            return text
        case .encryptedAndCustomEncoded:
            return try EncodingEngine.decode(text)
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
}
