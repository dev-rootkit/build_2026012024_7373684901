
import Foundation

enum EncryptionAlgorithm: String, Codable, CaseIterable {

    case chaCha20Poly1305 = "CHACHA20-POLY1305"
    case aes256GCM = "AES-256-GCM"
}
