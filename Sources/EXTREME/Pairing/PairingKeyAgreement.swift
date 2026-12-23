import Foundation
import CryptoKit

final class PairingKeyAgreement {

    private let privateKey: Curve25519.KeyAgreement.PrivateKey

    init() {
        self.privateKey = Curve25519.KeyAgreement.PrivateKey()
    }

    // MARK: - Public Key

    var publicKey: Data {
        privateKey.publicKey.rawRepresentation
    }

    // MARK: - Salt Generation

    static func generateSalt() -> Data {

        let key = SymmetricKey(size: .bits256)

        return key.withUnsafeBytes {
            Data($0)
        }
    }

    // MARK: - Shared Key Derivation

    func deriveSharedKey(
        peerPublicKey: Data,
        salt: Data,
        pairingID: UUID
    ) throws -> SymmetricKey {

        guard salt.count >= 16,
              salt.count <= 64,
              peerPublicKey.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        do {
            let remotePublicKey =
                try Curve25519.KeyAgreement.PublicKey(
                    rawRepresentation: peerPublicKey
                )

            let sharedSecret =
                try privateKey.sharedSecretFromKeyAgreement(
                    with: remotePublicKey
                )

            let publicKeys = [
                publicKey,
                peerPublicKey
            ].sorted {
                $0.lexicographicallyPrecedes($1)
            }

            var sharedInfo = Data(
                "EXTREME|PAIRING|v1|".utf8
            )

            sharedInfo.append(
                Data(pairingID.uuidString.lowercased().utf8)
            )

            for key in publicKeys {
                sharedInfo.append(key)
            }

            return sharedSecret.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: salt,
                sharedInfo: sharedInfo,
                outputByteCount: 32
            )

        } catch {
            throw EXTREMEError.authenticationFailed
        }
    }
}
