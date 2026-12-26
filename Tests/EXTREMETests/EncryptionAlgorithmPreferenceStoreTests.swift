import XCTest
@testable import EXTREME

final class EncryptionAlgorithmPreferenceStoreTests: XCTestCase {
    func testDefaultsToChaCha20Poly1305() {
        let suite = "EXTREME.AlgorithmPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = EncryptionAlgorithmPreferenceStore(defaults: defaults, key: "algorithm")
        XCTAssertEqual(store.currentAlgorithm, .chaCha20Poly1305)
    }

    func testPreferencePersistsAES256GCM() {
        let suite = "EXTREME.AlgorithmPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = EncryptionAlgorithmPreferenceStore(defaults: defaults, key: "algorithm")
        first.setAlgorithm(.aes256GCM)

        let relaunched = EncryptionAlgorithmPreferenceStore(defaults: defaults, key: "algorithm")
        XCTAssertEqual(relaunched.currentAlgorithm, .aes256GCM)
    }

    func testUnknownStoredValueFallsBackSafely() {
        let suite = "EXTREME.AlgorithmPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("UNSUPPORTED", forKey: "algorithm")

        let store = EncryptionAlgorithmPreferenceStore(defaults: defaults, key: "algorithm")
        XCTAssertEqual(store.currentAlgorithm, .chaCha20Poly1305)
    }
}
