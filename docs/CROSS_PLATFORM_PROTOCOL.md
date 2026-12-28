# EXTREME direct text interoperability profile

Baseline 489c1bd (package), 3dc35da (iOS fork). This document specifies direct text. No group format has been approved. See [architecture](ARCHITECTURE.md) and [security](SECURITY.md).

## Version boundaries

The active scoped API uses transport EXTREME1:, binary envelope 1, text payload V2 and pairing transcript v1 together. These numbers are independent. Legacy numeric-chat APIs are isolated. Never retry a rejected scoped message under another context. No automatic capability negotiation exists here. Send only an explicitly supported profile. Preserve unsupported envelopes as opaque text and disable unsupported send operations.

## Direct E and E+CE

All sizes count bytes. Unsigned integers are big-endian. Strings use strict UTF-8 without a BOM added, normalization or line-ending conversion. Quoted labels denote literal bytes without quotes. LP(x) = u32(length(x)) || x. UUID16 is the 16 bytes in printed hex order after removing hyphens.

1. Accept 1–3072 source bytes before transformation. For E keep the text. For E+CE interpret its UTF-8 bytes as Windows-1251, then encode the resulting characters in UTF-8. Require a lossless inverse. Reject unmappable values. Never substitute replacement characters.
2. Build UTF-8 payload "EXTREME-TEXT-V2" || LF || mode || LF || content. LF is 0A. Mode is E or E+CE. Split only the first two delimiters after authentication.
3. Local lookup uses account user ID, peer namespace, peer ID and key ID. The session obtains the shared pairing UUID from the verified record. New pairing key IDs in the client use the lowercase hyphenated UUID string. Use the record's exact key ID bytes for existing keys.
4. Context = "EXTREME-SHARED-CONVERSATION-V2" || u16(16) || UUID16(pairing). AAD = "EXTREME" || 01 hex || LP(algorithm label) || LP(key ID) || LP(context). Never insert device-local account IDs here.
5. Seal the payload with a 32-byte key and fresh 12-byte nonce. Algorithm byte 1 means CHACHA20-POLY1305 and 2 means AES-256-GCM. Uppercase labels above are exact AAD strings. Store the 16-byte tag separately.
6. Serialize in the order below. Encode the entire result with standard padded Base64, no whitespace, prefixed with EXTREME1:. Reject transport exceeding 4096 bytes even if the source passed. Do not split it.

| Field | Bytes |
|---|---:|
| ASCII EXTREME | 7 |
| Envelope version 01 | 1 |
| Algorithm | 1 |
| Key ID length K | 2 |
| Key ID | K = 1…256 |
| Nonce | 12 |
| Ciphertext length C | 4 |
| Ciphertext | C ≤ 1048576 before transport restrictions |
| Tag | 16 |

Bound input before allocation. Require canonical Base64, complete consumption, supported identifiers, exact scoped key selection and successful authentication before parsing UTF-8. Use the envelope algorithm even if the global preference changed. Reverse CE only after opening E+CE. On any failure suppress decoded output, retain original transport and report a local error without secrets.

## CE alone

The iOS composer uses EXTREMECE1: followed by Base64(UTF-8(CE(source))), at most 4096 bytes total. Both the client and package emit this format. Reject empty, noncanonical Base64 and invalid UTF-8. Only the package helper retains read compatibility with the earlier EXTREME-CE1: plus raw CE characters. Telegram does not recognize this old package-only prefix. Never attempt the legacy decoder on malformed canonical payloads. Standalone CE has no authentication or recipient restriction.

## Pairing

Generate a fresh X25519 key pair and 32 random salt bytes per invitation. Accept salt lengths 16…64 and exactly 32 bytes per raw public key. Transcript suffix = lowercase hyphenated pairing UUID in ASCII || lesser public key || greater public key, comparing unsigned bytes lexicographically. Derive 32 bytes using HKDF-SHA256 with X25519 shared secret as input, invitation salt and info "EXTREME|PAIRING|v1|" || suffix. Reject agreement failures.

Display the first 16 bytes of SHA-256("EXTREME|FINGERPRINT|v1|" || suffix) as 32 uppercase hex digits. Require independent comparison. QR and invitation exchange alone leave trust pending. Require single consumption, expiry at 600 seconds and local cancellation before completion. Cancellation cannot recall a shared payload. Persistent replay and cancellation tests remain required.

## File versions

Current .extremekey JSON fields are format EXTREMEKEY, version 2, salt (Base64, 16 decoded bytes) and combinedCiphertext (Base64 of nonce || ciphertext || tag). PBKDF2-HMAC-SHA256 uses UTF-8 password bytes, 600000 iterations and 32 output bytes. AES-256-GCM AAD is EXTREME-KEY-EXPORT-V2. Authenticated inner JSON contains version 2, managedKey, pairingRecord and secret. Cross-platform restore remains pending nested record schemas and fixtures. No portable .extremebackup profile is approved yet.

## Known answers

Public test material only. Never reuse these inputs in production. Hex fields encode raw bytes. The two examples use E and E+CE respectively. Node.js 24.22.3 generated and reopened both using its standard crypto library. Swift execution remains pending.

```json
{
  "key": "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  "id": "00010203-0405-0607-0809-0a0b0c0d0e0f",
  "source": "Я",
  "ce": "EXTREMECE1:0KDQhw==",
  "tests": [
    {
      "name": "CHACHA20-POLY1305",
      "nonce": "202122232425262728292a2b",
      "aad": "45585452454d45010000001143484143484132302d504f4c59313330350000002430303031303230332d303430352d303630372d303830392d3061306230633064306530660000003045585452454d452d5348415245442d434f4e564552534154494f4e2d56320010000102030405060708090a0b0c0d0e0f",
      "plaintext": "45585452454d452d544558542d56320a450ad0af",
      "transport": "EXTREME1:RVhUUkVNRQEBACQwMDAxMDIwMy0wNDA1LTA2MDctMDgwOS0wYTBiMGMwZDBlMGYgISIjJCUmJygpKisAAAAUNr/cLlSiuRfPgPWcZGm9sj5krp0DJj0rpBuW+cJp+N4T3k/J"
    },
    {
      "name": "AES-256-GCM",
      "nonce": "2c2d2e2f3031323334353637",
      "aad": "45585452454d45010000000b4145532d3235362d47434d0000002430303031303230332d303430352d303630372d303830392d3061306230633064306530660000003045585452454d452d5348415245442d434f4e564552534154494f4e2d56320010000102030405060708090a0b0c0d0e0f",
      "plaintext": "45585452454d452d544558542d56320a452b43450ad0a0d087",
      "transport": "EXTREME1:RVhUUkVNRQECACQwMDAxMDIwMy0wNDA1LTA2MDctMDgwOS0wYTBiMGMwZDBlMGYsLS4vMDEyMzQ1NjcAAAAZF6VxRCfcoeFijcWyFrVYEpAha4lstYd/0mMp9Ze9dWkkSPVuCotHzmk="
    }
  ]
}
```
