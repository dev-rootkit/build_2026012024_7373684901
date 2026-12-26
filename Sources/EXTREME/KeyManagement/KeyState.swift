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

    // Historical readability is independent from permission to send. A verified
    // revoked key remains available for decrypting old messages until the user
    // explicitly clears its archive; pending/paired keys are not trusted to decrypt.
    var canDecrypt: Bool {
        trust == .verified
    }
}
