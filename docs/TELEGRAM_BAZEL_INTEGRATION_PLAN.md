# TelegramUI integration readiness

Status: public facade, Bazel vendoring, Telegram identity adapter, manual pairing UI, and initial protected-message rendering hooks are implemented in source. No Telegram build or tests have been run for these integration changes. Protected sending remains fail-closed.

## Verified repository facts

- The Swift package targets iOS 15 and macOS 12.
- Its source types, including `ScopedConversationSession`, `TelegramChatIdentity`, `ScopedPairingRecordStore`, `KeyManager`, and `ProtectedTextMessageService`, currently use Swift's default internal access level.
- The Telegram fork builds `TelegramUI` as a Bazel `swift_library` from `Sources/**/*.swift` in `submodules/TelegramUI/BUILD`.
- TelegramUI's Bazel target declares the vendored `//submodules/EXTREME:EXTREME` dependency; the integration remains build-unverified.
- The Telegram fork's protected composer modes remain fail-closed. Do not remove those guards until both send and receive paths are integrated.
- `EXTREMEClient.shared()` keeps unfinished pairing sessions alive across chat-screen navigation; the registry of opened conversations is process-local and must be repopulated after app restart.
- The current Telegram UI exposes manual copy/paste invitation and response exchange, fingerprint verification, and reopening an already verified pairing. QR presentation is not yet implemented.
- The primary message bubble and VoiceOver label resolve protected envelopes through a fail-closed registry. Chat-list previews show a generic protected label, notifications preserve ciphertext, and reply headers show a generic protected label. Search remains server-side ciphertext-only; a centralized decoded-message model and remaining secondary surfaces are incomplete.

## Required integration sequence

### 1. Establish a public, narrow module facade — source complete

Do not make every internal implementation type public. Add a deliberately small public API that owns construction and lifecycle of the internal stores and services.

The facade must:
- expose a validated account/peer identity input without exposing storage implementation details;
- restore authenticated scoped key metadata and pairing records before opening a conversation;
- open a conversation only when pairing metadata, verified trust state, and Keychain material all agree;
- expose a session-bound protect/unprotect API only;
- provide typed errors suitable for UI handling, without leaking secret material;
- avoid exposing raw symmetric keys, arbitrary conversation UUIDs, or unscoped legacy APIs.

Add public API tests proving callers cannot create a usable session from unverified or mismatched state. Keep all existing internal implementation types internal.

### 2. Vendor the module into the Telegram fork — source complete, build unverified

The current Telegram fork uses Bazel rather than Swift Package Manager for TelegramUI. A local Swift package dependency should not be assumed to work in that build.

Preferred integration shape:
- vendor the module's `Sources/EXTREME` tree into `submodules/EXTREME/Sources/EXTREME`;
- add `submodules/EXTREME/BUILD` with a dedicated `swift_library(name = "EXTREME", module_name = "EXTREME", ...)`;
- add the target as a dependency of `submodules/TelegramUI/BUILD`;
- preserve the module's license and attribution files;
- keep the module's standalone Swift Package and CI for fast unit testing.

Before merging source copies, record the exact upstream module commit in a small provenance file so vendored code can be updated reproducibly.

### 3. Bind Telegram identity correctly — adapter added, build unverified

Build the module's local identity from the actual Telegram account ID and peer namespace/ID. Do not use only a numeric peer ID.

The local account/peer identity is for local key lookup. The shared pairing UUID remains the cross-device conversation binding used by the V2 authenticated encryption context. Never substitute one participant's local Telegram identifiers into the shared AAD.

### 4. Integrate outgoing text first — not yet enabled

Only after the public facade and Bazel target compile:
- intercept the single canonical text-send boundary;
- resolve a verified scoped conversation session for the current account and peer;
- encrypt before Telegram enqueues the message;
- preserve Telegram's normal send behavior only for Normal mode;
- reject CE when the encoding transform cannot represent the text;
- never fall back to plaintext if E or E+CE protection fails;
- retain the selected mode on failure and reset to Normal only after a successful protected enqueue.

Do not enable media, forwarding, bots, voice, or scheduled sends as part of the text MVP.

### 5. Integrate receive before rendering — partial implementation

Do not decrypt only in a bubble view. Introduce one account-scoped decoded-message representation before message display-item construction. The current implementation is a process-local render registry called by the primary text bubble and VoiceOver paths. Chat-list previews now replace protected payloads with a generic protected-message label, and the notification extension preserves the stored ciphertext rather than trusting a server preview. Reply headers now replace protected message text and quoted transport envelopes with a generic protected-message label. Search/indexing remains ciphertext-only on Telegram's server side: this avoids plaintext leakage but does not provide local plaintext search. Other secondary surfaces and a centralized decoded-message model remain under audit.

Audit and test:
- supported message-bubble text display;
- accessibility and VoiceOver;
- chat-list previews and reply snippets;
- notifications and lock-screen previews;
- search and indexing;
- translation, link handling, and quote matching.

Unknown, malformed, unauthenticated, or unavailable-key EXTREME payloads must remain visibly protected/unreadable. They must never be shown as plaintext or partially decoded.

### 6. Verification gates

Before enabling protected sending:
- Bazel compile the EXTREME target and TelegramUI;
- run module unit tests and TelegramUI tests;
- test two different Telegram accounts with the same shared pairing UUID;
- test wrong peer namespace, wrong account, wrong pairing UUID, wrong key ID, unverified key, revoked key, replaced Keychain secret, malformed envelope, and tampered ciphertext;
- verify all alternate send routes remain blocked until their own protected transport exists;
- verify notification, preview, accessibility, and search behavior does not expose plaintext.

## Current safety rule

The Telegram fork's existing fail-closed guards are intentional. Do not remove or weaken them merely because the standalone package builds or compiles for iOS Simulator. A successful package CI run is not proof of an integrated Telegram client.


## Product requirements and implementation status (canonical baseline)

The full functional specification is recorded in the root README under "Product requirements baseline (EXTREME v1)". This plan tracks integration status and must not silently downgrade or reinterpret those requirements.

### Composer mode behavior

Required mode labels are Normal (N), Custom Encoding (CE), Encrypted (E), and Encrypted + Custom Encoding (E+CE). The short label belongs inside the padlock artwork. Normal is graphite; all other modes are purple. Mode starts as Normal after every app launch, resets to Normal only after successful send, and remains selected after failure. CE is independently selectable and may also be combined with E.

The current composer has a four-mode selector and icons, but the exact letter-in-lock artwork, specified colors, launch reset, and success/failure transitions are not yet verified as complete. Protected sends remain fail-closed. Do not change send guards until the outgoing text-only path is ready.

### Global algorithm preference

ChaCha20-Poly1305 and AES-256-GCM are supported algorithm choices. Add a global preference for newly created messages, persist it independently of per-chat keys, and store the selected algorithm identifier in every envelope. Decryption must dispatch from the authenticated/validated envelope algorithm identifier so historical messages remain readable after preference changes. Changing the preference must not rotate, delete, or unverify keys. The module now persists the global preference through UserDefaults and exposes it through `EXTREMEClient.encryptionAlgorithm`; the envelope stores the chosen algorithm and decryption dispatches from that envelope. The Telegram composer action sheet exposes both algorithm choices. A dedicated settings screen and end-to-end build verification remain outstanding.

### Key manager

The source integration now exposes `EXTREMEClient.keys(...)` and typed `EXTREMEKeyInfo` metadata for every key belonging to the current account/chat. The composer pairing menu opens a key-manager action sheet showing all keys, HEX fingerprints, timestamps, status, and send/decrypt permissions. Available actions include fingerprint viewing/copying, fingerprint verification for paired keys, archive, revoke, explicit archive clearing with confirmation, a new pairing invitation for rotation, and password-protected `.extremekey` export. Export derives a 256-bit wrapping key with PBKDF2-HMAC-SHA256 (600,000 iterations) and encrypts the key payload with AES-256-GCM. The export password is not stored. A matching import/restore flow is still outstanding.

Keep lifecycle and trust separate: archived and revoked verified keys remain decrypt-only; neither operation deletes key material. Explicit archive clearing deletes Keychain material and metadata and is separate from lifecycle changes. Rotation creates a replacement pairing but leaves the existing key active until the replacement is verified. The UI/API/export work is source-integrated but unbuilt and untested. Do not treat this as a verified compile result.

### Pairing

Required transports are QR and Telegram invitation. Invitation lifetime is 10 minutes, invitations are one-time-use, and users can manually cancel a pending invitation. The module invitation API documents expiry and one-time use; Telegram currently has manual copy/paste UI. QR and cancellation UI are outstanding. Cancellation invalidates local pending state; it cannot retract a payload already shared externally. Full fingerprint comparison through an independent trusted channel remains mandatory; neither QR nor Telegram delivery proves identity.

### App security

Implement an 8-digit PIN, Face ID alternative unlock, background auto-lock after five minutes, unlock after process restart, and a 30-second lockout after five incorrect PIN attempts. Never store PIN plaintext. Hide protected content while locked. Key deletion is never automatic. None of this app-level security UI/lifecycle is currently integrated; design PIN verification to account for the low entropy of an eight-digit PIN and use platform-protected storage.

### Backup

Implement versioned, authenticated .extremebackup archives, manual backup, automatic backup after each key rotation, retention until manual deletion, password protection, Face ID unlock for local backups, and restore on another device. Rename the proposed per-key export extension from .ghostkey to .extremekey. Before enabling automatic backups, require a configured secure encryption method; never persist the password in plaintext. KDF and AEAD parameters, import validation, file format, and UI remain design/implementation work.

### Notifications and clipboard

Notifications must show sender name plus ciphertext for protected messages, never plaintext, including while EXTREME is locked. No success/decryption notification is sent. Ordinary Telegram notifications remain unchanged. The existing notification path preserves stored ciphertext; sender-name and locked-state behavior still need verification.

Clipboard plaintext copied through EXTREME must be cleared after 60 seconds only if the pasteboard still contains the exact value EXTREME copied. Manual copying of the original ciphertext is allowed as a separate explicit action. Respect iOS background limits: clearing is best-effort when the app can execute, not a guarantee of background execution. Clipboard feature is not implemented.

### Explicitly out of scope

Copying decrypted protected messages, forwarding protected messages, and editing protected messages are disabled by design. Do not spend time implementing or auditing these as supported features. Their actions must remain unavailable for protected messages. Manual copy of the original ciphertext is the sole clipboard exception.

### Updated execution order

1. Preserve all existing fail-closed send guards.
2. Finish the supported incoming display path and ensure all required notification/preview/accessibility surfaces remain ciphertext-safe. Do not spend time on copy/forward/edit flows.
3. Add global algorithm preference and authenticated envelope algorithm dispatch without changing keys or verification state.
4. Implement a separate archived-key decrypt-only session path; keep active-key send authorization separate.
5. Implement protected text-only outgoing send with verified active keys, transport-size validation, no plaintext fallback, and correct mode reset-on-success / preserve-on-failure behavior.
6. Build key manager UI and lifecycle actions, preserving the distinction between archive and revoke.
7. Implement QR pairing and pending-invitation cancellation.
8. Implement PIN/Face ID lock lifecycle and protected-content hiding.
9. Design and implement encrypted backup/restore, including automatic post-rotation backup only after a secure method is configured.
10. Implement clipboard expiry with compare-before-clear and iOS execution limitations.
11. At a major agreed checkpoint, perform the first integration build/test pass. Until then, do not launch tests or builds during ongoing work.

### Current verification status

No tests or builds are being run during this work phase, per user instruction. Existing source-level code and previous CI history must not be represented as proof that the current Telegram integration compiles. Protected outgoing sending remains disabled.


### Revoked-key historical decryption correction

The user's product requirement is explicit: revoking a key must not automatically remove the ability to read historical messages. The module previously treated `revoked` as a hard decryption denial, contradicting that requirement. The policy is now:
- encrypt: lifecycle must be `active` and trust must be `verified`;
- decrypt: trust must be `verified` and the matching secret material must still exist and pass fingerprint validation;
- `archived` and `revoked` keys are decrypt-only;
- `pending` and `paired` keys cannot decrypt;
- revocation does not erase Keychain material; explicit archive clearing remains a separate future destructive action.

The module's `KeyState.canDecrypt` and `ScopedConversationSession.open` were updated, along with source-level expectations for both scoped and legacy key-manager tests. The same source changes were vendored into the Telegram fork and recorded in `submodules/EXTREME/NOTICE.md`. Tests were edited but deliberately not executed.
