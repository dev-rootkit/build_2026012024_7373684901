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
