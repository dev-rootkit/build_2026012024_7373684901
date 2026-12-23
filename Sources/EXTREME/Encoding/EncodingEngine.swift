
import Foundation

enum EncodingEngine {

    // MARK: - Custom Encoding

    static func encode(_ plaintext: String) throws -> String {

        let originalData = Data(plaintext.utf8)

        guard let encodedString = String(
            data: originalData,
            encoding: .windowsCP1251
        ) else {
            throw EXTREMEError.encodingFailed
        }

        // Verify that the transformation is reversible.
        guard try decode(encodedString) == plaintext else {
            throw EXTREMEError.encodingFailed
        }

        return encodedString
    }

    // MARK: - Custom Decoding

    static func decode(_ encodedText: String) throws -> String {

        guard let intermediateData = encodedText.data(
            using: .windowsCP1251,
            allowLossyConversion: false
        ),
        let plaintext = String(
            data: intermediateData,
            encoding: .utf8
        ) else {
            throw EXTREMEError.decodingFailed
        }

        return plaintext
    }
}

