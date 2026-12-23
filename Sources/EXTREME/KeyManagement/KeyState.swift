import Foundation

enum KeyLifecycleState: String, Codable {
    case active
    case archived
    case revoked
}

enum KeyTrustState: String, Codable {
    case pending
    case paired
    case verified
}

struct KeyState: Codable, Equatable {

    let keyID: String
    var lifecycle: KeyLifecycleState
    var trust: KeyTrustState

    let createdAt: Date
    var updatedAt: Date

    var canEncrypt: Bool {
        lifecycle == .active && trust == .verified
    }

    var canDecrypt: Bool {
        lifecycle != .revoked
    }
}
