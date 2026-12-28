# EXTREME message architecture

Phase 2 design • 2026-12-28 • [Protocol](CROSS_PLATFORM_PROTOCOL.md) • [Security](SECURITY.md)

## Current boundaries

The package owns envelope encoding, key access, scoped sessions and cryptographic operations. Telegram builds its own copy under submodules/EXTREME. Preserve the client facade and registry changes described in NOTICE.md. TelegramUI owns composer and conversation lifecycle. The notification service has no unlocked app session.

## Send contract

At client 3dc35da, ChatControllerNode.swift:7059 prepares protected text. Chat/ChatControllerLoadDisplayNode.swift:1000 installs the send closure. Lines 1128–1132 enqueue asynchronously and receive local IDs. The synchronous return is isAccepted. ChatControllerNode.swift:7125–7131 currently resets on that value. This does not establish server success.

| State | Event | Required action |
|---|---|---|
| Editing | Send tapped | Capture account, peer, draft revision, mode, Reply target and unique attempt ID. Validate again before enqueue. |
| Preparing | Rejected or encryption fails | Keep draft and mode. Never enqueue cleartext as a fallback. |
| Preparing | Accepted | Track pending attempt. Capture the local message ID when available. Prevent duplicate submission. |
| Pending | Matching final send success | Complete once. Reset to N and clear Reply only if the original composer revision is still current. |
| Pending | Confirmed failure | Offer retry with original mode and Reply after revalidation. Never overwrite newer text. |
| Pending | Unknown outcome, app restart or lost callback | Reconcile against stored outgoing state before retry. Never infer success from absence. |
| Any | Account, peer or lock changes | Detach old UI state and hide protected content. Opening a fresh composer starts in N. |

PendingMessageManager.swift exposes pendingMessageStatus(id) at 564, deliveredMessageEvents(peerId:) at 2310, failedMessageEvents at 2343 and synchronouslyLookupCorrelationId at 2421. Delivery includes a message ID and isPendingProcessing. Peer-wide failure alone cannot identify our send. Verify local-to-server mapping and event ordering before wiring completion. Register observation before enqueue or reconcile missed events. Reject partial outcomes. No read receipt is required.

## Group Reply decision pending

Only E and E+CE address a recipient. Resolve exactly one user from the original message author in the current group, never from forwarded origin or quoted text. Reject missing, self, anonymous, channel and ambiguous authors. Use the verified personal pairing. No group key and no new pairing. Check target consistency again at submission.

Proposed profile: retain direct V2 unchanged. Use a distinct authenticated context for group Reply with the shared pairing, stable group namespace and ID, sender, recipient and replied-to message ID. Reuse envelope layout 1 if feasible. No group bytes are assigned yet. Validate identifier agreement across devices, particularly for basic groups, before choosing a representation. If a Reply target is unavailable, preserve ciphertext. Never try every personal key or fall back to direct V2.

The existing resolver receives account and chat IDs only. Extend its input with message origin, Reply metadata and lock state. Select the personal peer from the Reply author for outgoing history and actual sender for incoming history. Confirm the local user is the addressee before opening incoming text. Only the two endpoints may render authenticated plaintext.

## Acceptance scenarios

- A replies to B. Paired bystander C and ordinary client D see transport. A and B see text when unlocked. Repeat after relaunch and in another account.
- Remove or change Reply while preparing. Reject stale submission. Test basic group and supergroup independently.
- Accept then fail, retry, duplicate completion, two simultaneous sends in one peer, edit a newer draft, switch peers and lock while pending.
- After rotation read verified historical messages. Do not send with archived or revoked material.
- Unsupported media, scheduled messages and multi-part sends remain unavailable in protected modes.
