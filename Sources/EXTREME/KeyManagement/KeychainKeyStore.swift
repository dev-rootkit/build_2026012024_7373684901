import Foundation
import Security

final class KeychainKeyStore {

    private let service: String

    init(
        service: String = "com.extreme.telegram.keys"
    ) {
        self.service = service
    }

    func save(
        _ data: Data,
        for reference: ChatKeyReference
    ) throws {

        let account = makeAccount(for: reference)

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
            attributes.forEach {
                newItem[$0.key] = $0.value
            }

            let status = SecItemAdd(
                newItem as CFDictionary,
                nil
            )

            guard status == errSecSuccess else {
                throw EXTREMEError.operationUnavailable
            }

            return
        }

        guard updateStatus == errSecSuccess else {
            throw EXTREMEError.operationUnavailable
        }
    }

    func load(
        for reference: ChatKeyReference
    ) throws -> Data {

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String:
                makeAccount(for: reference),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        guard status == errSecSuccess,
              let data = result as? Data else {
            throw EXTREMEError.keyNotFound
        }

        return data
    }

    func delete(
        for reference: ChatKeyReference
    ) throws {

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String:
                makeAccount(for: reference)
        ]

        let status = SecItemDelete(
            query as CFDictionary
        )

        guard status == errSecSuccess ||
              status == errSecItemNotFound else {
            throw EXTREMEError.operationUnavailable
        }
    }

    private func makeAccount(
        for reference: ChatKeyReference
    ) -> String {

        "\(reference.chatID):\(reference.keyID)"
    }
}
