# TelegramUI integration readiness

Status: public facade, Bazel vendoring, Telegram identity adapter, manual pairing UI, and initial protected-message rendering hooks are implemented in source. No Telegram build or tests have been run for these integration changes. Protected sending remains fail-closed.

## Verified repository facts

- The Swift package targets iOS 15 and macOS 12.
- Its source types, including `ScopedConversationSession`, `TelegramChatIdentity`, `ScopedPairingRecordStore`, `KeyManager`, and `ProtectedTextMessageService`, currently use Swift's default internal access level.
- The Telegram fork builds `TelegramUI` as a Bazel `swift_library` from `Sources/**/*.swift` in `submodules/TelegramUI/BUILD`.
- TelegramUI's Bazel target does not currently declare an EXTREME dependency.
- The Telegram fork's protected composer modes remain fail-closed. Do not remove those guards until both send and receive paths are integrated.
- `EXTREMEClient.shared()` keeps unfinished pairing sessions alive across chat-screen navigation; the registry of opened conversations is process-local and must be repopulated after app restart.
- The current Telegram UI exposes manual copy/paste invitation and response exchange, fingerprint verification, and reopening an already verified pairing. QR presentation is not yet implemented.
- The primary message bubble and VoiceOver label now resolve protected envelopes through a fail-closed registry. Chat-list previews, notifications, search/indexing, and other secondary text surfaces are not yet integrated.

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
- message bubble and text selection;
- accessibility and VoiceOver;
- chat-list previews and reply snippets;
- notifications and lock-screen previews;
- search and indexing;
- translation, link handling, quote matching, and copy actions.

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
