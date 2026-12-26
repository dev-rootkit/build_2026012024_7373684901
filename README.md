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

Archived keys may be used for decryption only. Revoked keys cannot be used. Secret material is stored separately from authenticated metadata.

## Important integration status

The package is not yet wired into TelegramUI's outgoing or incoming message pipelines. Telegram composer modes in the fork remain fail-closed and block ordinary sending while a protected mode is selected. Do not remove those guards until encrypted send and receive, previews, accessibility, notifications, and all alternate send paths are integrated and tested together.

A full Telegram iOS build requires Apple's toolchain on macOS. Swift Package CI alone does not establish that the fork builds or that the feature works in Telegram.

## Security notes

- CE is obfuscation/encoding, not confidentiality or authentication.
- A Telegram invitation alone does not authenticate a peer against a man-in-the-middle attack; compare the complete fingerprint through an independent channel.
- Loss of local key material without a valid backup can make old messages unreadable.
- Protocol context currently uses the chat's numeric identifier; production integration must use a canonical account/peer identity and document migration/versioning.

## Telegram receive-side integration contract

The receive-side audit in the fork confirms that protected text cannot safely be decoded only inside the visible bubble node:

- `submodules/TelegramUI/Components/Chat/ChatMessageTextBubbleContentNode/Sources/ChatMessageTextBubbleContentNode.swift` reads `item.message.text` for the displayed text, quote matching, emoji handling, and selection/quote actions.
- `submodules/TelegramUI/Components/Chat/ChatMessageItemView/Sources/ChatMessageItemView.swift` builds VoiceOver labels, captions, and link accessibility data directly from `message.text`.
- `submodules/TelegramUI/Components/Chat/ChatMessageItemImpl/Sources/ChatMessageItemImpl.swift` carries the underlying message into the display item; changing only a bubble's local text would leave other consumers with ciphertext.

Therefore, receive integration must introduce a single, account-scoped decoded-message representation before display-item construction, and all text consumers must use that representation consistently. The integration must also cover chat-list previews, reply snippets, search indexing/results, notification content, translation, and accessibility. Unknown or unauthenticated EXTREME payloads must remain visibly marked as protected/unreadable; they must never be treated as ordinary plaintext or partially decoded. These paths have not yet been integrated or tested.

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

The legacy `key-metadata.json` file and `KeyMetadataRepository` are unchanged. There is deliberately no automatic migration from legacy numeric `chatID` metadata: the old format does not contain enough information to infer the Telegram account and peer namespace safely. The scoped metadata repository is groundwork only; the current `KeyManager`, pairing records, and protected-message service still use legacy identifiers.

### Composite-identity pairing metadata (schema v2)

`ScopedPairingRecord` and `ScopedPairingRecordStore` persist pairing records bound to `TelegramChatIdentity` (local account ID, peer namespace, and peer ID). The store uses a separate `scoped-pairings-v2.json` file, explicit schema version `2`, atomic writes, unique pairing IDs, HMAC-SHA256 authentication, and a domain-separated HKDF-derived authentication key. The legacy `pairings.json` / `PairingRecord` format remains unchanged and is not automatically mapped to a composite identity.

This is persistence groundwork only: the current `PairingManager`, invitation/session flow, and `PairingRecord` consumers have not yet been migrated to scoped records. Do not treat the scoped store alone as a completed end-to-end pairing workflow.

### Scoped pairing registration

`ScopedPairingManager` wraps the existing X25519/HKDF pairing sessions and tags each participant's result with that installation's local `TelegramChatIdentity`. The local account ID and peer ID are intentionally not added to the shared KDF transcript: these identifiers describe each participant's local Telegram view and can differ between devices, which would otherwise cause key derivation to disagree. The negotiated shared secret is instead stored under each participant's own composite Keychain reference.

`ScopedPairingResult` can produce a locally scoped pairing record, scoped Keychain material, and a `ScopedManagedKey`. A completed pairing is registered as `paired`, not `verified`; `canEncrypt` remains false until the full fingerprint is independently compared and the key is explicitly marked verified. `ScopedKeyRegistrationService` writes secret material to Keychain first and rolls it back if metadata registration fails. This does not yet connect the flow to Telegram UI or the message transport.

### Composite-identity protected text transport (protocol payload v2)

`KeyAccessService` now has scoped overloads that require a restored schema-v2 `KeyManager` store, a verified active key, and Keychain material under the exact local `ScopedChatKeyReference`. `ProtectedTextMessageService` has matching `protect` / `unprotect` overloads accepting the local `TelegramChatIdentity` plus a shared `conversationID` (the pairing UUID). The local account and peer identifiers are used only for local key lookup; they are deliberately excluded from AEAD associated data because the two participants have different local Telegram identities. The v2 AAD instead binds to a domain-separated, canonical encoding of the shared pairing UUID, which both endpoints obtain from the same pairing record. The authenticated plaintext marker is `EXTREME-TEXT-V2`; the legacy numeric-chat V1 methods remain available but are separate APIs and are not used as fallback.

Tests were added for E+CE round-trip between two different local account identities using the same shared pairing UUID, rejection when the pairing UUID differs, rejection when no scoped key exists for the local peer namespace, and denial of encryption while the key is only paired. This service is still not wired into TelegramUI's send/receive, notification, search, preview, or accessibility paths. Do not treat protocol-v2 support in this package as an integrated Telegram client feature.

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
