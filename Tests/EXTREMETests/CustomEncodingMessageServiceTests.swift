import XCTest
@testable import EXTREME

final class CustomEncodingMessageServiceTests: XCTestCase {
    func testCustomEncodingRoundTripsSupportedText() throws {
        let original = "Привет, это тест EXTREME — сообщение"
        let transport = try CustomEncodingMessageService.encodeForTransport(original)
        XCTAssertTrue(transport.hasPrefix("EXTREME-CE1:"))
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
}
