import Foundation
import Security
import CryptoKit

final class PairingIntegrityKeyStore {

    private let service: String
    private let account = "pairing-integrity-key"
    private static let keychainLock = NSLock()

    init(
        service: String = "com.extreme.telegram.security"
    ) {
        self.service = service
    }

    func loadOrCreateKey() throws -> SymmetricKey {
        Self.keychainLock.lock()
        defer { Self.keychainLock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        if status == errSecSuccess,
           let data = result as? Data,
           data.count == 32 {
            return SymmetricKey(data: data)
        }

        guard status == errSecItemNotFound else {
            throw EXTREMEError.operationUnavailable
        }

        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }

        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String:
                kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data
        ]

        let addStatus = SecItemAdd(
            attributes as CFDictionary,
            nil
        )

        guard addStatus == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }

        return key
    }
}
