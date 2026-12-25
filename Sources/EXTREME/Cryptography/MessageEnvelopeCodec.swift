import Foundation

/// Canonical, bounded binary representation for EXTREME text-message envelopes.
/// Layout: magic(7), version(1), algorithm(1), keyIDLength(2), keyID,
/// nonce(12), ciphertextLength(4), ciphertext, authenticationTag(16).
enum MessageEnvelopeCodec {
    private static let magic = Array("EXTREME".utf8)
    static let maximumCiphertextLength = 1_048_576
    private static let maximumKeyIDLength = 256
    private static let maximumEncodedLength = 7 + 1 + 1 + 2 + maximumKeyIDLength + 12 + 4 + maximumCiphertextLength + 16

    static func encode(_ envelope: MessageEnvelope) throws -> Data {
        try envelope.validate()

        let keyID = Array(envelope.keyID.utf8)
        guard !keyID.isEmpty,
              keyID.count <= maximumKeyIDLength,
              envelope.ciphertext.count <= maximumCiphertextLength else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let algorithmByte: UInt8
        switch envelope.algorithm {
        case .chaCha20Poly1305:
            algorithmByte = 1
        case .aes256GCM:
            algorithmByte = 2
        }

        var bytes = magic
        bytes.append(envelope.version)
        bytes.append(algorithmByte)
        appendUInt16(UInt16(keyID.count), to: &bytes)
        bytes.append(contentsOf: keyID)
        bytes.append(contentsOf: envelope.nonce)
        appendUInt32(UInt32(envelope.ciphertext.count), to: &bytes)
        bytes.append(contentsOf: envelope.ciphertext)
        bytes.append(contentsOf: envelope.authenticationTag)
        return Data(bytes)
    }

    static func decode(_ data: Data) throws -> MessageEnvelope {
        // Bound input before materializing an attacker-controlled byte array.
        guard data.count <= maximumEncodedLength else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        let bytes = Array(data)
        var offset = 0

        guard bytes.count >= magic.count + 1 + 1 + 2 + 1 + 12 + 4 + 16 else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        let magicBytes = try read(bytes, at: &offset, count: magic.count)
        guard magicBytes == magic else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let version = try readByte(bytes, at: &offset)
        guard version == 1 else {
            throw EXTREMEError.unsupportedProtocolVersion
        }

        let algorithm: EncryptionAlgorithm
        switch try readByte(bytes, at: &offset) {
        case 1:
            algorithm = .chaCha20Poly1305
        case 2:
            algorithm = .aes256GCM
        default:
            throw EXTREMEError.unsupportedAlgorithm
        }

        let keyLength = Int(try readUInt16(bytes, at: &offset))
        guard keyLength > 0, keyLength <= maximumKeyIDLength else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        let keyBytes = try read(bytes, at: &offset, count: keyLength)
        guard let keyID = String(bytes: keyBytes, encoding: .utf8),
              !keyID.isEmpty else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let nonce = Data(try read(bytes, at: &offset, count: 12))
        let ciphertextLength = Int(try readUInt32(bytes, at: &offset))
        guard ciphertextLength <= maximumCiphertextLength else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        let ciphertext = Data(try read(bytes, at: &offset, count: ciphertextLength))
        let tag = Data(try read(bytes, at: &offset, count: 16))

        guard offset == bytes.count else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        let envelope = MessageEnvelope(
            version: version,
            algorithm: algorithm,
            keyID: keyID,
            nonce: nonce,
            ciphertext: ciphertext,
            authenticationTag: tag
        )
        try envelope.validate()
        return envelope
    }

    private static func appendUInt16(_ value: UInt16, to bytes: inout [UInt8]) {
        bytes.append(UInt8((value >> 8) & 0xff))
        bytes.append(UInt8(value & 0xff))
    }

    private static func appendUInt32(_ value: UInt32, to bytes: inout [UInt8]) {
        bytes.append(UInt8((value >> 24) & 0xff))
        bytes.append(UInt8((value >> 16) & 0xff))
        bytes.append(UInt8((value >> 8) & 0xff))
        bytes.append(UInt8(value & 0xff))
    }

    private static func readByte(_ bytes: [UInt8], at offset: inout Int) throws -> UInt8 {
        guard offset < bytes.count else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        defer { offset += 1 }
        return bytes[offset]
    }

    private static func readUInt16(_ bytes: [UInt8], at offset: inout Int) throws -> UInt16 {
        let value = try read(bytes, at: &offset, count: 2)
        return (UInt16(value[0]) << 8) | UInt16(value[1])
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: inout Int) throws -> UInt32 {
        let value = try read(bytes, at: &offset, count: 4)
        return (UInt32(value[0]) << 24) | (UInt32(value[1]) << 16) |
            (UInt32(value[2]) << 8) | UInt32(value[3])
    }

    private static func read(_ bytes: [UInt8], at offset: inout Int, count: Int) throws -> [UInt8] {
        guard count >= 0, offset <= bytes.count, count <= bytes.count - offset else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        let result = Array(bytes[offset ..< offset + count])
        offset += count
        return result
    }
}
