import Foundation
import CryptoKit

enum KeyGenerator {

    static func generateSymmetricKey() -> SymmetricKey {
        SymmetricKey(size: .bits256)
    }

    static func generateKeyMaterial(
        for reference: ChatKeyReference
    ) throws -> KeyMaterial {

        let key = generateSymmetricKey()

        let secret = key.withUnsafeBytes {
            Data($0)
        }

        return try KeyMaterial(
            reference: reference,
            secret: secret
        )
    }

    static func generateKeyID() -> String {
        UUID().uuidString
    }
}
