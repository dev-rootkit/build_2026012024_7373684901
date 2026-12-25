import Foundation

enum EXTREMEError: Error, Equatable {

    case invalidConfiguration
    case unsupportedProtocolVersion

    case invalidMessageEnvelope
    case authenticationFailed
    case unsupportedAlgorithm

    case keyNotFound
    case keyNotVerified
    case keyRevoked

    case pairingExpired
    case pairingRejected
    case pairingAlreadyUsed

    case backupIntegrityFailure
    case backupDecryptionFailure

    case persistenceUnavailable
    case operationUnavailable

    case encodingFailed
    case decodingFailed
}
