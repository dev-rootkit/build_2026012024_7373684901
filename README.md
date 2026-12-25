# EXTREME

A cryptographic extension module for a Telegram iOS fork. This repository is a Swift Package and is not, by itself, a working Telegram client.

## Message modes

| Mode | Module support | Security properties |
|---|---|---|
| Normal | Telegram's ordinary message pipeline | No EXTREME protection |
| CE | `CustomEncodingMessageService` | Reversible text transformation only; **not encryption** |
| E | `ProtectedTextMessageService` | ChaCha20-Poly1305 or AES-256-GCM authenticated encryption |
| E+CE | `ProtectedTextMessageService` | Reversible transformation inside authenticated encryption |

The CE transform uses a Windows-1251/UTF-8 round trip to produce a mojibake-like representation. Some Unicode text cannot be represented and is rejected rather than silently altered.

## Protected text transport

Encrypted messages use the textual prefix `EXTREME1:` followed by canonical Base64 of the binary envelope.

The binary envelope contains:
- magic `EXTREME`, protocol version, and algorithm identifier;
- UTF-8 key identifier;
- 96-bit AEAD nonce;
- ciphertext length and ciphertext;
- 128-bit authentication tag.

The encrypted payload carries an authenticated mode marker (`E` or `E+CE`). The associated data binds the envelope to the protocol domain and chat identifier. The service currently limits its transport string to 4096 UTF-8 bytes.

## Key handling

Key encryption access requires:
- authenticated metadata storage to have been restored;
- an active, verified key for encryption;
- secret key material to be available from Keychain.

Archived keys may be used for decryption only. Revoked keys cannot be used. Secret material is stored separately from authenticated metadata.

## Important integration status

The package is not yet wired into TelegramUI's outgoing or incoming message pipelines. Telegram composer modes in the fork remain fail-closed and block ordinary sending while a protected mode is selected. Do not remove those guards until encrypted send and receive, previews, accessibility, notifications, and all alternate send paths are integrated and tested together.

A full Telegram iOS build requires Apple's toolchain on macOS. Swift Package CI alone does not establish that the fork builds or that the feature works in Telegram.

## Security notes

- CE is obfuscation/encoding, not confidentiality or authentication.
- A Telegram invitation alone does not authenticate a peer against a man-in-the-middle attack; compare the complete fingerprint through an independent channel.
- Loss of local key material without a valid backup can make old messages unreadable.
- Protocol context currently uses the chat's numeric identifier; production integration must use a canonical account/peer identity and document migration/versioning.
