# EXTREME — Master Product & Technical Specification

**Document:** `docs/MASTER_SPECIFICATION.md`  
**Status:** Living specification / implementation target  
**Audience:** Astra 6.3, iOS engineers, security reviewers, future Android engineers  
**Scope:** EXTREME cryptographic messaging extension integrated into Telegram iOS, with a protocol designed for a future Android client.

> This document defines the intended product behavior and engineering constraints. It does not claim that any feature is already implemented. Before changing code, inspect the repository and map each requirement to the current implementation, tests, and remaining work.

---

## 0. Mission and engineering principles

Build EXTREME into a reliable, maintainable, cross-platform protected-messaging system integrated with Telegram.

Priority order:

1. Security and correctness.
2. Data integrity and recoverability.
3. Protocol and platform interoperability.
4. Predictable user experience.
5. Performance and polish.

### Non-negotiable rules

- Work in the existing repository. Do not replace the project or rewrite working components without a documented reason.
- Inspect the implementation and relevant call sites before modifying code.
- Do not weaken, bypass, or remove a security guard merely to make a UI flow appear complete.
- Never silently downgrade a protected send to plaintext.
- Do not claim a feature, test, build, backup, migration, or verification succeeded unless it actually did.
- Do not swallow security- or persistence-critical errors with `try?`.
- Preserve compatibility unless a deliberate, documented protocol or data migration is approved.
- Keep secrets out of logs, analytics, crash reports, notifications, and ordinary exported files.
- Use established cryptographic libraries and platform secure storage. Do not implement cryptographic primitives.
- Every meaningful behavior change requires tests and documentation.
- If an operation cannot complete safely, fail closed and explain the state to the user.
- Do not perform destructive migrations, archive purges, key revocations, or data deletion without explicit user intent and recoverability checks.

## 1. Product mode selector — EXTREME Mode

### 1.1 Modes

A mode selector button is displayed next to the message composer. Tapping it opens a menu showing the full mode names.

| Mode | Short label |
|---|---|
| Normal | `N` |
| Custom Encoding | `CE` |
| Encrypted | `E` |
| Encrypted + Custom Encoding | `E+CE` |

### 1.2 Visual behavior

- The short label is displayed inside a lock illustration/icon.
- Normal uses a graphite color.
- CE, E, and E+CE use purple.
- The menu must show full names, not only abbreviations.
- Provide accessible labels and VoiceOver descriptions for every mode.
- Do not use color as the only indication of the selected mode.

### 1.3 State behavior

- On application launch, the selected mode is always Normal.
- After a message is successfully sent, reset the selected mode to Normal.
- If sending fails or is rejected before confirmed delivery to Telegram's send pipeline, retain the selected mode so the user can retry or change it.
- Define success based on the actual send operation result, not on tapping the send button or beginning encryption.
- CE can be used independently or together with encryption.
- The selected mode applies to the message being composed; do not silently change the mode of an already queued or in-flight message.
- Define and test behavior for attachments, edits, replies, forwards, drafts, scheduled messages, and multi-message sends before claiming those paths are supported.

### 1.4 Semantics and security

- Normal: ordinary Telegram message; no EXTREME transform.
- CE: reversible custom text encoding only. It is not encryption and must never be described as providing confidentiality or authentication.
- E: authenticated encryption of the supported message payload.
- E+CE: apply the documented, deterministic protocol composition. Specify the exact order and canonical byte representation in the protocol document; do not infer or change the order independently in different clients.
- Do not apply CE to binary data or unsupported content unless the protocol explicitly defines it.

## 2. Encryption algorithms and protocol behavior

### 2.1 Supported algorithms

- ChaCha20-Poly1305.
- AES-256-GCM.

Use reviewed platform/library implementations (for iOS, CryptoKit where appropriate). Do not write custom cipher, MAC, nonce-generation, key-derivation, or random-number code.

### 2.2 Algorithm selection

- The algorithm preference is global and applies to newly created encrypted messages.
- Every encrypted envelope must identify its algorithm and protocol version unambiguously.
- Incoming historical messages must be decrypted using the algorithm/version recorded in their authenticated envelope, not the current global preference.
- Changing the preferred algorithm must not reset, replace, revoke, or invalidate keys, pairings, or fingerprint verification.
- Unknown algorithms and unsupported versions must fail closed with a safe, understandable UI state.
- Algorithm selection must not cause a downgrade or plaintext fallback.

### 2.3 Cryptographic requirements

Retain and verify the existing use of established primitives where applicable:

- ChaCha20-Poly1305 and AES-256-GCM for AEAD.
- X25519 for key agreement.
- HKDF-SHA256 for key derivation.
- SHA-256 for fingerprints or hashing where specified.
- HMAC-SHA256 for authenticated metadata where specified.
- CryptoKit / platform secure cryptographic APIs.

Audit and test:

- Key sizes and key provenance.
- Cryptographically secure randomness.
- Nonce uniqueness requirements for each AEAD key.
- Correct AAD construction and domain separation.
- Authentication-tag verification before plaintext is released.
- Strict parsing and bounds checking.
- Version and algorithm negotiation.
- Key rotation and revocation semantics.
- Error handling and memory lifetime of sensitive material.
- Replay handling where the message protocol requires it.
- No secret material in logs, diagnostics, URLs, pasteboards by default, or notification payloads.

Do not change existing envelope formats silently. Any incompatible change requires a new version, migration plan, compatibility tests, and updated cross-platform documentation.

## 3. EXTREME Keys — per-chat key management

### 3.1 Scope and listing

- Each chat has its own scoped set of keys.
- The key-management screen shows all keys for the selected chat together, including historical records.
- Never mix keys between accounts, peer namespaces, or peer IDs.
- New code must use the composite chat identity: account ID + peer namespace + peer ID.
- Legacy numeric chat-ID APIs must be isolated and must not be used for new integrations.

### 3.2 Required statuses

The UI/product vocabulary includes:

- `Active`
- `Pending`
- `Verified`
- `Revoked`
- `Archived`

Define a formal state model before implementation. These labels may represent separate dimensions rather than mutually exclusive states: for example, key lifecycle (active/archived/revoked) and trust state (pending/verified). Do not create contradictory combinations or infer verification from pairing completion.

### 3.3 Actions

Provide the following actions where permitted by the key's state:

- View Fingerprint.
- Verify Fingerprint.
- Rotate Key.
- Archive Key.
- Revoke Key.
- Export Key.

Every action must show its consequences and require confirmation for security-sensitive or destructive operations.

### 3.4 Key lifecycle rules

- Active, verified keys may be eligible for new protected sends, subject to all session and policy checks.
- Pending or unverified keys must not be used for protected sending.
- Archived keys may decrypt historical messages but must not encrypt new messages.
- Revocation prevents new use of the key. It must not automatically destroy the ability to decrypt historical messages.
- Archive purge / permanent deletion is a separate, explicit action with a clear warning and confirmation.
- Rotation must not make historical messages unreadable while the relevant historical key is retained.
- Changing the global encryption algorithm must not reset key records or trust confirmations.
- Fingerprints are displayed as hexadecimal strings. Document the exact digest, truncation length (if any), normalization, and grouping. Never imply a truncated fingerprint is a full SHA-256 digest.
- Key export must be an explicit, user-initiated operation. Never export plaintext key material by default. Prefer an encrypted, authenticated export format with clear warnings and secure file handling. Do not expose keys in logs, clipboard, notifications, or share previews.

## 4. EXTREME Pairing

### 4.1 Pairing methods

Support two initiation methods:

- QR code.
- Telegram invitation.

Neither a QR code nor a Telegram invitation is proof of the other device's identity. They are transport/onboarding mechanisms only.

### 4.2 Invitation lifecycle

- Invitation validity: 10 minutes from trusted creation time.
- Invitations are single-use.
- Expired invitations must be rejected.
- Used invitations must not be accepted again.
- The creator can cancel an invitation manually.
- Validate expiry and one-time use on the authoritative side of the pairing protocol; do not rely only on a client countdown.
- Prevent race conditions in which two clients attempt to consume the same invitation.
- Do not put long-term secret keys or reusable plaintext secrets in Telegram messages, logs, or analytics.

### 4.3 Key agreement and trust

- Use X25519 + HKDF for the documented key-agreement flow.
- Bind derived material to the intended protocol, pairing, account/chat scope, and roles using explicit context/domain separation.
- Compare fingerprints through an independent trusted channel.
- Pairing completion means `Paired/Pending`, not `Verified`.
- Protected sending is forbidden until the fingerprint has been independently checked and the key is marked Verified.
- A QR code or Telegram invitation alone must never mark a key verified.
- Provide clear recovery, cancellation, timeout, and mismatch states.
- Store pairing records and key material using the established V2 scoped architecture.

## 5. EXTREME Security — app lock and privacy

### 5.1 Lock methods

- App-specific PIN: exactly 8 digits.
- Face ID is an alternative unlock method, not a replacement for the PIN recovery path.
- Auto-lock after 5 minutes in the background.
- After application relaunch, EXTREME requires unlocking.
- After 5 incorrect PIN attempts, enforce a 30-second delay before another attempt.
- Key deletion never occurs automatically as a consequence of a failed PIN, lockout, app restart, or biometric failure.

### 5.2 PIN and biometric handling

- Never store the PIN in plaintext.
- Use a reviewed password/PIN-verifier construction with a per-install random salt and an appropriate, configurable work factor. Do not use a fast bare hash as a PIN verifier.
- Store verifier material and policy metadata securely; protect against offline extraction as far as the platform permits.
- Do not log PIN input, verifier values, biometric results containing sensitive details, or recovery secrets.
- Use LocalAuthentication for Face ID and respect platform lockout/cancellation states.
- Face ID enrollment changes, device passcode changes, and biometric invalidation must have documented behavior and a secure fallback.
- Do not invent a backdoor or silent bypass. Document the recovery policy and its effect on access to local EXTREME data.

### 5.3 Locked-state privacy

- When EXTREME is locked, hide protected plaintext from EXTREME-controlled UI surfaces.
- Clear or invalidate in-memory decoded plaintext where practical and safe.
- Cover protected content in app-switcher snapshots.
- Ensure search, previews, accessibility, translation, reply headers, and other UI surfaces do not accidentally reveal protected plaintext while locked.
- Keep ordinary Telegram behavior separate and unchanged unless the user explicitly configures otherwise.
- Locking the UI must not silently delete keys or historical data.

### 5.4 Lockout behavior

- After five incorrect PIN attempts, impose a 30-second delay.
- Persist lockout state safely so relaunching the app does not trivially reset the delay.
- Use monotonic time where possible for in-process timing and define safe handling of device clock changes across relaunch.
- Do not increase the delay or erase data beyond the specified policy without an explicit product decision.

## 6. EXTREME Backup and key export files

### 6.1 File formats

- Full backup extension: `.extremebackup`.
- Individual key export extension: `.extremekey`.
- The proposed `.ghostkey` extension is superseded by `.extremekey`; do not create new files using the old extension. If legacy files exist, document read-only compatibility/migration rather than silently renaming their contents.

### 6.2 Backup behavior

- Manual backup creation is supported.
- Create an automatic backup after every successful key rotation.
- Retain all backups until the user explicitly deletes them.
- Show backup creation time, format version, scope, and integrity status without exposing secrets.
- Backup creation must be atomic: do not present a partial file as a valid backup.
- If automatic backup after rotation fails, report the failure clearly and preserve enough state for safe retry. Do not claim a backup exists when it does not.
- Define whether backups include archived/revoked keys, metadata, pairing records, and trust state. Default to the minimum data needed for recovery and explain the scope to the user.
- Restoration must validate format, integrity, version, and scope before importing anything.
- Restoration must not silently overwrite existing keys or trust state. Detect conflicts and present a safe resolution flow.
- Support restoration on another device, subject to the security and platform constraints described below.

### 6.3 Backup encryption and password handling

- Backups must be encrypted and authenticated before they leave the device.
- A user-provided password must never be stored in plaintext.
- Derive the backup encryption key using a reviewed password-based KDF with a per-backup random salt and documented parameters. Use authenticated encryption and bind backup metadata/version as authenticated context.
- Use a fresh, cryptographically secure nonce according to the selected AEAD's requirements.
- Include KDF identifier/parameters, salt, cipher/version metadata, nonce, ciphertext, and authentication tag in a versioned container.
- Reject malformed, truncated, unsupported, or unauthenticated backups before import.
- Do not hardcode a backup password or silently reuse the chat encryption key as the backup encryption key.
- Warn users that losing the backup password may make the backup unrecoverable; do not claim a password reset can decrypt it.

### 6.4 Face ID and local copies

- Face ID may gate access to locally stored backup files or locally stored backup-encryption credentials, subject to Keychain access-control policy.
- Face ID does not replace portable backup encryption. A backup restored on another device must still be protected by its portable password/key mechanism.
- Explain the distinction between local biometric access and cross-device backup decryption.

## 7. EXTREME Notifications

- Show the sender's name where Telegram provides it.
- For protected messages, show ciphertext/transport text only; never show decrypted source text in notification title, body, preview, or action summaries.
- Do not send a notification announcing successful decryption.
- Ordinary, non-EXTREME messages retain standard Telegram notification behavior.
- Ciphertext remains available to display even while EXTREME is locked.
- Do not include keys, fingerprints that reveal sensitive pairing state, plaintext, or decrypted attachments in notification payloads.
- Review lock-screen previews, notification center, Apple Watch/paired-device forwarding, notification actions, and app-extension processing.
- Define behavior for malformed/unknown protected payloads: show a safe protected-message indicator or ciphertext where available; never guess and display it as plaintext.
- Do not treat notification rendering as proof that the message was authenticated or decrypted.

## 8. EXTREME Clipboard

- Provide an explicit action to copy the original ciphertext/transport representation.
- When EXTREME copies content and can safely identify that exact pasteboard value, schedule a clear attempt after 60 seconds.
- Clear only if the pasteboard still contains the exact value EXTREME placed there. Never clear a newer value copied by the user or another app.
- Respect iOS pasteboard privacy and platform restrictions.
- Do not promise background execution or guaranteed clearing when iOS does not permit it.
- On foreground return, perform a best-effort expiry check if the value is still the one EXTREME copied.
- Do not copy decrypted plaintext automatically.
- Clearly label whether the action copies plaintext or ciphertext; ciphertext-copy is the explicit protected-message action.
- Do not log clipboard contents.

## 9. Telegram iOS integration

### 9.1 Incoming pipeline

Implement one centralized, account-scoped decoded-message representation before UI display-item construction.

Audit all consumers, including:

- Main chat bubbles.
- Chat-list previews.
- Replies and quote matching.
- Forwarded messages.
- Search and indexing.
- Notifications and notification extensions.
- VoiceOver and accessibility.
- Emoji and entity parsing.
- Links.
- Translation.
- Media/caption surfaces where supported.
- Message actions and context menus.

Do not independently decrypt in individual UI nodes. All consumers must agree on message identity, trust result, lock state, and decoded representation.

Unauthenticated, malformed, unknown-version, or unknown-key payloads must remain explicitly protected/unreadable. Never display unverified bytes as trusted plaintext.

### 9.2 Outgoing pipeline

Integrate protected send into the real Telegram send path.

Before encryption/sending, validate:

- Selected mode and supported payload type.
- Current account and composite chat identity.
- Active session-bound pairing.
- Verified trust state.
- Correct active key and algorithm preference.
- Keychain availability.
- Payload size and protocol limits.
- Lock/security policy.

Encrypt/encode before handing the transport payload to Telegram. On any failure, fail closed and preserve the selected mode. Never silently send plaintext.

Reset mode to Normal only after the send operation reports success according to the defined send contract.

### 9.3 UI and accessibility

- Keep UI consistent with Telegram iOS conventions.
- Add clear mode, lock, verification, key, and error states.
- Support Dynamic Type where applicable, VoiceOver, contrast, and accessible control names.
- Never rely on color alone for security state.
- Avoid blocking the main thread with cryptographic or persistence work.

## 10. Storage, identity, migration, and concurrency

- Use the composite identity (account ID, peer namespace, peer ID) for all new key and pairing operations.
- Keep legacy V1 numeric chat-ID interfaces isolated and explicitly deprecated where appropriate.
- Do not guess or automatically map legacy records to V2 when identity cannot be proven.
- Make migration resumable, observable, and idempotent.
- Preserve historical decryption only when the correct historical key and scope can be established.
- Audit Keychain accessibility classes and device-only behavior.
- Audit file metadata integrity and atomic writes.
- `NSLock` only coordinates threads in one process; if app extensions or multiple processes can touch shared storage, use an appropriate cross-process coordination/transaction strategy.
- Test partial failures across record, Keychain, and metadata persistence. Recovery must detect orphaned or inconsistent state.
- Avoid destructive cleanup as an automatic repair strategy.
- Ensure backup, restore, rotate, archive, revoke, and purge operations are serialized or transactionally coordinated for a given key scope.

## 11. Cross-platform protocol and future Android client

Create and maintain `docs/CROSS_PLATFORM_PROTOCOL.md`.

It must specify, without relying on Swift implementation details:

- Protocol versions and capability negotiation.
- Canonical byte encoding and text normalization rules.
- Exact envelope layout and field lengths.
- Algorithm identifiers.
- Nonce and authentication-tag representation.
- AAD construction and domain separation.
- Key identifiers and composite conversation scope.
- X25519/HKDF input/output and context rules.
- Fingerprint algorithm, truncation, display, and verification rules.
- CE transformation and exact E+CE composition order.
- Error handling and unsupported-version behavior.
- Invitation lifetime, one-time consumption, and cancellation semantics.
- Test vectors with fixed inputs and expected outputs (test-only keys; never production secrets).
- Backup/key-export format versioning if those formats are intended to be portable.

Both iOS and Android must implement the same protocol semantics. Platform-specific storage and biometric APIs may differ, but the wire format and cryptographic context must not.

## 12. Testing and verification

Create tests at the appropriate layers. At minimum:

### Cryptography and protocol
- Round-trip encryption/decryption for each supported algorithm.
- Authentication-tag tampering.
- Ciphertext tampering and truncation.
- Wrong key and wrong AAD.
- Nonce handling and uniqueness policy.
- Unknown algorithm/version.
- CE round trips, malformed input, and E+CE ordering.
- Cross-platform test vectors.

### Identity, keys, and pairing
- Different accounts with same peer IDs.
- Different peer namespaces with same numeric IDs.
- Pending versus verified states.
- Fingerprint mismatch.
- Expired, cancelled, and reused invitations.
- Concurrent invitation consumption.
- Rotation, archive, revoke, historical decrypt, and explicit purge.
- Key export authorization and encrypted file validation.

### Security and privacy
- PIN verifier behavior and lockout persistence.
- Relaunch and background auto-lock.
- Face ID success, cancellation, failure, and invalidation.
- Protected content hidden in app-switcher and locked UI.
- No plaintext in logs, notifications, analytics, or clipboard by default.
- Notification behavior while locked.
- Clipboard expiry does not erase newer clipboard contents.

### Backup and persistence
- Wrong password.
- Corrupt/truncated backup.
- Unsupported backup version.
- Atomic backup failure.
- Automatic backup failure after rotation.
- Restore to a second device.
- Restore conflicts and duplicate imports.
- Partial Keychain/metadata writes.
- Concurrent access and crash/relaunch recovery.

### Telegram integration
- Incoming/outgoing protected text.
- Normal, CE, E, E+CE state transitions.
- Send success resets mode; send failure preserves mode.
- Chat list, replies, search, VoiceOver, notification, translation, and lock-state consistency.
- Unsupported attachments and message types fail safely.

Tests must assert security invariants, not merely successful happy paths. Do not weaken tests to make CI green.

## 13. Performance and reliability

Measure before optimizing:

- Encryption/decryption latency.
- Keychain and metadata access latency.
- Chat-open impact.
- Scroll smoothness and memory pressure.
- Backup/restore duration and memory use.
- Main-thread work.

Keep expensive operations off the main UI thread. Bound parsing and allocation based on documented protocol limits. Ensure cancellation and app lifecycle transitions do not leave partial or falsely successful operations.

## 14. Documentation deliverables

Keep these documents accurate and synchronized with code:

- `README.md` — project overview and current status.
- `docs/MASTER_SPECIFICATION.md` — this master specification.
- `docs/MASTER_AUDIT.md` — confirmed findings, risks, file references, and recommendations.
- `docs/DEVELOPMENT_PROGRESS.md` — completed, in-progress, blocked, and next tasks.
- `docs/ARCHITECTURE.md` — component boundaries and data flows.
- `docs/SECURITY.md` — threat model, security assumptions, limitations, and review status.
- `docs/CROSS_PLATFORM_PROTOCOL.md` — normative platform-independent protocol.
- `docs/CHANGELOG.md` or the repository's existing changelog — user-visible changes.

Do not mark a feature as complete merely because a type, screen, or service exists. Completion requires integration, error handling, tests, and documentation.

## 15. Phased implementation plan

Proceed incrementally; do not attempt a large unreviewable rewrite.

1. **Phase 0 — Repository discovery:** inspect the current tree, docs, package/build configuration, source, tests, and recent history.
2. **Phase 1 — Baseline audit:** create architecture map, implementation matrix, confirmed issues, risks, and prioritized backlog.
3. **Phase 2 — Protocol/security invariants:** define state machines, envelope semantics, identity scope, and cross-platform protocol.
4. **Phase 3 — V2 identity and migration:** complete safe scoped identity usage and legacy isolation.
5. **Phase 4 — Key lifecycle and pairing:** complete state model, verification, invitation lifecycle, rotation/archive/revoke.
6. **Phase 5 — Incoming pipeline:** centralized decoded-message model and all supported UI consumers.
7. **Phase 6 — Outgoing pipeline and modes:** implement N/CE/E/E+CE with strict failure behavior and correct mode reset.
8. **Phase 7 — Security lock:** PIN, Face ID, background timeout, relaunch lock, locked-state privacy.
9. **Phase 8 — Backup/export:** versioned authenticated portable formats, restore, automatic rotation backup, explicit retention/purge.
10. **Phase 9 — Notifications and clipboard:** implement privacy behavior and platform-aware best-effort clipboard expiry.
11. **Phase 10 — Android interoperability:** protocol test vectors and independent implementation compatibility.
12. **Phase 11 — Hardening:** integration tests, performance, accessibility, recovery, release/security review.

Reorder only when repository dependencies justify it; document the reason.

## 16. Required working method for Astra 6.3

### Before each task
1. Read the relevant source, call sites, docs, and tests.
2. Identify existing behavior and invariants.
3. State the intended change and files likely affected.
4. Identify migration and compatibility risks.

### During implementation
1. Make small, coherent changes.
2. Preserve existing behavior outside the task scope.
3. Add/update tests with the implementation.
4. Keep security checks in the real execution path.
5. Do not fabricate unavailable build/test results.

### After each task
Update `docs/DEVELOPMENT_PROGRESS.md` with:
- Task and phase.
- Files inspected and changed.
- Behavior implemented.
- Tests run and exact outcomes.
- Build environment and any limitations.
- Known risks or regressions.
- Remaining work and next recommended task.

If macOS, Xcode, Apple SDKs, signing, or Telegram build dependencies are unavailable, state exactly what could and could not be verified. A Swift package test passing does not prove the full Telegram application builds or that the end-to-end feature works.

Ask the repository owner a focused question only when a product/security decision cannot be safely inferred. Do not block on cosmetic choices that can be documented as assumptions.

## 17. Definition of done

A feature is done only when all applicable conditions are met:

- Product behavior matches this specification.
- Correct account/chat/key scope is enforced.
- Security and privacy invariants hold on success and failure paths.
- UI, notifications, accessibility, and background behavior are consistent.
- Tests cover normal, failure, boundary, and recovery scenarios.
- Existing compatibility is preserved or migration is documented and tested.
- Documentation reflects actual code.
- Build/test results are real and reproducible in the stated environment.
- No unresolved critical security issue remains for that feature.

EXTREME is not ready for a release candidate until the end-to-end incoming and outgoing paths, key trust lifecycle, lock/privacy behavior, backup/restore, and protocol compatibility have all been verified.

---

## Appendix A — Initial implementation matrix

Astra must replace the initial status below with evidence from the current repository. Do not assume a requirement is implemented because a similarly named type exists.

| Area | Required evidence |
|---|---|
| Mode selector | Composer integration, state machine, send success/failure tests |
| CE | Normative transform spec, round-trip and malformed-input tests |
| Encryption | AEAD implementation, envelope parser, tamper tests |
| Algorithm preference | Persisted global setting; historical algorithm dispatch tests |
| Keys | Per-chat listing, state transitions, export protections |
| Pairing | QR/invitation flow, expiry/one-time tests, independent verification |
| Security lock | PIN verifier, Face ID, lock lifecycle, privacy tests |
| Backup | Versioned encrypted container, atomic creation, restore tests |
| Notifications | Extension/payload audit proving no protected plaintext leaks |
| Clipboard | Exact-value conditional clearing and lifecycle tests |
| Telegram integration | End-to-end send/receive and all supported display surfaces |
| Android | Protocol specification and cross-platform test vectors |

**First instruction:** perform Phase 0 and Phase 1 only. Inspect the repository, create/update `docs/MASTER_AUDIT.md` and `docs/DEVELOPMENT_PROGRESS.md`, and report the evidence-based implementation matrix. Do not begin broad feature implementation until the baseline audit is complete.
