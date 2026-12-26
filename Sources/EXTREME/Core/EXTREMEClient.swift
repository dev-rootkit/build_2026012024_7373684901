import Foundation

/// Peer namespace values are stable identifiers in EXTREME's local key store.
public enum EXTREMEPeerNamespace: String {
    case user
    case legacyGroup
    case channel
}

/// Protected text modes. Normal Telegram messages remain the responsibility of TelegramUI.
public enum EXTREMEProtectedMode {
    case encrypted
    case encryptedAndCustomEncoded
}

/// Stable, non-sensitive errors exposed to host applications.
public enum EXTREMEClientError: Error, Equatable {
    case invalidIdentity
    case pairingNotVerified
    case keyUnavailable
    case persistenceUnavailable
    case messageRejected
    case unsupportedProtocol
    case operationUnavailable
}

/// Opaque handle for a verified conversation. Callers cannot choose its key ID
/// or shared cryptographic conversation identifier.
public final class EXTREMEConversation {
    fileprivate let session: ScopedConversationSession

    fileprivate init(session: ScopedConversationSession) {
        self.session = session
    }
}

/// Narrow public entry point for TelegramUI and other host applications.
///
/// Initialization restores authenticated local metadata. A conversation can
/// be opened only when its pairing, trust metadata, and Keychain secret agree.
public final class EXTREMEClient {
    private let pairingRecordStore: ScopedPairingRecordStore
    private let keyManager: KeyManager
    private let materialRepository: KeyMaterialRepository
    private let messageService: ProtectedTextMessageService

    public init() throws {
        do {
            let pairingStore = try ScopedPairingRecordStore()
            let metadataStore = try ScopedKeyMetadataRepository()
            let manager = KeyManager()
            try manager.restoreScoped(from: metadataStore)

            let materials = KeyMaterialRepository()
            let access = KeyAccessService(
                keyManager: manager,
                materialRepository: materials
            )

            self.pairingRecordStore = pairingStore
            self.keyManager = manager
            self.materialRepository = materials
            self.messageService = ProtectedTextMessageService(keyAccess: access)
        } catch {
            throw Self.map(error)
        }
    }

    /// Opens a locally verified pairing for the specified Telegram account and peer.
    public func openConversation(
        pairingID: UUID,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> EXTREMEConversation {
        do {
            let namespace: TelegramPeerNamespace
            switch peerNamespace {
            case .user:
                namespace = .user
            case .legacyGroup:
                namespace = .legacyGroup
            case .channel:
                namespace = .channel
            }

            let identity = try TelegramChatIdentity(
                accountID: accountID,
                peerNamespace: namespace,
                peerID: peerID
            )
            let session = try ScopedConversationSession.open(
                pairingID: pairingID,
                in: identity,
                pairingRecordStore: pairingRecordStore,
                keyManager: keyManager,
                materialRepository: materialRepository
            )
            return EXTREMEConversation(session: session)
        } catch {
            throw Self.map(error)
        }
    }

    /// Encrypts text using only the verified key bound to this opaque conversation.
    public func protectText(
        _ plaintext: String,
        in conversation: EXTREMEConversation,
        mode: EXTREMEProtectedMode
    ) throws -> String {
        do {
            let internalMode: ProtectedTextMessageService.Mode
            switch mode {
            case .encrypted:
                internalMode = .encrypted
            case .encryptedAndCustomEncoded:
                internalMode = .encryptedAndCustomEncoded
            }
            return try messageService.protect(
                plaintext,
                in: conversation.session,
                mode: internalMode
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Decrypts a protected text payload using the same verified conversation binding.
    public func unprotectText(
        _ transportText: String,
        in conversation: EXTREMEConversation
    ) throws -> String {
        do {
            return try messageService.unprotect(
                transportText,
                in: conversation.session
            )
        } catch {
            throw Self.map(error)
        }
    }

    private static func map(_ error: Error) -> EXTREMEClientError {
        guard let error = error as? EXTREMEError else {
            return .operationUnavailable
        }
        switch error {
        case .invalidConfiguration:
            return .invalidIdentity
        case .keyNotVerified:
            return .pairingNotVerified
        case .keyNotFound, .keyRevoked:
            return .keyUnavailable
        case .persistenceUnavailable, .backupIntegrityFailure:
            return .persistenceUnavailable
        case .invalidMessageEnvelope, .authenticationFailed, .encodingFailed, .decodingFailed:
            return .messageRejected
        case .unsupportedProtocolVersion, .unsupportedAlgorithm:
            return .unsupportedProtocol
        case .pairingExpired, .pairingRejected, .pairingAlreadyUsed,
             .backupDecryptionFailure, .operationUnavailable:
            return .operationUnavailable
        }
    }
}
