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


/// Global algorithm preference for newly encrypted messages.
/// The algorithm identifier is stored in each message envelope, so changing
/// this preference never changes how historical messages are decrypted.
public enum EXTREMEEncryptionAlgorithm: String, CaseIterable {
    case chaCha20Poly1305 = "ChaCha20-Poly1305"
    case aes256GCM = "AES-256-GCM"

    var internalValue: EncryptionAlgorithm {
        switch self {
        case .chaCha20Poly1305: return .chaCha20Poly1305
        case .aes256GCM: return .aes256GCM
        }
    }

    init(internalValue: EncryptionAlgorithm) {
        switch internalValue {
        case .chaCha20Poly1305: self = .chaCha20Poly1305
        case .aes256GCM: self = .aes256GCM
        }
    }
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

/// Public invitation payload. It contains only public pairing data, never the shared key.
public struct EXTREMEPairingInvitation: Equatable {
    public let pairingID: UUID
    public let payload: String
    public let expiresAt: Date

    public init(pairingID: UUID, payload: String, expiresAt: Date) {
        self.pairingID = pairingID
        self.payload = payload
        self.expiresAt = expiresAt
    }
}

/// Public response payload. It contains only the responder's public pairing data.
public struct EXTREMEPairingResponse: Equatable {
    public let pairingID: UUID
    public let payload: String

    public init(pairingID: UUID, payload: String) {
        self.pairingID = pairingID
        self.payload = payload
    }
}

/// Result shown to both participants for out-of-band fingerprint comparison.
public struct EXTREMEPairingCompletion: Equatable {
    public let pairingID: UUID
    public let fingerprint: String

    public init(pairingID: UUID, fingerprint: String) {
        self.pairingID = pairingID
        self.fingerprint = fingerprint
    }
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
    private final class SharedState {
        let lock = NSLock()
        var client: EXTREMEClient?
    }

    private static let sharedState = SharedState()

    /// Returns the process-wide client so in-progress pairing sessions survive
    /// navigation between Telegram chat screens. Initialization failures are
    /// not cached, allowing a later retry after Keychain becomes available.
    public static func shared() throws -> EXTREMEClient {
        let state = sharedState
        state.lock.lock()
        defer { state.lock.unlock() }
        if let client = state.client {
            return client
        }
        let client = try EXTREMEClient()
        state.client = client
        return client
    }

    /// Identifies EXTREME transport text without attempting to decrypt it.
    public static func isProtectedText(_ text: String) -> Bool {
        return text.hasPrefix("EXTREME1:")
    }

    private let pairingRecordStore: ScopedPairingRecordStore
    private let keyManager: KeyManager
    private let materialRepository: KeyMaterialRepository
    private let messageService: ProtectedTextMessageService
    private let scopedPairingManager: ScopedPairingManager
    private let keyRegistrationService: ScopedKeyRegistrationService
    private let pairingVerificationService: ScopedPairingVerificationService

    /// Process-wide algorithm preference for newly encrypted messages.
    /// Existing message envelopes retain their own algorithm identifiers.
    public var encryptionAlgorithm: EXTREMEEncryptionAlgorithm {
        get {
            EXTREMEEncryptionAlgorithm(
                internalValue: EncryptionAlgorithmPreferenceStore.shared.currentAlgorithm
            )
        }
        set {
            EncryptionAlgorithmPreferenceStore.shared.setAlgorithm(newValue.internalValue)
        }
    }

    // Pairing sessions intentionally remain in memory until registration succeeds.
    // If persistence fails after key agreement, the same derived result can be retried.
    private var initiatorSessions: [UUID: ScopedPairingInitiatorSession] = [:]
    private var responderSessions: [UUID: ScopedPairingResponderSession] = [:]
    private var initiatorResults: [UUID: ScopedPairingResult] = [:]
    private var responderResults: [UUID: ScopedPairingResult] = [:]
    private let pairingStateLock = NSLock()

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

            let usedInvitations = try UsedInvitationStore()
            let invitationManager = try PairingInvitationManager(store: usedInvitations)
            let basePairingManager = PairingManager(invitationManager: invitationManager)
            let scopedManager = ScopedPairingManager(baseManager: basePairingManager)

            self.pairingRecordStore = pairingStore
            self.keyManager = manager
            self.materialRepository = materials
            self.messageService = ProtectedTextMessageService(keyAccess: access)
            self.scopedPairingManager = scopedManager
            self.keyRegistrationService = ScopedKeyRegistrationService(
                keyManager: manager,
                materialRepository: materials,
                pairingRecordStore: pairingStore
            )
            self.pairingVerificationService = ScopedPairingVerificationService(
                keyManager: manager,
                pairingRecordStore: pairingStore
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Creates a ten-minute invitation for a specific local Telegram account and peer.
    /// The returned Base64 payload is suitable for a QR code or an authenticated manual transfer.
    public func createPairingInvitation(
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64,
        now: Date = Date()
    ) throws -> EXTREMEPairingInvitation {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        do {
            let chat = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
                peerID: peerID
            )
            let initiation = try scopedPairingManager.startInitiation(for: chat, now: now)
            let session = scopedPairingManager.initiatorSession(for: initiation)
            initiatorSessions[initiation.invitation.pairingID] = session
            return EXTREMEPairingInvitation(
                pairingID: initiation.invitation.pairingID,
                payload: try Self.encodePayload(initiation.invitation),
                expiresAt: initiation.invitation.expiresAt
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Accepts an invitation and returns a public response payload.
    /// The invitation is one-time-use and expires after its protocol validity window.
    public func createPairingResponse(
        to invitationPayload: String,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64,
        now: Date = Date()
    ) throws -> EXTREMEPairingResponse {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        do {
            let invitation: PairingInvitation = try Self.decodePayload(invitationPayload)
            let chat = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
                peerID: peerID
            )
            let session = try scopedPairingManager.createResponderSession(
                from: invitation,
                for: chat,
                now: now
            )
            responderSessions[invitation.pairingID] = session
            return EXTREMEPairingResponse(
                pairingID: invitation.pairingID,
                payload: try Self.encodePayload(session.response)
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Completes the initiator side and persists the paired key.
    /// The returned fingerprint must be compared with the other participant's full fingerprint.
    public func completeInitiatedPairing(
        pairingID: UUID,
        responsePayload: String,
        now: Date = Date()
    ) throws -> EXTREMEPairingCompletion {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        do {
            let result: ScopedPairingResult
            if let pending = initiatorResults[pairingID] {
                result = pending
            } else {
                guard let session = initiatorSessions[pairingID] else {
                    throw EXTREMEError.operationUnavailable
                }
                let response: PairingResponse = try Self.decodePayload(responsePayload)
                result = try session.complete(with: response, now: now)
                initiatorResults[pairingID] = result
            }

            let keyID = pairingID.uuidString.lowercased()
            let record = try result.makeRecord(keyID: keyID)
            try keyRegistrationService.register(result, keyID: keyID, now: now)
            initiatorSessions.removeValue(forKey: pairingID)
            initiatorResults.removeValue(forKey: pairingID)
            return EXTREMEPairingCompletion(pairingID: pairingID, fingerprint: record.fingerprint)
        } catch {
            throw Self.map(error)
        }
    }

    /// Completes the responder side and persists the paired key.
    public func completeAcceptedPairing(
        pairingID: UUID,
        now: Date = Date()
    ) throws -> EXTREMEPairingCompletion {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        do {
            let result: ScopedPairingResult
            if let pending = responderResults[pairingID] {
                result = pending
            } else {
                guard let session = responderSessions[pairingID] else {
                    throw EXTREMEError.operationUnavailable
                }
                result = try session.complete(now: now)
                responderResults[pairingID] = result
            }

            let keyID = pairingID.uuidString.lowercased()
            let record = try result.makeRecord(keyID: keyID)
            try keyRegistrationService.register(result, keyID: keyID, now: now)
            responderSessions.removeValue(forKey: pairingID)
            responderResults.removeValue(forKey: pairingID)
            return EXTREMEPairingCompletion(pairingID: pairingID, fingerprint: record.fingerprint)
        } catch {
            throw Self.map(error)
        }
    }

    /// Cancels any in-memory pairing session. An already shared invitation cannot be remotely revoked.
    public func cancelPairing(pairingID: UUID) {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        initiatorSessions.removeValue(forKey: pairingID)
        responderSessions.removeValue(forKey: pairingID)
        initiatorResults.removeValue(forKey: pairingID)
        responderResults.removeValue(forKey: pairingID)
    }

    /// Confirms the complete fingerprint entered after comparing it out of band.
    public func verifyPairing(
        pairingID: UUID,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64,
        fingerprint: String,
        now: Date = Date()
    ) throws {
        do {
            let chat = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
                peerID: peerID
            )
            try pairingVerificationService.verify(
                pairingID: pairingID,
                in: chat,
                enteredFingerprint: fingerprint,
                now: now
            )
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
            let identity = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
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

    private static func makeIdentity(
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> TelegramChatIdentity {
        let namespace: TelegramPeerNamespace
        switch peerNamespace {
        case .user:
            namespace = .user
        case .legacyGroup:
            namespace = .legacyGroup
        case .channel:
            namespace = .channel
        }
        return try TelegramChatIdentity(
            accountID: accountID,
            peerNamespace: namespace,
            peerID: peerID
        )
    }

    private static func encodePayload<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value).base64EncodedString()
    }

    private static func decodePayload<T: Decodable>(_ payload: String) throws -> T {
        guard payload.utf8.count <= 16_384,
              let data = Data(base64Encoded: payload) else {
            throw EXTREMEError.invalidMessageEnvelope
        }
        return try JSONDecoder().decode(T.self, from: data)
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
