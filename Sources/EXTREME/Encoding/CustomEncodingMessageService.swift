import Foundation

/// Reversible display transformation only. This is not encryption and provides
/// no confidentiality, authenticity, or tamper protection.
enum CustomEncodingMessageService {
    private static let transportPrefix = "EXTREME-CE1:"
    private static let maximumTransportUTF8Length = 4096

    static func encodeForTransport(_ plaintext: String) throws -> String {
        guard !plaintext.isEmpty else {
            throw EXTREMEError.encodingFailed
        }
        let encoded = try EncodingEngine.encode(plaintext)
        let transport = transportPrefix + encoded
        guard transport.utf8.count <= maximumTransportUTF8Length else {
            throw EXTREMEError.encodingFailed
        }
        return transport
    }

    static func decodeFromTransport(_ transport: String) throws -> String {
        guard transport.utf8.count <= maximumTransportUTF8Length,
              transport.hasPrefix(transportPrefix) else {
            throw EXTREMEError.decodingFailed
        }
        let encoded = String(transport.dropFirst(transportPrefix.count))
        guard !encoded.isEmpty else {
            throw EXTREMEError.decodingFailed
        }
        return try EncodingEngine.decode(encoded)
    }
}
