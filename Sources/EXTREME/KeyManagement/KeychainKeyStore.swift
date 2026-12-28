import Foundation
import Security

final class KeychainKeyStore {

    private let service: String

    init(
        service: String = "com.extreme.telegram.keys"
    ) {
        self.service = service
    }

    // MARK: - Legacy numeric-chat references

    func save(
        _ data: Data,
        for reference: ChatKeyReference
    ) throws {
        try save(data, account: legacyAccount(for: reference))
    }

    func load(
        for reference: ChatKeyReference
    ) throws -> Data {
        try load(account: legacyAccount(for: reference))
    }

    func delete(
        for reference: ChatKeyReference
    ) throws {
        try delete(account: legacyAccount(for: reference))
    }

    // MARK: - Composite chat references

    /// Stores scoped key material in a separate v2 Keychain namespace.
    /// No legacy numeric-chat item is read or overwritten by these methods.
    func save(
        _ data: Data,
        for reference: ScopedChatKeyReference
    ) throws {
        try save(data, account: scopedAccount(for: reference))
    }

    func load(
        for reference: ScopedChatKeyReference
    ) throws -> Data {
        try load(account: scopedAccount(for: reference))
    }

    func delete(
        for reference: ScopedChatKeyReference
    ) throws {
        try delete(account: scopedAccount(for: reference))
    }

    /// Creation never updates an existing item, even if its metadata is missing.
    func insert(_ data: Data, for reference: ScopedChatKeyReference) throws {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: scopedAccount(for: reference),
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            if status == errSecDuplicateItem { throw EXTREMEError.persistenceUnavailable }
            throw EXTREMEError.operationUnavailable
        }
    }

    // MARK: - Keychain primitives

    private func save(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String:
                kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )

        if updateStatus == errSecItemNotFound {
            var newItem = query
            attributes.forEach { newItem[$0.key] = $0.value }

            let status = SecItemAdd(newItem as CFDictionary, nil)
            guard status == errSecSuccess else {
                throw EXTREMEError.operationUnavailable
            }
            return
        }

        guard updateStatus == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func load(account: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data else {
            throw EXTREMEError.keyNotFound
        }
        return data
    }

    private func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func legacyAccount(for reference: ChatKeyReference) -> String {
        "\(reference.chatID):\(reference.keyID)"
    }

    private func scopedAccount(for reference: ScopedChatKeyReference) -> String {
        let identity = reference.chat.authenticatedContext.base64EncodedString()
        return "scoped-v2:\(identity):\(reference.keyID)"
    }
}
