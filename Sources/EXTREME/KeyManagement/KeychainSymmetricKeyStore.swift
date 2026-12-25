import Foundation
import Security

/// Stores raw 256-bit chat keys in the Apple Keychain.
/// Items are device-bound and available only while the device is unlocked.
final class KeychainSymmetricKeyStore {
    private let service: String
    private let lock = NSLock()

    init(service: String = "dev-rootkit.EXTREME.symmetric-keys.v1") {
        self.service = service
    }

    func store(_ key: Data, for reference: ChatKeyReference) throws {
        guard key.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery(for: reference)
        query[kSecValueData as String] = key
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            throw EXTREMEError.invalidConfiguration
        }
        guard status == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }
    }

    func load(for reference: ChatKeyReference) throws -> Data {
        lock.lock()
        defer { lock.unlock() }

        var query = baseQuery(for: reference)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            throw EXTREMEError.keyNotFound
        }
        guard status == errSecSuccess,
              let data = result as? Data,
              data.count == 32 else {
            throw EXTREMEError.operationUnavailable
        }
        return data
    }

    /// Explicit deletion only; key rotation should normally retain archived keys.
    func delete(for reference: ChatKeyReference) throws {
        lock.lock()
        defer { lock.unlock() }

        let status = SecItemDelete(baseQuery(for: reference) as CFDictionary)
        if status == errSecItemNotFound {
            throw EXTREMEError.keyNotFound
        }
        guard status == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func baseQuery(for reference: ChatKeyReference) -> [String: Any] {
        var account = Data()
        var chatID = reference.chatID.bigEndian
        withUnsafeBytes(of: &chatID) { account.append(contentsOf: $0) }

        let keyID = Data(reference.keyID.utf8)
        var length = UInt32(keyID.count).bigEndian
        withUnsafeBytes(of: &length) { account.append(contentsOf: $0) }
        account.append(keyID)

        let accountName = account.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountName
        ]
    }
}
