import Foundation

struct ChatKeyReference: Codable, Equatable, Hashable {

    let chatID: Int64
    let keyID: String

    init(chatID: Int64, keyID: String) throws {
        guard !keyID.isEmpty,
              keyID.utf8.count <= 256 else {
            throw EXTREMEError.invalidConfiguration
        }

        self.chatID = chatID
        self.keyID = keyID
    }
}
