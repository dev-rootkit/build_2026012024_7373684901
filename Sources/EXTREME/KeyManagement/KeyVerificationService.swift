import Foundation

final class KeyVerificationService {

    private let keyManager: KeyManager

    init(keyManager: KeyManager) {
        self.keyManager = keyManager
    }

    func verify(
        chatID: Int64,
        keyID: String,
        confirmedFingerprint: String
    ) throws {

        let key = try keyManager.key(
            for: chatID,
            keyID: keyID
        )

        guard key.state.lifecycle == .active else {
            throw EXTREMEError.invalidConfiguration
        }

        guard key.state.trust == .pending ||
              key.state.trust == .paired else {
            throw EXTREMEError.invalidConfiguration
        }

        let expected = normalize(key.fingerprint)
        let received = normalize(confirmedFingerprint)

        guard !expected.isEmpty,
              expected == received else {
            throw EXTREMEError.authenticationFailed
        }

        try keyManager.markVerified(
            in: chatID,
            keyID: keyID
        )
    }

    private func normalize(_ value: String) -> String {
        value
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
    }
}
