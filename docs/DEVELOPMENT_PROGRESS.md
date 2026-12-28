# EXTREME development progress

## 2026-12-28 • Phases 0 and 1

**Completed:** repository discovery, comparison of the vendored package paths, static implementation matrix and prioritized backlog. See [MASTER_AUDIT.md](MASTER_AUDIT.md) for line references, findings and acceptance checks.

**Baseline:** package main at 14f30e9b3251033a73eefa0cec980ebe4c113494, Telegram iOS extreme/integration at 3dc35da0d150de1a5b12a42a08c4b2c8a9c0a176. Keep master pinned. No source, project settings, workflow or runtime behavior changed. The only deliverables are docs/MASTER_AUDIT.md and docs/DEVELOPMENT_PROGRESS.md in the package repository.

**Inspected:** MASTER_SPECIFICATION, README, Package.swift, XCTest sources, the 52 corresponding Swift paths in the package and client diff, vendored NOTICE and BUILD, extreme-integration-check.yml, EXTREMEChatIdentityAdapter, ChatControllerNode, EXTREMEMessageDisplay, bubble, reply, list and notification rendering paths. Reviewed recent package and fork history. Two facade/registry differences require preservation.

**Verification:** 50 of 52 compared paths matched as text. 27 XCTest files located. No executable tests run. The initial Windows environment lacked swift and xcodebuild. No macOS runner requested, no IPA, no signing or device checks. No regression result available.

**Open risks:** group Reply is rejected, send acceptance resets the mode before a final result is observed, unavailable messages use a placeholder, and full privacy and backup paths lack verification. No existing production users reported. Preserve versioned data semantics anyway.

**Next • Phase 2:** document direct and group routing, send completion and display states. Agree on the group envelope design before implementation. One recipient via Reply, verified personal pairing, no separate group key. Specify backward compatibility, lock behavior and test fixtures first. Then proceed through scoped identity, key lifecycle, receive and send integration in specification order.

**Owner constraints:** English, text only, temporary triple tap on Chats, separate installation alongside Telegram, functionality before branding. Device target reported by owner is iPhone 11 Pro Max on iOS 27.3.1 with personal signing via Feather. No IPA build or upstream update until explicitly requested.

## 2026-12-28 • Phase 2 direct profile and state design

Added [CROSS_PLATFORM_PROTOCOL.md](CROSS_PLATFORM_PROTOCOL.md), [ARCHITECTURE.md](ARCHITECTURE.md), [SECURITY.md](SECURITY.md) and Tests/EXTREMETests/DirectTextInteropTests.swift. No production code, client branch or CI configuration changed.

Inspected MessageEnvelope and codec, EncryptionEngine and algorithm labels, ProtectedTextMessageService, both CE paths, ScopedConversationSession, PairingKeyAgreement, PairingFingerprint, KeyExportService and the fork facade. Followed ChatControllerNode through ChatControllerLoadDisplayNode and PendingMessageManager. Queue acceptance is synchronous. Final success needs message-specific tracking.

Node 24.22.3 generated two direct fixtures and reopened both serialized transports with exact plaintext byte matches (ChaCha20-Poly1305 E and AES-256-GCM E+CE). Swift XCTest, app, CI and device tests were not run on Windows. The fixtures cover codec and AEAD, not full UI or pairing interoperability.

Open: agree group context and cross-device identifiers before assigning a profile. No V3 selected. Keep the two CE spellings distinct until compatibility tests exist. Add pairing and portable restore fixtures later. Next implementation task is correlated completion and draft preservation for direct sends after checking Telegram message ID mapping.

## 2026-12-28 • Direct send completion (targeted integration)

[Client change 4fb3eb3](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/commit/4fb3eb371a1ab862feffc14e7763680fa016cda4) on extreme/integration. This addresses the confirmed acceptance/reset defect independently of the pending group profile. It does not complete the entire outbound phase.

Inspected ChatControllerNode, ChatControllerLoadDisplayNode, PendingMessageManager, ApplyUpdateMessage, ChatTextInputPanelNode and Postbox Message flags. Changed the first three and added scripts/extreme-send.test.cjs. No envelope, stored data or key changes.

The single protected text route now registers a delivery observer before enqueue. The manager carries the original outgoing correlation ID on single-message delivery. A matching final cloud event may clear only the same panel, draft revision, text, mode and peer. Synchronous refusal, empty enqueue results, diversion to scheduling and local failure retain input. A nil pending status alone does not imply success. Failure checks use local ID and Postbox Failed flags. Pending protected resubmission offers continued waiting or explicit detachment. Stopping observation does not cancel Telegram delivery. Check chat history before retrying.

Verification on Windows: four static source assertions passed against in-memory production sources and via Node 24 on extracted source sections. Compared commit against 3dc35da (four paths only), then verified all four files on the branch by content. No Swift compiler, XCTest, simulator, device, CI or IPA run. Source assertions do not verify runtime ordering.

Next checks on macOS/device: refused enqueue, delayed success, local failure and retry, short server response, simultaneous same-peer traffic, pending-processing events, edited drafts, chat switch and draft sync. Tracking lives in the current controller only. Reconciliation across restart and protected draft persistence remain open. No automatic retry. Group Reply remains disabled.

## 2026-12-28 • Composer persistence and CE compatibility

[Package 5b4ea1e](https://github.com/dev-rootkit/build_2026012024_7373684901/commit/5b4ea1e62eb19f90680155dd115ccf81f2e87038) and [client be45353](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/commit/be45353cadf5f12f90f3ee4d04a95d42defbdd5f).

Inspected ChatInterfaceState serialization and synchronization, foreground transitions, thread transfer, the previous delivery callback, EncodingEngine, both CE services, facade and tests. Changed ChatController and ChatControllerNode to redact the saved copy in non-normal modes, block direct thread draft transfer and detach pending delivery observation on thread changes. Confirmed delivery also updates composer state. Changes cover these save paths only. Unsaved protected drafts are memory-only and may be lost on dismissal or restart. Selecting a protected mode with a populated composer requests replacement of the prior draft. Text already synchronized while in Normal cannot be recalled. No automatic resend on reopening. Do not rely on this as an encrypted draft store.

CustomEncodingMessageService now matches across both trees. EXTREMEClient delegates standalone CE to it. Writes use EXTREMECE1: with canonical Base64. The old package-only prefix remains readable by the helper. E+CE composition is unchanged. Updated CROSS_PLATFORM_PROTOCOL.md, CustomEncodingMessageServiceTests and scripts/extreme-send.test.cjs.

Windows checks: seven Node reference assertions passed for the CE example, limits and Base64 round-trip rejection. Six static source checks passed in a JavaScript harness on the complete modified sources. All eight changed files verified against GitHub after publication. No Swift compiler, XCTest, simulator, device, CI or IPA run. Pending checks include backgrounding, closing and reopening a chat, draft sync across accounts/devices, late send outcomes and live iOS CP1251 conversion. Reconciliation across restart requires a separate durable design. Next review the scoped identity and session restoration paths without changing the wire version.

## 2026-12-28 • Phase 3 scoped session selection

[Package 77f7dea](https://github.com/dev-rootkit/build_2026012024_7373684901/commit/77f7dea84eb7cefb8c2f9fe623c445edcb0baf02) · [Client 8cbaadd](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/commit/8cbaadda7703a3b854d9cb23bca0726e10500d3e)

Reviewed TelegramChatIdentity, EXTREMEChatIdentityAdapter, KeyState, scoped key metadata, pairing records and store, ScopedConversationSession, KeychainKeyStore and visible history update calls. Keychain material uses WhenUnlockedThisDeviceOnly. Both scoped file stores authenticate payloads with HMAC and use atomic file writes. This does not make updates across files and Keychain atomic.

Changed both copies of EXTREMEClient and EXTREMEConversationRegistry plus ChatControllerNode. The Open verified chat action lists matching account, namespace and peer records with verified pairing and key trust. It uses actual record IDs, never a guess based on a key name. Explicit selection reopens through ScopedConversationSession.open, including Keychain fingerprint validation. Manual ID entry remains. History-only entries remain subject to existing send restrictions. The UI requests a refresh of visible encrypted messages after registration. Both registration and encrypted send check the conversation scope. No automatic unlock, key migration, wire changes or new stored secret.

Added SavedPairingScopeTests (three XCTest cases) and two source checks to scripts/extreme-send.test.cjs. Eight static assertions passed against full in-memory sources in a JavaScript harness on Windows. Verified all seven changed paths from published branches. Swift compilation, XCTest, simulator, device, CI and IPA were not run.

Limitations: candidate metadata cannot guarantee a Keychain item exists until selection. Registry still holds one selected conversation per chat. Full PIN/Face ID lock enforcement and lifecycle invalidation are pending. Test relaunch, unavailable Keychain, same peer on two accounts, duplicate numeric IDs across namespaces, archive and revocation on device. Next inspect interrupted registration and restore across the three persistence layers without destructive cleanup.

## 2026-12-28 • Phases 3–4 • Interrupted registration and restore

[Package 02b4bff](https://github.com/dev-rootkit/build_2026012024_7373684901/commit/02b4bff8e7f852818259009e850d962d5fc0111e) and [client f3fcfc2](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/commit/f3fcfc2801d470c5101b79254aa8234bf96560e6).

Reviewed pairing construction, KeyExportService validation, KeyState, error mapping, scoped manager and registration tests. Updated EXTREMEClient, ScopedKeyRegistrationService, ScopedKeyCreationService, KeyMaterialRepository, KeychainKeyStore, KeyManager, ScopedKeyMetadataRepository, ScopedPairingRecordStore and ScopedPairingVerificationService in both trees.

Pairing and authenticated import now share insertion logic. New scoped secrets use SecItemAdd without an update fallback. Existing pairing IDs, occupied chat/key references and stale metadata writes are rejected. Only a completed insert permits downstream rollback. Transcript rollback compares the original record. Cleanup failures surface as persistence errors. Verification writes the transcript first, so a failed second write leaves a previously paired key disabled and fingerprint verification can be retried after storage recovery. No wire or file schema changes.

Added five cases in ScopedKeyRegistrationServiceTests covering an existing Keychain item during registration and restore, an orphan transcript, verification retry after metadata corruption, stale writes after revocation and rollback after record modification. Corrected the paired versus verified read expectation. Static checks examined call ordering, insert-only secret creation, import delegation and matching source copies. Verified 10 package paths and 9 client paths against the published branches. Windows lacked swift and swiftc. No XCTest, Apple Keychain runtime, CI, device or IPA run.

Limits: these checks are collision guards and in-process coordination. A crash can still leave partial state. Existing conflicts block the affected registration without deleting or adopting orphaned material. No cross-process transaction or automatic repair. Next add a read-only consistency report across the three stores and verify interrupted operations on macOS before relying on recovery.

## 2026-12-28 • Full integration build attempt 13

[GitHub Actions run 52201638087](https://github.com/dev-rootkit/EXTREME-Telegram-iOS/actions/runs/52201638087) finished with failure. Both jobs were cancelled before runner assignment. The jobs API recorded runner_id 0, no steps, creation 01:21:32 UTC and cancellation 01:36:32 UTC. No build logs were available. The precise cancellation cause was not reported.

- Telegram client f3fcfc2, branch extreme/integration. CI-only commit b2595b9 on ci/extreme-f3fcfc2-20261228 changed only the workflow. Unsigned release_arm64 build job 161424553753 did not reach checkout or compilation.
- Swift package main at 05fdcb0. Job 161424553504 did not execute swift test. Zero tests executed, no compiler verdict, no IPA.
- versions.json pins macOS 27, Xcode 27.1 and Bazel 9.2.0. Xcode 27.1 was not listed in the inspected standard macOS 26 ARM64 runner manifest. Confirm the installed toolchain on an assigned runner before changing pins. This was not an observed compiler or Xcode selection failure.
- Next gate: run the package tests and full client build on an available compatible macOS runner. Device validation, group Reply, lock, full backups and privacy checks are outstanding. No production source changes in this attempt.
