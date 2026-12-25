import Foundation

/// Non-secret metadata for a key bound to a composite Telegram chat identity.
struct ScopedManagedKey: Codable, Equatable {
    let reference: ScopedChatKeyReference
    let state: KeyState
    let fingerprint: String

    init(
        reference: ScopedChatKeyReference,
        state: KeyState,
        fingerprint: String
    ) throws {
        guard state.keyID == reference.keyID,
              fingerprint.utf8.count == 16,
              fingerprint.unicodeScalars.allSatisfy({
                  (48...57).contains($0.value) ||
                  (65...70).contains($0.value) ||
                  (97...102).contains($0.value)
              }) else {
            throw EXTREMEError.invalidConfiguration
        }
        self.reference = reference
        self.state = state
        self.fingerprint = fingerprint.uppercased()
    }

    private enum CodingKeys: String, CodingKey {
        case reference, state, fingerprint
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            reference: container.decode(ScopedChatKeyReference.self, forKey: .reference),
            state: container.decode(KeyState.self, forKey: .state),
            fingerprint: container.decode(String.self, forKey: .fingerprint)
        )
    }
}
