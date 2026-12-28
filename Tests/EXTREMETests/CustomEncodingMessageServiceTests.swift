import XCTest
@testable import EXTREME

final class CustomEncodingMessageServiceTests: XCTestCase {
    func testCustomEncodingRoundTripsSupportedText() throws {
        let original = "Привет, это тест EXTREME — сообщение"
        let transport = try CustomEncodingMessageService.encodeForTransport(original)
        XCTAssertTrue(transport.hasPrefix("EXTREMECE1:"))
        XCTAssertNotEqual(transport, original)
        XCTAssertEqual(
            try CustomEncodingMessageService.decodeFromTransport(transport),
            original
        )
    }

    func testCustomEncodingRejectsUnrepresentableText() {
        XCTAssertThrowsError(
            try CustomEncodingMessageService.encodeForTransport("Emoji 🐘")
        )
    }

    func testCustomEncodingRejectsInvalidPrefix() {
        XCTAssertThrowsError(
            try CustomEncodingMessageService.decodeFromTransport("ordinary text")
        )
    }

    func testCustomEncodingEnforcesTransportLimit() {
        XCTAssertThrowsError(
            try CustomEncodingMessageService.encodeForTransport(
                String(repeating: "A", count: 5000)
            )
        )
    }

    func testCanonicalBytesAndLegacyRead() throws {
        XCTAssertEqual(try CustomEncodingMessageService.encodeForTransport("Я"), "EXTREMECE1:0KDQhw==")
        XCTAssertEqual(try CustomEncodingMessageService.decodeFromTransport("EXTREMECE1:0KDQhw=="), "Я")
        XCTAssertEqual(try CustomEncodingMessageService.decodeFromTransport("EXTREME-CE1:РЇ"), "Я")
    }

    func testInvalidTransportIsRejected() {
        for value in ["EXTREMECE1:", "EXTREME-CE1:", "EXTREMECE1:QQ", "EXTREMECE1:QR==",
                      "EXTREMECE1:QQ==\n", "EXTREMECE1:/w==", "EXTREMECE1:%%%"] {
            XCTAssertThrowsError(try CustomEncodingMessageService.decodeFromTransport(value))
        }
        XCTAssertThrowsError(try CustomEncodingMessageService.encodeForTransport(""))
    }

    func testBase64ExpansionBoundary() throws {
        let input = String(repeating: "A", count: 3063)
        let transport = try CustomEncodingMessageService.encodeForTransport(input)
        XCTAssertEqual(transport.utf8.count, 4095)
        XCTAssertEqual(try CustomEncodingMessageService.decodeFromTransport(transport), input)
        XCTAssertThrowsError(try CustomEncodingMessageService.encodeForTransport(input + "A"))
        XCTAssertThrowsError(try CustomEncodingMessageService.decodeFromTransport(transport + "QUFB"))
    }
}
