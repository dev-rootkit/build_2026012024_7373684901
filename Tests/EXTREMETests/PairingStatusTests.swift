import XCTest
@testable import EXTREME

final class PairingStatusTests: XCTestCase {

    func testPairingStatusRawValues() {
        XCTAssertEqual(PairingStatus.pending.rawValue, "pending")
        XCTAssertEqual(PairingStatus.paired.rawValue, "paired")
        XCTAssertEqual(PairingStatus.verified.rawValue, "verified")
        XCTAssertEqual(PairingStatus.revoked.rawValue, "revoked")
    }

    func testPairingStatusCanBeEncodedAndDecoded() throws {
        let statuses: [PairingStatus] = [
            .pending,
            .paired,
            .verified,
            .revoked
        ]

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for status in statuses {
            let data = try encoder.encode(status)
            let decoded = try decoder.decode(
                PairingStatus.self,
                from: data
            )

            XCTAssertEqual(decoded, status)
        }
    }

    func testPairingStatusIsCaseSensitive() {
        XCTAssertNil(
            PairingStatus(rawValue: "Verified")
        )

        XCTAssertNil(
            PairingStatus(rawValue: "PENDING")
        )
    }

    func testUnknownPairingStatusIsRejected() {
        XCTAssertNil(
            PairingStatus(rawValue: "unknown")
        )
    }
}
