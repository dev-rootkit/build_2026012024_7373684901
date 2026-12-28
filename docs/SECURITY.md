# EXTREME security requirements and review status

This is a design baseline. Production assurance and device testing remain outstanding. See [protocol](CROSS_PLATFORM_PROTOCOL.md) and [state transitions](ARCHITECTURE.md).

## Boundaries

Protect message contents and key material across Telegram transport, other group members, notification previews, local account changes and backup handling. Telegram still exposes message timing, sender, chat and Reply relationships. CE alone is reversible. An unlocked endpoint or a recipient who shares plaintext is outside this guarantee.

## Required decisions at runtime

- Resolve account, peer namespace, peer ID and key ID as one scope. Never silently migrate a numeric legacy key. Verify authenticated metadata and the stored key fingerprint before use. Keep the local material fingerprint separate from the human pairing fingerprint.
- Keep lifecycle and trust separate. Active plus verified permits new sends. Pending trust cannot send. Verified archived and revoked keys remain eligible for historical reads until explicit purge. Never automatically delete keys on PIN failure.
- Validate the pairing before opening a session. Persist invitation consumption and expire pending operations. Local cancellation cannot retract a QR code or remotely erase an invitation.
- Check the lock before resolving text and again before asynchronous rendering. Invalidate decrypted caches on lock and account change. Require unlock after relaunch or five minutes in background. Require an eight-digit PIN or authorized Face ID. After five wrong PIN attempts impose a 30-second delay. Never store plaintext PINs.
- Keep standard Telegram usable. Outside the recipient pair or while locked, render valid encrypted transport unchanged. For malformed or unknown protected data show a safe indicator or opaque transport. Never display partially decoded data. CE should still be treated as non-confidential.
- Use one display policy for bubbles, replies, previews, search, translation and accessibility. Notifications may use sender and transport only. Do not send a second notification on decryption. Keep decrypted copy, protected forwarding and editing disabled. Explicit ciphertext copy expires best-effort after 60 seconds only if unchanged.
- Never put plaintext secrets in logs, backups, share previews or diagnostics. Export only on explicit request. Validate restored data before atomic replacement. Automatic rotation backup needs a preconfigured protected credential and visible retry on failure. Face ID for a local copy does not replace portable password protection.

## Verification still required

Run independent protocol fixtures and pairing lifecycle tests, then test group recipient selection, pending-send races, device lock transitions, notification fallback and restore interruption. Review storage and extension entitlements before signing. These requirements do not assert that the client currently enforces each rule.
