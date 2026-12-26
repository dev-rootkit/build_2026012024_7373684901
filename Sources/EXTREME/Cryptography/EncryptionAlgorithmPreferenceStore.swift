import Foundation

/// Persists the global AEAD choice used for newly encrypted messages.
/// The message envelope, not this preference, selects the algorithm for decryption.
final class EncryptionAlgorithmPreferenceStore {
    static let shared = EncryptionAlgorithmPreferenceStore()

    private static let defaultKey = "com.extreme.encryption.algorithm"
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    init(
        defaults: UserDefaults = .standard,
        key: String = EncryptionAlgorithmPreferenceStore.defaultKey
    ) {
        self.defaults = defaults
        self.key = key
    }

    var currentAlgorithm: EncryptionAlgorithm {
        lock.lock()
        defer { lock.unlock() }
        guard let rawValue = defaults.string(forKey: key),
              let algorithm = EncryptionAlgorithm(rawValue: rawValue) else {
            return .chaCha20Poly1305
        }
        return algorithm
    }

    func setAlgorithm(_ algorithm: EncryptionAlgorithm) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(algorithm.rawValue, forKey: key)
    }
}
