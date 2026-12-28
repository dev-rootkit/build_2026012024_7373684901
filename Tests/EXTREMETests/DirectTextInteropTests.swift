import Foundation
import CryptoKit
import XCTest
@testable import EXTREME

/// Independent Node.js known answers from docs/CROSS_PLATFORM_PROTOCOL.md.
final class DirectTextInteropTests: XCTestCase {
    func testDirectTextKnownAnswers() throws {
        let key = SymmetricKey(data: Data((0..<32).map { UInt8($0) }))
        let keyID = "00010203-0405-0607-0809-0a0b0c0d0e0f"
        var context = Data("EXTREME-SHARED-CONVERSATION-V2".utf8)
        context.append(contentsOf: [0, 16])
        context.append(contentsOf: (0..<16).map { UInt8($0) })

        let examples: [(String, EncryptionAlgorithm, String)] = [
            ("EXTREME1:RVhUUkVNRQEBACQwMDAxMDIwMy0wNDA1LTA2MDctMDgwOS0wYTBiMGMwZDBlMGYgISIjJCUmJygpKisAAAAUNr/cLlSiuRfPgPWcZGm9sj5krp0DJj0rpBuW+cJp+N4T3k/J",
             .chaCha20Poly1305, "EXTREME-TEXT-V2\nE\nЯ"),
            ("EXTREME1:RVhUUkVNRQECACQwMDAxMDIwMy0wNDA1LTA2MDctMDgwOS0wYTBiMGMwZDBlMGYsLS4vMDEyMzQ1NjcAAAAZF6VxRCfcoeFijcWyFrVYEpAha4lstYd/0mMp9Ze9dWkkSPVuCotHzmk=",
             .aes256GCM, "EXTREME-TEXT-V2\nE+CE\nРЇ")
        ]
        for (text, algorithm, expected) in examples {
            let raw = try XCTUnwrap(Data(base64Encoded: String(text.dropFirst("EXTREME1:".count))))
            let envelope = try MessageEnvelopeCodec.decode(raw)
            XCTAssertEqual(envelope.algorithm, algorithm)
            XCTAssertEqual(envelope.keyID, keyID)
            XCTAssertEqual(try MessageEnvelopeCodec.encode(envelope), raw)
            let opened = try EncryptionEngine.decrypt(
                envelope, using: key, expectedKeyID: keyID, context: context
            )
            XCTAssertEqual(opened, Data(expected.utf8))
        }
    }

    func testCustomEncodingContent() throws {
        XCTAssertEqual(try EncodingEngine.encode("Я"), "РЇ")
        XCTAssertEqual(try EncodingEngine.decode("РЇ"), "Я")
    }
}
