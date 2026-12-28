# EXTREME baseline audit • 2026-12-28

Phase 0–1 | Static review | Experimental text-only iOS client

[Package snapshot](https://github.com/dev-rootkit/build_2026012024_7373684901/tree/14f30e9b3251033a73eefa0cec980ebe4c113494) · [Client snapshot](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/tree/3dc35da0d150de1a5b12a42a08c4b2c8a9c0a176) · [Requirements](MASTER_SPECIFICATION.md)

**Decision:** retain both implementations. The first functional milestone is one verified direct conversation with correct failure handling, followed by one addressed group Reply. Neither flow has passed a device test. No release or IPA build is recommended at this stage.

## Architecture and provenance

The Swift 5.9 package targets iOS 15 and macOS 12. Package.swift defines EXTREME and EXTREMETests. The client branch extreme/integration is 135 commits ahead of master with 73 files in the comparison. Its Bazel target submodules/EXTREME/BUILD compiles a local Swift source glob. Updating the package alone does not update the app.

Comparing the 52 Swift paths under submodules/EXTREME/Sources/EXTREME in that branch diff with the corresponding package paths yielded 50 identical text contents and two differences. This comparison covers those paths only. Keep the fork additions documented in submodules/EXTREME/NOTICE.md.

* Core/EXTREMEClient.swift adds CE transport and prepareOutgoingText. The encrypted branches require a conversation (lines 735–744).
* Core/EXTREMEConversationRegistry.swift resolves CE before encrypted conversation lookup (lines 81–111). CE is reversible without pairing. Never promise recipient privacy for CE alone.

The package README statement that protected sending is unwired is stale for this fork. Recent package work includes authenticated key import (9dee816), stronger restore checks (80e04ca) and export pairing validation (c530ca9). The client has separate QR, file handling and message display changes. Preserve these during any future sync.

[Composer and pairing controller](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/blob/3dc35da0d150de1a5b12a42a08c4b2c8a9c0a176/submodules/TelegramUI/Sources/ChatControllerNode.swift) → client facade → scoped session → key access and message service → Telegram enqueue. On receive, ChatMessageTextBubbleContentNode passes stored message text to EXTREMEMessageDisplay, then the registry looks up a conversation by account and chat. The notification extension uses a separate rendering path.

## Evidence matrix

Line numbers refer to the snapshots above. “Present” means source evidence only. Tests listed below are test definitions, with no execution result.

| Area | Evidence | Remaining work / acceptance check |
|---|---|---|
| Modes | Partial. ChatControllerNode.swift 505–561, 2279 ff., 7059–7135 and 7642–7649 select modes, restrict sends, transform text and reset state. | Verify startup N, rejection, delayed failure, retry and switching chats during a pending send. |
| CE | Present. EncodingEngine, CustomEncodingMessageService, fork registry and facade. EncodingEngineTests and CustomEncodingMessageServiceTests exist. | Specify the transform and malformed-input behavior across platforms. Exercise CE and E+CE through the composer. |
| Encryption | Present. EncryptionEngine.swift 39–54 and 106–134 use CryptoKit ChaChaPoly and AES.GCM. ProtectedTextMessageServiceTests includes modified ciphertext, wrong key ID and transport limits. | Run tests, check both algorithms with historical messages and independent vectors. |
| Algorithm preference | EncryptionAlgorithmPreferenceStore uses UserDefaults. ProtectedTextMessageService reads currentAlgorithm on send. EncryptionAlgorithmPreferenceStoreTests exists. | Confirm preference changes preserve trust and old messages after relaunch. |
| Identity and keys | EXTREMEChatIdentityAdapter, scoped metadata, KeychainKeyStore and KeyAccessService. KeyState.swift 25–32 requires active and verified for sending and verified trust for reading. ScopedKeyManagerTests includes revoked decrypt-only behavior. | Exercise archive, rotation, explicit purge, account switching, concurrent updates and legacy isolation through the client. |
| Pairing | PairingKeyAgreement uses Curve25519 and HKDF. EXTREMEConfiguration:23 sets 600 seconds. PairingInvitation validates dates. UsedInvitationStoreTests and PairingSessionTests exist. ChatControllerNode 926–1100 handles payloads and QR. | Verify cancellation, reuse after restart, Telegram invitation delivery and independent fingerprint verification on two devices. |
| Incoming | Partial. ChatMessageTextBubbleContentNode 453–470 resolves stored text. ChatListItem:2917 and ChatMessageReplyInfoNode:569 use separate prefix guards. | Unify display decisions across bubble, list, reply, search, accessibility, translation and lock transitions. Test missing and malformed data separately. |
| Addressed groups | Blocked. Composer rejects Reply and resolver takes only account and chat IDs. | See P0 below. Test basic groups and supergroups including a paired bystander. |
| Security lock | No complete EXTREME lock path established in the inspected changes. The facade's pairingStateLock is a synchronization primitive. | Test eight-digit PIN, Face ID, five failures and 30-second delay, five minutes in background, relaunch and hiding cleartext while normal Telegram stays usable. |
| Backup | Partial. KeyExportService.swift checks verified pairing on export/import. Client has .extremekey import and registration. | Separate .extremebackup recovery, rotation backup, retry, retention, wrong password and atomic restore still need evidence. No new .ghostkey writes. |
| Notifications | NotificationService.swift 2128–2132 copies stored EXTREME1 or EXTREMECE1 payload into body. | Check missing local message, remote preview, sender title, grouped notifications and locked state. This branch alone cannot prove all previews safe. |
| Clipboard | ChatControllerNode 283, 685, 926, 1048 and 1100 write QR data, invitations or fingerprints directly. | Verify explicit ciphertext copy and best-effort 60-second expiration without clearing a subsequent copy. Keep decrypted copy disabled. |
| Android | V2 uses a shared UUID in ProtectedTextMessageService 236–272. | Write the normative protocol and cross-platform fixtures. Independent compatibility remains unverified. |

## Ordered findings and regression gates

1. **P0 • Group routing requires a protocol decision.** ChatControllerNode checks both replyMessageSubject == nil and replyToMessageId == nil. Its pairing identity comes from chatLocation.peerId (485–491). Removing those guards alone would leave the wrong conversation scope. Use the verified personal pairing with the actual author of the replied-to message. No group key or second pairing. Specify how the group, participants and Reply are bound to the protected message before changing the wire format. Keep existing direct messages readable. Reject ambiguous authors, anonymous posts, missing Reply, revoked or unverified keys and changed recipients without plaintext fallback. Test A → B, paired C and stock Telegram D. Only A and B should see cleartext. Telegram Reply metadata remains visible.
2. **P0 • Send completion.** Lines 7125–7131 reset on a synchronous Bool and call textMessageEnqueued. No later send confirmation is consulted at this site. Trace Telegram's final outcome, correlate it with the original submission and avoid clearing a newer draft. Simulate acceptance followed by failure. Preserve mode, text and Reply on failure and reset once on success.
3. **P0 • Display policy.** The unavailable bubble currently substitutes a Russian placeholder. For a valid envelope outside the recipient pair or while locked, show the original transport text. Distinguish invalid data and never guess plaintext. Verify transitions after backgrounding, account changes and unlocking.
4. **P1 • Persistence and recovery.** Run the package suite, add fork-only integration tests, validate scoped state after restart and test failed imports without mutating existing keys. Record a separate decision on backup contents and automatic backup credentials before implementation.
5. **P2 • Product integration.** English strings throughout EXTREME, temporary triple tap on Chats, distinct bundle and extension identifiers, working name build_2026012024_7373684901. Keep the Telegram base pinned. Branding and multi-recipient or media support are deferred.

## Verification limits

GitHub source inspection found 27 XCTest files containing 150 occurrences of “func test” via search for XCTestCase. This is a source inventory, not a discovery or pass count. No Swift or Xcode tools were found in the initial Windows workspace. No package tests, simulator, device, CI or IPA build ran. The client workflow .github/workflows/extreme-integration-check.yml is manually dispatched on macos-latest and selects Xcode from versions.json. Prior cancellations reported by the owner establish no build result. This review is scoped to the inspected changes and does not certify security or cover every Telegram call site.
