# EXTREME development progress

## 2026-12-28 • Phases 0 and 1

**Completed:** repository discovery, comparison of the vendored package paths, static implementation matrix and prioritized backlog. See [MASTER_AUDIT.md](MASTER_AUDIT.md) for line references, findings and acceptance checks.

**Baseline:** package main at 14f30e9b3251033a73eefa0cec980ebe4c113494, Telegram iOS extreme/integration at 3dc35da0d150de1a5b12a42a08c4b2c8a9c0a176. Keep master pinned. No source, project settings, workflow or runtime behavior changed. The only deliverables are docs/MASTER_AUDIT.md and docs/DEVELOPMENT_PROGRESS.md in the package repository.

**Inspected:** MASTER_SPECIFICATION, README, Package.swift, XCTest sources, the 52 corresponding Swift paths in the package and client diff, vendored NOTICE and BUILD, extreme-integration-check.yml, EXTREMEChatIdentityAdapter, ChatControllerNode, EXTREMEMessageDisplay, bubble, reply, list and notification rendering paths. Reviewed recent package and fork history. Two facade/registry differences require preservation.

**Verification:** 50 of 52 compared paths matched as text. 27 XCTest files located. No executable tests run. The initial Windows environment lacked swift and xcodebuild. No macOS runner requested, no IPA, no signing or device checks. No regression result available.

**Open risks:** group Reply is rejected, send acceptance resets the mode before a final result is observed, unavailable messages use a placeholder, and full privacy and backup paths lack verification. No existing production users reported. Preserve versioned data semantics anyway.

**Next • Phase 2:** document direct and group routing, send completion and display states. Agree on the group envelope design before implementation. One recipient via Reply, verified personal pairing, no separate group key. Specify backward compatibility, lock behavior and test fixtures first. Then proceed through scoped identity, key lifecycle, receive and send integration in specification order.

**Owner constraints:** English, text only, temporary triple tap on Chats, separate installation alongside Telegram, functionality before branding. Device target reported by owner is iPhone 11 Pro Max on iOS 27.3.1 with personal signing via Feather. No IPA build or upstream update until explicitly requested.
