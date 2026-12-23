
import XCTest
@testable import EXTREME

final class EncodingEngineTests: XCTestCase {

    // MARK: - Cyrillic

    func testCyrillicRoundTrip() throws {
        let original = "Привет, мир!"

        let encoded = try EncodingEngine.encode(original)
        let decoded = try EncodingEngine.decode(encoded)

        XCTAssertEqual(decoded, original)
        XCTAssertNotEqual(encoded, original)
    }

    // MARK: - Latin

    func testLatinRoundTrip() throws {
        let original = "Hello, EXTREME!"

        let encoded = try EncodingEngine.encode(original)
        let decoded = try EncodingEngine.decode(encoded)

        XCTAssertEqual(decoded, original)
    }

    // MARK: - Empty Input

    func testEmptyString() throws {
        let original = ""

        let encoded = try EncodingEngine.encode(original)
        let decoded = try EncodingEngine.decode(encoded)

        XCTAssertEqual(decoded, original)
    }

    // MARK: - Unsupported Unicode

    func testUnsupportedUnicodeIsRejected() {
        XCTAssertThrowsError(
            try EncodingEngine.encode("😀")
        )
    }
}
