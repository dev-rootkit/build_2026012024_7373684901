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


/// Lifecycle/trust state presented by the key manager.
public enum EXTREMEKeyStatus: String, CaseIterable {
    case active = "Active"
    case pending = "Pending"
    case verified = "Verified"
    case revoked = "Revoked"
    case archived = "Archived"
}

/// Public, non-secret description of one key belonging to a Telegram chat.
public struct EXTREMEKeyInfo: Equatable {
    public let keyID: String
    public let fingerprint: String
    public let status: EXTREMEKeyStatus
    public let createdAt: Date
    public let updatedAt: Date
    public let canEncrypt: Bool
    public let canDecrypt: Bool

    public init(
        keyID: String,
        fingerprint: String,
        status: EXTREMEKeyStatus,
        createdAt: Date,
        updatedAt: Date,
        canEncrypt: Bool,
        canDecrypt: Bool
    ) {
        self.keyID = keyID
        self.fingerprint = fingerprint
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.canEncrypt = canEncrypt
        self.canDecrypt = canDecrypt
    }
}

/// Metadata only. Opening a selection still validates the Keychain material.
public struct EXTREMESavedPairing {
    public let pairingID: UUID
    public let fingerprint: String
    public let canEncrypt: Bool

    static func candidates(
        in chat: TelegramChatIdentity,
        records: [ScopedPairingRecord],
        keys: [ScopedChatKeyReference: ScopedManagedKey]
    ) throws -> [EXTREMESavedPairing] {
        var result: [EXTREMESavedPairing] = []
        for record in records where record.chat == chat && record.status == .verified {
            let reference = try ScopedChatKeyReference(chat: chat, keyID: record.keyID)
            guard let key = keys[reference], key.reference == reference,
                  key.state.canDecrypt else { continue }
            result.append(EXTREMESavedPairing(
                pairingID: record.pairingID,
                fingerprint: record.fingerprint,
                canEncrypt: key.state.canEncrypt
            ))
        }
        return result.sorted {
            if $0.canEncrypt != $1.canEncrypt { return $0.canEncrypt }
            return $0.pairingID.uuidString < $1.pairingID.uuidString
        }
    }
}

/// Opaque handle for a verified conversation. Callers cannot choose its key ID
/// or shared cryptographic conversation identifier.
public final class EXTREMEConversation {
    fileprivate let session: ScopedConversationSession

    public func matches(accountID: Int64, peerNamespace: EXTREMEPeerNamespace, peerID: Int64) -> Bool {
        let chat = self.session.chat
        return chat.accountID == accountID && chat.peerID == peerID &&
            chat.peerNamespace.rawValue == peerNamespace.rawValue
    }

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
    private let keyExportService: KeyExportService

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
            let exporter = KeyExportService(keyAccessService: access)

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
            self.keyExportService = exporter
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
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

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

    /// Lists authenticated candidates for explicit user selection. No implicit
    /// session registration, legacy numeric lookup or "first key wins" policy.
    public func savedPairings(
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> [EXTREMESavedPairing] {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
        do {
            let chat = try Self.makeIdentity(
                accountID: accountID, peerNamespace: peerNamespace, peerID: peerID
            )
            return try EXTREMESavedPairing.candidates(
                in: chat, records: pairingRecordStore.loadAll(), keys: keyManager.scopedKeys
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
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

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


    /// Lists every key scoped to the supplied Telegram chat. Only non-secret
    /// metadata is returned; key material never leaves Keychain through this API.
    public func keys(
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> [EXTREMEKeyInfo] {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let chat = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
                peerID: peerID
            )
            return keyManager.scopedKeys.values
                .filter { $0.reference.chat == chat }
                .map { managed in
                    let status: EXTREMEKeyStatus
                    switch managed.state.lifecycle {
                    case .revoked:
                        status = .revoked
                    case .archived:
                        status = .archived
                    case .active:
                        switch managed.state.trust {
                        case .pending:
                            status = .pending
                        case .paired:
                            status = .active
                        case .verified:
                            status = .verified
                        }
                    }
                    return EXTREMEKeyInfo(
                        keyID: managed.state.keyID,
                        fingerprint: managed.fingerprint,
                        status: status,
                        createdAt: managed.state.createdAt,
                        updatedAt: managed.state.updatedAt,
                        canEncrypt: managed.state.canEncrypt,
                        canDecrypt: managed.state.canDecrypt
                    )
                }
                .sorted { $0.createdAt > $1.createdAt }
        } catch {
            throw Self.map(error)
        }
    }


    /// Exports verified key material as a password-protected .extremekey file.
    /// A minimum 12-character password is required; the password is never stored.
    public func exportKey(
        _ keyID: String,
        password: String,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> Data {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let chat = try Self.makeIdentity(accountID: accountID, peerNamespace: peerNamespace, peerID: peerID)
            let managed = try keyManager.scopedKey(for: chat, keyID: keyID)
            let reference = try ScopedChatKeyReference(chat: chat, keyID: keyID)
            guard let pairingRecord = try pairingRecordStore.loadAll().first(where: {
                $0.pairingID == UUID(uuidString: keyID)
            }) else {
                throw EXTREMEError.keyNotFound
            }
            return try keyExportService.export(
                reference: reference,
                managedKey: managed,
                pairingRecord: pairingRecord,
                password: password
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Imports a password-protected v2 .extremekey package into the selected local chat.
    /// The package is authenticated before any persistent state is changed; local Telegram
    /// account/peer identifiers are rebound to the destination chat rather than trusted
    /// from the source device.
    public func importKey(
        _ data: Data,
        password: String,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws -> EXTREMEKeyInfo {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let destinationChat = try Self.makeIdentity(
                accountID: accountID,
                peerNamespace: peerNamespace,
                peerID: peerID
            )
            let imported = try keyExportService.importBackup(
                data: data,
                password: password,
                destinationChat: destinationChat
            )
            let reference = imported.material.reference
            guard keyManager.scopedKeys[reference] == nil,
                  !(try pairingRecordStore.loadAll().contains {
                      $0.pairingID == imported.pairingRecord.pairingID
                  }) else {
                throw EXTREMEError.invalidConfiguration
            }

            try pairingRecordStore.save(imported.pairingRecord)
            do {
                try materialRepository.save(imported.material)
            } catch {
                try? pairingRecordStore.delete(pairingID: imported.pairingRecord.pairingID)
                throw error
            }
            do {
                try keyManager.addScopedKey(imported.managedKey)
            } catch {
                try? materialRepository.delete(for: reference)
                try? pairingRecordStore.delete(pairingID: imported.pairingRecord.pairingID)
                throw error
            }

            let state = imported.managedKey.state
            let status: EXTREMEKeyStatus
            switch state.lifecycle {
            case .revoked:
                status = .revoked
            case .archived:
                status = .archived
            case .active:
                status = state.trust == .verified ? .verified : .pending
            }
            return EXTREMEKeyInfo(
                keyID: state.keyID,
                fingerprint: imported.managedKey.fingerprint,
                status: status,
                createdAt: state.createdAt,
                updatedAt: state.updatedAt,
                canEncrypt: state.canEncrypt,
                canDecrypt: state.canDecrypt
            )
        } catch {
            throw Self.map(error)
        }
    }

    /// Archives a key without deleting its secret, preserving historical decryption.
    public func archiveKey(
        _ keyID: String,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let chat = try Self.makeIdentity(accountID: accountID, peerNamespace: peerNamespace, peerID: peerID)
            try keyManager.archiveScopedKey(in: chat, keyID: keyID)
        } catch {
            throw Self.map(error)
        }
    }

    /// Revokes sending permission while retaining verified key material for history.
    public func revokeKey(
        _ keyID: String,
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let chat = try Self.makeIdentity(accountID: accountID, peerNamespace: peerNamespace, peerID: peerID)
            try keyManager.revokeScopedKey(in: chat, keyID: keyID)
        } catch {
            throw Self.map(error)
        }
    }

    /// Explicitly clears archived and revoked keys for this chat. This is the
    /// only public operation that removes historical decryption material.
    public func clearArchivedKeys(
        accountID: Int64,
        peerNamespace: EXTREMEPeerNamespace,
        peerID: Int64
    ) throws {
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }

        do {
            let chat = try Self.makeIdentity(accountID: accountID, peerNamespace: peerNamespace, peerID: peerID)
            let removable = keyManager.scopedKeys.values.filter {
                $0.reference.chat == chat &&
                ($0.state.lifecycle == .archived || $0.state.lifecycle == .revoked)
            }
            for managed in removable {
                let reference = managed.reference
                // Delete secret material first. If a later metadata write fails,
                // the remaining record is unusable and therefore fails closed.
                try materialRepository.delete(for: reference)
                try keyManager.removeScopedKey(reference)
                if let pairingID = UUID(uuidString: reference.keyID) {
                    try pairingRecordStore.delete(pairingID: pairingID)
                }
            }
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
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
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
        self.pairingStateLock.lock()
        defer { self.pairingStateLock.unlock() }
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
