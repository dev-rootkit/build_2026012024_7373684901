import Foundation

struct KeyMaterial {

    let reference: ChatKeyReference
    let secret: Data

    init(
        reference: ChatKeyReference,
        secret: Data
    ) throws {

        guard secret.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        self.reference = reference
        self.secret = secret
    }
}
