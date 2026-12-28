import Foundation

/// Reversible transformation only. Standalone CE is neither private nor authenticated.
enum CustomEncodingMessageService {
    static let transportPrefix = "EXTREMECE1:"
    private static let legacyPrefix = "EXTREME-CE1:"
    private static let maximumTransportUTF8Length = 4096

    static func encodeForTransport(_ plaintext: String) throws -> String {
        // Bound work before the CP1251 transformation and Base64 expansion.
        guard !plaintext.isEmpty, plaintext.utf8.count <= maximumTransportUTF8Length else {
            throw EXTREMEError.encodingFailed
        }
        let encoded = try EncodingEngine.encode(plaintext)
        let transport = transportPrefix + Data(encoded.utf8).base64EncodedString()
        guard transport.utf8.count <= maximumTransportUTF8Length else {
            throw EXTREMEError.encodingFailed
        }
        return transport
    }

    static func decodeFromTransport(_ transport: String) throws -> String {
        guard transport.utf8.count <= maximumTransportUTF8Length else {
            throw EXTREMEError.decodingFailed
        }
        // Only the old package helper emitted raw CP1251-transformed text.
        // The Telegram facade accepts the Base64 format exclusively.
        if transport.hasPrefix(legacyPrefix) {
            let raw = String(transport.dropFirst(legacyPrefix.count))
            guard !raw.isEmpty else { throw EXTREMEError.decodingFailed }
            return try EncodingEngine.decode(raw)
        }
        guard transport.hasPrefix(transportPrefix) else {
            throw EXTREMEError.decodingFailed
        }
        let payload = String(transport.dropFirst(transportPrefix.count))
        guard !payload.isEmpty,
              let data = Data(base64Encoded: payload),
              data.base64EncodedString() == payload,
              let encoded = String(data: data, encoding: .utf8), !encoded.isEmpty else {
            throw EXTREMEError.decodingFailed
        }
        return try EncodingEngine.decode(encoded)
    }
}
