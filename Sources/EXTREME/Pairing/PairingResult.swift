import Foundation
import CryptoKit

struct PairingResult {

    let pairingID: UUID
    let sharedKey: SymmetricKey
    let localPublicKey: Data
    let remotePublicKey: Data

    init(
        pairingID: UUID,
        sharedKey: SymmetricKey,
        localPublicKey: Data,
        remotePublicKey: Data
    ) throws {

        guard localPublicKey.count == 32,
              remotePublicKey.count == 32,
              sharedKey.bitCount == 256 else {
            throw EXTREMEError.invalidConfiguration
        }

        self.pairingID = pairingID
        self.sharedKey = sharedKey
        self.localPublicKey = localPublicKey
        self.remotePublicKey = remotePublicKey
    }
}
