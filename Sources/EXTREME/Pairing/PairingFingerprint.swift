import Foundation
import CryptoKit

enum PairingFingerprint {

    static func generate(
        pairingID: UUID,
        publicKeyA: Data,
        publicKeyB: Data
    ) throws -> String {

        guard publicKeyA.count == 32,
              publicKeyB.count == 32 else {
            throw EXTREMEError.invalidConfiguration
        }

        let sortedKeys = [
            publicKeyA,
            publicKeyB
        ].sorted {
            $0.lexicographicallyPrecedes($1)
        }

        var transcript = Data(
            "EXTREME|FINGERPRINT|v1|".utf8
        )

        transcript.append(
            Data(pairingID.uuidString.lowercased().utf8)
        )

        for key in sortedKeys {
            transcript.append(key)
        }

        let digest = SHA256.hash(data: transcript)

        return digest
            .prefix(16)
            .map { String(format: "%02X", $0) }
            .joined()
    }
}
