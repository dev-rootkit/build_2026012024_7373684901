# EXTREME

A cryptographic extension module for a Telegram iOS fork. This repository is a Swift Package and is not, by itself, a working Telegram client.

## Message modes

| Mode | Module support | Security properties |
|---|---|---|
| Normal | Telegram's ordinary message pipeline | No EXTREME protection |
| CE | `CustomEncodingMessageService` | Reversible text transformation only; **not encryption** |
| E | `ProtectedTextMessageService` | ChaCha20-Poly1305 or AES-256-GCM authenticated encryption |
| E+CE | `ProtectedTextMessageService` | Reversible transformation inside authenticated encryption |

The CE transform uses a Windows-1251/UTF-8 round trip to produce a mojibake-like representation. Some Unicode text cannot be represented and is rejected rather than silently altered.

## Protected text transport

Encrypted messages use the textual prefix `EXTREME1:` followed by canonical Base64 of the binary envelope.

The binary envelope contains:
- magic `EXTREME`, protocol version, and algorithm identifier;
- UTF-8 key identifier;
- 96-bit AEAD nonce;
- ciphertext length and ciphertext;
- 128-bit authentication tag.

The encrypted payload carries an authenticated mode marker (`E` or `E+CE`). The legacy V1 associated data binds the envelope to the protocol domain and numeric chat identifier. The service rejects source plaintext above 3072 UTF-8 bytes before encryption and caps the final transport string at 4096 UTF-8 bytes. The final cap is authoritative because Base64 and CE can expand content; these are EXTREME transport bounds, not a guarantee of Telegram API acceptance or a mapping to Telegram's text-length rules.

## Key handling

Key encryption access requires:
- authenticated metadata storage to have been restored;
- an active, verified key for encryption;
- secret key material to be available from Keychain.

Archived and revoked verified keys may be used for historical decryption only; neither may encrypt new messages. Revocation does not automatically erase local key material. Secret material is stored separately from authenticated metadata.

## Important integration status

Outgoing protected sending is not yet wired into TelegramUI. Incoming rendering is partially integrated in the primary bubble and VoiceOver, with protected chat-list previews, ciphertext-only notifications, and generic reply-header previews. A centralized decoded-message model and the remaining secondary surfaces are still incomplete. Composer guards remain fail-closed; do not remove them until the supported encrypted text send and receive paths are integrated and verified together.

A full Telegram iOS build requires Apple's toolchain on macOS. Swift Package CI alone does not establish that the fork builds or that the feature works in Telegram.

## Security notes

- CE is obfuscation/encoding, not confidentiality or authentication.
- A Telegram invitation alone does not authenticate a peer against a man-in-the-middle attack; compare the complete fingerprint through an independent channel.
- Loss of local key material without a valid backup can make old messages unreadable.
- Legacy V1 APIs still use a numeric chat identifier and must not be used for new integrations. The scoped V2 path uses composite local account/peer identity for key lookup and the shared pairing UUID for authenticated conversation context.

## Telegram receive-side integration contract

The receive-side audit in the fork confirms that protected text cannot safely be decoded only inside the visible bubble node:

- `submodules/TelegramUI/Components/Chat/ChatMessageTextBubbleContentNode/Sources/ChatMessageTextBubbleContentNode.swift` reads `item.message.text` for the displayed text, quote matching, emoji handling, and other presentation paths. Decrypted protected-message copying, forwarding, and editing are disabled by product design.
- `submodules/TelegramUI/Components/Chat/ChatMessageItemView/Sources/ChatMessageItemView.swift` builds VoiceOver labels, captions, and link accessibility data directly from `message.text`.
- `submodules/TelegramUI/Components/Chat/ChatMessageItemImpl/Sources/ChatMessageItemImpl.swift` carries the underlying message into the display item; changing only a bubble's local text would leave other consumers with ciphertext.

Therefore, receive integration must introduce a single, account-scoped decoded-message representation before display-item construction, and all text consumers must use that representation consistently. The integration must also cover chat-list previews, reply snippets, search indexing/results, notification content, translation, and accessibility. Unknown or unauthenticated EXTREME payloads must remain visibly marked as protected/unreadable; they must never be treated as ordinary plaintext or partially decoded. Only the primary bubble, VoiceOver, chat-list preview, notification ciphertext, and reply-header placeholder paths have partial source integration; a centralized decoded-message model and remaining surfaces are still incomplete and unverified.

## Composite Telegram chat identity groundwork

The module now defines `TelegramChatIdentity` as the tuple of local account ID, peer namespace (`user`, `legacyGroup`, or `channel`), and peer ID. It also exposes a deterministic, versioned big-endian context representation and `ScopedChatKeyReference`. Unit tests assert that identical numeric peer IDs in different accounts or namespaces remain distinct.

This remains a parallel, versioned storage/API path rather than an automatic migration. Legacy `ChatKeyReference` and V1 message APIs still use numeric chat IDs; scoped-v2 key metadata, Keychain material, pairing records, key access, and V2 message transport now use composite local identity for key lookup. Do not mix legacy and scoped records or enable protected sending until Telegram integration uses the scoped APIs end to end. Legacy records must not be auto-mapped unless the owning Telegram account and peer namespace can be proven unambiguously.

## Identity and protocol-context requirement

The legacy V1 key reference and AEAD context use only a numeric chat identifier and are not sufficient as a production identity boundary across multiple Telegram accounts or peer-ID namespaces. The scoped V2 key lookup uses a canonical composite local identity, while the V2 AEAD context uses the shared pairing UUID so both participants can authenticate the same conversation despite having different local Telegram account and peer IDs. The migration remains versioned and fails closed when an old record cannot be mapped unambiguously. Do not reuse the legacy V1 context as a production protocol contract.

### Composite identity Keychain groundwork

`KeychainKeyStore` now has a distinct scoped-v2 namespace keyed by the canonical `TelegramChatIdentity` bytes plus key ID. The legacy numeric-chat account naming remains unchanged so existing Keychain entries are not orphaned by this groundwork. `ScopedKeyMaterial` and `KeyMaterialRepository` expose save/load/delete operations for scoped references, with tests for isolation across accounts and peer namespaces and for separation from legacy entries.

Scoped authenticated metadata, `KeyManager` APIs, pairing records, and V2 protected-message AAD now have parallel schema-v2 implementations. They are not yet integrated into TelegramUI and must be tested together before production sending.

### Versioned scoped key metadata (schema v2)

`ScopedKeyMetadataRepository` stores non-secret key metadata in a dedicated `scoped-key-metadata-v2.json` file. Its authenticated payload carries an explicit schema version (`2`), validates unique composite chat/key references, writes atomically, and derives a domain-separated HMAC key from the local integrity key. `ScopedManagedKey` validates that its embedded key ID matches the scoped reference and normalizes the fingerprint.

The legacy `key-metadata.json` file and `KeyMetadataRepository` are unchanged. There is deliberately no automatic migration from legacy numeric `chatID` metadata: the old format does not contain enough information to infer the Telegram account and peer namespace safely. The legacy repositories and numeric-chat APIs remain for compatibility, but `EXTREMEClient` restores and uses the scoped-v2 key metadata, pairing records, and session-bound protected-text APIs for new integration.

### Composite-identity pairing metadata (schema v2)

`ScopedPairingRecord` and `ScopedPairingRecordStore` persist pairing records bound to `TelegramChatIdentity` (local account ID, peer namespace, and peer ID). The store uses a separate `scoped-pairings-v2.json` file, explicit schema version `2`, atomic writes, unique pairing IDs, HMAC-SHA256 authentication, and a domain-separated HKDF-derived authentication key. The legacy `pairings.json` / `PairingRecord` format remains unchanged and is not automatically mapped to a composite identity.

The legacy `PairingManager` and `PairingRecord` APIs remain for compatibility. The public `EXTREMEClient` flow uses `ScopedPairingManager`, scoped records, scoped key registration, and scoped verification. Telegram UI exposes the manual exchange flow, but QR presentation and polished management remain outstanding.

### Scoped pairing registration

`ScopedPairingManager` wraps the existing X25519/HKDF pairing sessions and tags each participant's result with that installation's local `TelegramChatIdentity`. The local account ID and peer ID are intentionally not added to the shared KDF transcript: these identifiers describe each participant's local Telegram view and can differ between devices, which would otherwise cause key derivation to disagree. The negotiated shared secret is instead stored under each participant's own composite Keychain reference.

`ScopedPairingResult` can produce a locally scoped pairing record, scoped Keychain material, and a `ScopedManagedKey`. A completed pairing is registered as `paired`, not `verified`; `canEncrypt` remains false until the full fingerprint is independently compared and the key is explicitly marked verified. `ScopedKeyRegistrationService` writes secret material to Keychain first and rolls it back if metadata registration fails. This does not yet connect the flow to Telegram UI or the message transport.

### Composite-identity protected text transport (protocol payload v2)

`KeyAccessService` now has scoped overloads that require a restored schema-v2 `KeyManager` store, a verified active key, and Keychain material under the exact local `ScopedChatKeyReference`. `ProtectedTextMessageService` has matching `protect` / `unprotect` overloads accepting the local `TelegramChatIdentity` plus a shared `conversationID` (the pairing UUID). The local account and peer identifiers are used only for local key lookup; they are deliberately excluded from AEAD associated data because the two participants have different local Telegram identities. The v2 AAD instead binds to a domain-separated, canonical encoding of the shared pairing UUID, which both endpoints obtain from the same pairing record. The authenticated plaintext marker is `EXTREME-TEXT-V2`; the legacy numeric-chat V1 methods remain available but are separate APIs and are not used as fallback.

Tests were added for E+CE round-trip between two different local account identities using the same shared pairing UUID, rejection when the pairing UUID differs, rejection when no scoped key exists for the local peer namespace, and denial of encryption while the key is only paired. Protected sending is still not wired into TelegramUI. Receive-side integration is partial as documented above; notifications, previews, and accessibility have dedicated guards, but the complete centralized display model and remaining surfaces are not finished. Do not treat protocol-v2 support in this package as a fully integrated Telegram client feature.

### Scoped pairing registration and verification

Completed scoped pairings are now registered together with their authenticated schema-v2 pairing record, scoped key metadata, and device-local Keychain secret. Registration rejects duplicate pairing IDs and rolls back the pairing record/key material if a later persistence step fails. A separate `ScopedPairingVerificationService` requires the full 32-character pairing fingerprint (case-insensitive; spaces and colons may be omitted), checks the pairing ID and local composite chat identity, and transitions the pairing record and key trust from paired to verified. The `KeyManager`'s durable verified state remains the actual encryption gate; a pairing display record alone cannot enable sends.

This registration/verification flow is still package-level groundwork. It is not yet invoked by Telegram UI, and cross-process file locking / multi-process coordination has not been implemented. Tests were updated but have not yet been run in this work session.

### Validated conversation sessions

The unscoped V1 methods that accept only a numeric `chatID`, and the transitional V2 methods that accept chat identity, pairing UUID, and key ID as separate arguments, are deprecated. New integrations should use only the session-bound `protect(_:in:mode:)` and `unprotect(_:in:)` APIs. This is a migration warning rather than a hard removal: legacy tests and compatibility code remain until their callers are migrated.

`ScopedConversationSession.open(...)` is the preferred entry point for V2 protected text. It loads an authenticated pairing record by pairing UUID, verifies that its stored composite Telegram identity matches the local chat, requires both the pairing record and scoped key metadata to be verified, and confirms that the 32-byte secret is still present in the device Keychain. The resulting session carries the chat identity, shared pairing UUID, and key ID as one validated handle. New `ProtectedTextMessageService` overloads accept this session rather than three independent caller-supplied values. The `KeyAccessService` still checks current key lifecycle/trust on every encrypt/decrypt operation, so a previously opened session does not override later revocation.

Fingerprint verification is retryable across the two authenticated metadata stores: the `KeyManager` send gate is advanced first, and the pairing record is marked verified afterward. If the second persistence step fails, session opening remains blocked until a retry reconciles the record. Package tests now cover session identity mismatch, unknown pairing IDs, and a session-bound protected-text round trip. These are source-level tests; no build/test result is claimed here.

## Public host-application API

`EXTREMEClient` is the narrow public entry point intended for TelegramUI integration. It restores authenticated scoped metadata during initialization and opens only a locally verified pairing. In TelegramUI, use `try EXTREMEClient.shared()` so an in-progress pairing session survives navigation between chat screens; the shared accessor retries initialization if Keychain is temporarily unavailable.

The host supplies its local Telegram account and peer identity; it does not supply a key ID or shared cryptographic conversation ID. The returned `EXTREMEConversation` is an opaque handle that can be used only with the client that opened it.

Example:

```swift
let extreme = try EXTREMEClient()
let conversation = try extreme.openConversation(
    pairingID: pairingID,
    accountID: telegramAccountId,
    peerNamespace: .user,
    peerID: telegramPeerId
)

let wireText = try extreme.protectText(
    draft,
    in: conversation,
    mode: .encrypted
)
```

`EXTREMEClient` currently exposes protected text modes E and E+CE. CE-only remains a reversible encoding service and is not encryption. The facade does not itself connect to Telegram's outgoing or incoming message pipelines; host integration must still preserve fail-closed behavior and complete the receive-side audit described in [the Telegram Bazel integration plan](docs/TELEGRAM_BAZEL_INTEGRATION_PLAN.md).

### Public pairing API

The public facade now exposes the complete local pairing lifecycle without exposing raw symmetric keys:

1. The initiating client calls `createPairingInvitation(...)` and displays the returned public payload as a QR code or transfers it through an authenticated channel.
2. The receiving client calls `createPairingResponse(to:...)` and returns the response payload.
3. The initiator calls `completeInitiatedPairing(pairingID:responsePayload:)`; the receiver calls `completeAcceptedPairing(pairingID:)`.
4. Both participants compare the full fingerprint independently, then call `verifyPairing(...fingerprint:)` with the fingerprint they received out of band.
5. Only after verification can `openConversation(...)` succeed and protected sending be enabled.

The invitation lifetime is ten minutes and invitations are one-time-use. The invitation and response payloads contain public protocol data only. The client keeps unfinished pairing sessions in memory; if the app is closed before completion, the pairing must be restarted. A locally cancelled invitation cannot be remotely revoked after it has already been shared.

Example of the public API shape:

```swift
let invitation = try initiator.createPairingInvitation(
    accountID: localAccountId,
    peerNamespace: .user,
    peerID: peerId
)

let response = try receiver.createPairingResponse(
    to: invitation.payload,
    accountID: receiverAccountId,
    peerNamespace: .user,
    peerID: samePeerId
)

let first = try initiator.completeInitiatedPairing(
    pairingID: invitation.pairingID,
    responsePayload: response.payload
)
let second = try receiver.completeAcceptedPairing(
    pairingID: invitation.pairingID
)

// Compare the complete fingerprints out of band before verifying either side.
try initiator.verifyPairing(
    pairingID: invitation.pairingID,
    accountID: localAccountId,
    peerNamespace: .user,
    peerID: peerId,
    fingerprint: fingerprintReadFromReceiver
)
```

The Telegram fork now exposes a basic manual copy/paste pairing flow, fingerprint verification, and reopening of a verified pairing from the composer menu. QR presentation and polished persistent pairing management remain future work. The process-local display registry must be repopulated by reopening a verified pairing after app restart. This UI work does not by itself make protected sending available.


### Protected message display registry

`EXTREMEConversationRegistry` holds opaque verified conversation handles in process memory and resolves `EXTREME1:` transport strings for Telegram's renderers. It returns a protected/unavailable result rather than falling back to raw transport text when no verified session exists or decryption fails. The Telegram integration currently uses it for the primary message bubble and VoiceOver text. Chat-list previews now show a generic protected-message label instead of the transport payload, and the notification extension preserves the stored ciphertext rather than trusting a server-provided preview. Reply headers now replace protected message text and quoted transport envelopes with a generic protected-message label. Telegram server-side search remains ciphertext-only (so it does not expose plaintext, but cannot search decrypted text locally); other secondary surfaces still require audit and integration.


## Product requirements baseline (EXTREME v1)

This section is the functional product specification. It supersedes any older wording elsewhere in this README where the implementation status or intended behavior differs. A requirement listed here is not evidence that it is already implemented.

### 1. EXTREME Mode

The composer mode control sits beside the message input and opens a menu with full mode names:

| Mode | Short label |
|---|---|
| Normal | N |
| Custom Encoding | CE |
| Encrypted | E |
| Encrypted + Custom Encoding | E+CE |

The short label belongs inside the padlock artwork. Normal uses graphite; CE, E, and E+CE use purple. The selected mode starts as Normal on every app launch. After a successful send it resets to Normal; after a failed send it remains selected. CE may be used alone or combined with encryption. These are required UI/state semantics; current integration has a mode selector, but exact artwork, colors, launch reset, and success/failure transitions are not yet confirmed complete.

### 2. EXTREME Encryption

Supported authenticated-encryption algorithms are ChaCha20-Poly1305 and AES-256-GCM. The algorithm preference is global and applies to newly created messages. Each message envelope must identify its algorithm so older messages continue to decrypt with the algorithm used when they were created. Changing the global preference must not reset keys, pairing records, or verification state. Use platform/standard cryptographic implementations; do not invent cryptographic primitives.

The module persists a global algorithm preference for new messages (ChaCha20-Poly1305 by default, or AES-256-GCM) and exposes it through `EXTREMEClient.encryptionAlgorithm`. The Telegram composer action sheet now exposes both choices. The selected algorithm is recorded in each envelope; decryption dispatches from the envelope's algorithm identifier, so changing the preference does not affect historical messages or key verification. A dedicated settings screen and build verification remain outstanding.

### 3. EXTREME Keys

The key-management screen must show all keys associated with the selected chat together, with these lifecycle/trust statuses: Active, Pending, Verified, Revoked, Archived.

Required actions:
- View Fingerprint
- Verify Fingerprint
- Rotate Key
- Archive Key
- Revoke Key
- Export Key

Fingerprints are displayed as hexadecimal. Each chat has a separate key set. Archived keys are decrypt-only: they can open older messages but cannot encrypt new messages. Revoking a key must not automatically destroy the ability to decrypt historical messages. Clearing the archive is a separate explicit action.

The module and Telegram composer expose a per-chat key manager that lists all scoped keys together with HEX fingerprints, timestamps, status, and send/decrypt permissions. The UI provides fingerprint viewing/copying, fingerprint verification for paired keys, archive, revoke, explicit archive clearing with confirmation, a new-pairing flow for rotation, and password-protected `.extremekey` export/import. Format v2 packages the secret, scoped key metadata, and verified pairing transcript together under PBKDF2-HMAC-SHA256 (600,000 iterations) and AES-256-GCM. Import authenticates and validates the package before writing, verifies the secret fingerprint, and rebinds local account/chat identifiers to the destination Telegram chat; it does not overwrite existing keys. Legacy v1 exports lack the pairing transcript and cannot restore a verified conversation. Rotation intentionally leaves the prior key active until the replacement is paired and verified. `canEncrypt` remains restricted to active + verified keys, while `canDecrypt` is based on verified trust and retained key material; archived and revoked verified keys remain decrypt-only until explicit archive clearing. The UI and import/export path are source-integrated but have not been built or tested after these changes.

### 4. EXTREME Pairing

Pairing must support both QR code and Telegram invitation transfer. Invitations expire after 10 minutes, are one-time-use, and can be manually cancelled. X25519 plus HKDF derives the shared secret. Both users must compare the complete fingerprint through an independent trusted channel. Neither QR nor a Telegram invitation authenticates the peer by itself. Protected sending is forbidden until status Verified.

The module's invitation API documents a 10-minute lifetime and one-time use. Telegram UI implements manual copy/paste exchange, QR display and scanning for both invitations and responses, fingerprint verification, and local cancellation of pending sessions. Local cancellation cannot retract a payload already delivered to another person; it invalidates only the local pending session.

### 5. EXTREME Security

Required app-level access controls:
- 8-digit PIN;
- Face ID as an alternative unlock method;
- automatic lock after 5 minutes in the background;
- unlock required after app restart;
- 30-second lockout after 5 incorrect PIN attempts;
- key deletion never happens automatically;
- protected content is hidden while EXTREME is locked.

The PIN must never be stored in plaintext. A production design must use a suitable salted password/PIN derivation and protected verification material, with careful consideration of the limited entropy of an 8-digit PIN and iOS Keychain/Secure Enclave capabilities. These controls are product requirements, not currently integrated features.

### 6. EXTREME Backup

Required backup format: .extremebackup. The proposed individual-key export extension is .extremekey (replacing the earlier .ghostkey proposal).

Requirements:
- user-triggered manual backups;
- automatic backup after every key rotation;
- retain all backups until the user manually deletes them;
- password-protect backup contents;
- use Face ID to unlock locally stored backups;
- support restore on another device.

Individual-key `.extremekey` v2 export and cross-device import are implemented in source with authenticated AES-GCM encryption and PBKDF2-HMAC-SHA256. Whole-vault `.extremebackup`, automatic backup after rotation, backup retention management, and Face ID gating for locally stored backup files are not implemented. Automatic backup still requires a preconfigured secure encryption method; passwords must never be stored in plaintext.

### 7. EXTREME Notifications

Notifications show the sender's name and the protected ciphertext, never the decrypted protected message. Do not send a separate notification announcing successful decryption. Ordinary Telegram messages retain standard notification behavior. Ciphertext remains available in notifications even while EXTREME is locked.

The current fork has a notification guard that preserves the stored ciphertext for EXTREME payloads. Sender-name behavior and locked-state behavior still require end-to-end verification; no plaintext decryption should be added to the notification extension.

### 8. EXTREME Clipboard

Required behavior:
- clear copied EXTREME plaintext after 60 seconds;
- clear only if the clipboard still contains the exact text EXTREME copied, never overwrite newer user clipboard content;
- permit a deliberate manual copy of the original ciphertext;
- respect iOS background execution and pasteboard limitations.

This is not implemented. A background timer cannot be assumed to run reliably on iOS; implement best-effort expiration when the app is active and document platform limits. Do not promise guaranteed background clearing.

### Explicitly disabled protected-message operations

Copying decrypted protected messages, forwarding protected messages, and editing protected messages are disabled by design. Do not spend implementation effort on enabling or auditing these as user features. Keep the corresponding Telegram actions unavailable for protected messages. Manual copying of the original ciphertext is a separate, explicit clipboard feature.

### Product-wide invariants

- No plaintext fallback when encryption, verification, key access, or decoding fails.
- No protected send before Verified state and a valid active key.
- Archived keys may decrypt historical messages only; they never send.
- Revocation must not silently erase historical decryptability; archive clearing is explicit.
- Notifications and lock-screen surfaces never reveal protected plaintext.
- CE is reversible encoding, not cryptographic protection.
- Unsupported media and other non-text message types remain unavailable until separately designed and protected.
- The current implementation status must be documented separately from requirements; do not describe planned controls as shipped.
