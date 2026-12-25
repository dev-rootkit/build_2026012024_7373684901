# Composite chat identity migration

Status: design note; implementation is not complete.

## Why this migration is required

A raw Telegram `chatID` is not a sufficient namespace for EXTREME key material. The same numeric peer identifier can occur under different local accounts or peer namespaces. Key lookup, pairing state, and AEAD associated data must use the same composite identity.

The current `TelegramChatIdentity` groundwork defines:
- `accountID`
- `peerNamespace` (`user`, `legacyGroup`, or `channel`)
- `peerID`

Its `authenticatedContext` is domain-separated and versioned. It is not yet used by the legacy key manager or protected-message service.

## Required migration boundary

Migrate these pieces together before enabling protected sending:
1. `ChatKeyReference` and `ManagedKey`
2. `KeyManager` lookup, trust-state transitions, archive, and revoke APIs
3. `KeyAccessService`, `KeyMaterial`, and `KeyCreationService`
4. Authenticated key metadata repository
5. `PairingRecord`, pairing persistence, and pairing lookup
6. Protected-message encryption and decryption context
7. Backup export/import and every related test

No caller may resolve a key using only a raw peer ID after migration.

## Persistence format

Introduce an explicit metadata schema version (v2) whose records encode the full composite identity. Authenticate the version and payload together, not just the record array.

The v2 reader must:
- reject unknown future versions;
- reject malformed or duplicate composite references;
- reject invalid account IDs, peer namespaces, and peer IDs;
- never silently downgrade to a legacy reader.

Legacy v1 records contain only `chatID`. They cannot be safely assigned an account or peer namespace from the stored data alone. Do not guess, auto-convert, or merge them. Preserve the old file as a recoverable backup and require an explicit user-led re-pair/re-import flow after the migration is implemented.

## Cryptographic context

Use `TelegramChatIdentity.authenticatedContext` as part of the AEAD associated data, with a new protocol/context version. Both peers must derive exactly the same canonical bytes.

Tests must prove that:
- same peer ID in different accounts yields different context;
- same account and numeric ID in different peer namespaces yields different context;
- different chats cannot decrypt each other's envelopes;
- changing account, namespace, peer ID, or protocol version causes authentication failure;
- old-context envelopes are rejected by the new protocol path rather than tried with a weaker fallback.

## Pairing

Pairing records and invitation/response validation must bind the same composite identity. The invitation must not be accepted into a different account or peer namespace. Fingerprint verification remains a separate out-of-band trust step; successful transport pairing alone is not verification.

## Release gate

Keep all TelegramUI protected-mode send routes fail-closed until the full migration, receive-side decoding, persistence/backup handling, and end-to-end integration tests are complete. A passing Swift package test suite alone does not establish that TelegramUI is integrated or that the client is production-ready.
