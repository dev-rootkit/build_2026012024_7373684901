import Foundation

/// Secret material addressed by the composite account/peer identity.
/// Kept separate from legacy KeyMaterial to prevent accidental namespace mixing.
struct ScopedKeyMaterial {
    let reference: ScopedChatKeyReference
    let secret: Data

    init(reference: ScopedChatKeyReference, secret: Data) throws {
        guard secret.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }
        self.reference = reference
        self.secret = secret
    }
}
