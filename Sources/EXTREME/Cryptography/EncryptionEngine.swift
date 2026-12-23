
import Foundation
import CryptoKit

enum EncryptionEngine {

    private static let protocolVersion: UInt8 = 1

    // MARK: - Encryption

    static func encrypt(
        _ plaintext: Data,
        using key: SymmetricKey,
        algorithm: EncryptionAlgorithm,
        keyID: String,
        context: Data = Data()
    ) throws -> MessageEnvelope {

        guard key.bitCount == 256,
              !keyID.isEmpty,
              keyID.utf8.count <= 256 else {
            throw EXTREMEError.invalidConfiguration
        }

        let aad = try makeAAD(
            algorithm: algorithm,
            keyID: keyID,
            context: context
        )

        let nonce: Data
        let ciphertext: Data
        let tag: Data

        switch algorithm {

        case .chaCha20Poly1305:

            let sealed = try ChaChaPoly.seal(
                plaintext,
                using: key,
                authenticating: aad
            )

            nonce = sealed.nonce.withUnsafeBytes {
                Data($0)
            }

            ciphertext = sealed.ciphertext
            tag = sealed.tag

        case .aes256GCM:

            let sealed = try AES.GCM.seal(
                plaintext,
                using: key,
                authenticating: aad
            )

            nonce = sealed.nonce.withUnsafeBytes {
                Data($0)
            }

            ciphertext = sealed.ciphertext
            tag = sealed.tag
        }

        return MessageEnvelope(
            version: protocolVersion,
            algorithm: algorithm,
            keyID: keyID,
            nonce: nonce,
            ciphertext: ciphertext,
            authenticationTag: tag
        )
    }

    // MARK: - Decryption

    static func decrypt(
        _ envelope: MessageEnvelope,
        using key: SymmetricKey,
        expectedKeyID: String,
        context: Data = Data()
    ) throws -> Data {

        try envelope.validate()

        guard key.bitCount == 256,
              envelope.keyID == expectedKeyID else {
            throw EXTREMEError.keyNotFound
        }

        let aad = try makeAAD(
            algorithm: envelope.algorithm,
            keyID: envelope.keyID,
            context: context
        )

        do {

            switch envelope.algorithm {

            case .chaCha20Poly1305:

                let nonce = try ChaChaPoly.Nonce(
                    data: envelope.nonce
                )

                let sealed = try ChaChaPoly.SealedBox(
                    nonce: nonce,
                    ciphertext: envelope.ciphertext,
                    tag: envelope.authenticationTag
                )

                return try ChaChaPoly.open(
                    sealed,
                    using: key,
                    authenticating: aad
                )

            case .aes256GCM:

                let nonce = try AES.GCM.Nonce(
                    data: envelope.nonce
                )

                let sealed = try AES.GCM.SealedBox(
                    nonce: nonce,
                    ciphertext: envelope.ciphertext,
                    tag: envelope.authenticationTag
                )

                return try AES.GCM.open(
                    sealed,
                    using: key,
                    authenticating: aad
                )
            }

        } catch {
            throw EXTREMEError.authenticationFailed
        }
    }

    // MARK: - Associated Data

    private static func makeAAD(
        algorithm: EncryptionAlgorithm,
        keyID: String,
        context: Data
    ) throws -> Data {

        let algorithmData = Data(algorithm.rawValue.utf8)
        let keyData = Data(keyID.utf8)

        guard algorithmData.count <= Int(UInt32.max),
              keyData.count <= Int(UInt32.max),
              context.count <= Int(UInt32.max) else {
            throw EXTREMEError.invalidMessageEnvelope
        }

        var result = Data("EXTREME".utf8)

        result.append(protocolVersion)

        appendLengthPrefixed(
            algorithmData,
            to: &result
        )

        appendLengthPrefixed(
            keyData,
            to: &result
        )

        appendLengthPrefixed(
            context,
            to: &result
        )

        return result
    }

    private static func appendLengthPrefixed(
        _ data: Data,
        to output: inout Data
    ) {

        var length = UInt32(data.count).bigEndian

        Swift.withUnsafeBytes(of: &length) {
            output.append(contentsOf: $0)
        }

        output.append(data)
    }
}
