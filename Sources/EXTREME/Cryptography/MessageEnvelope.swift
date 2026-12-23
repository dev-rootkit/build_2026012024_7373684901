
import Foundation

struct MessageEnvelope: Codable, Equatable {

    let version: UInt8
    let algorithm: EncryptionAlgorithm
    let keyID: String

    let nonce: Data
    let ciphertext: Data
    let authenticationTag: Data

    init(
        version: UInt8,
        algorithm: EncryptionAlgorithm,
        keyID: String,
        nonce: Data,
        ciphertext: Data,
        authenticationTag: Data
    ) {
        self.version = version
        self.algorithm = algorithm
        self.keyID = keyID
        self.nonce = nonce
        self.ciphertext = ciphertext
        self.authenticationTag = authenticationTag
    }

    func validate() throws {

        guard version == 1 else {
            throw EXTREMEError.unsupportedProtocolVersion
        }

        guard !keyID.isEmpty,
              keyID.utf8.count <= 256,
              nonce.count == 12,
              authenticationTag.count == 16 else {
            throw EXTREMEError.invalidMessageEnvelope
        }
    }
}
