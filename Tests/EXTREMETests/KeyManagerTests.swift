import XCTest
@testable import EXTREME

final class KeyManagerTests: XCTestCase {

    func makeKey(
        id: String = "test-key",
        lifecycle: KeyLifecycleState = .active,
        trust: KeyTrustState = .pending
    ) -> ManagedKey {

        let state = KeyState(
            keyID: id,
            lifecycle: lifecycle,
            trust: trust,
            createdAt: Date(),
            updatedAt: Date()
        )

        return ManagedKey(
            state: state,
            fingerprint: "7A3F91C25D80B4E6"
        )
    }

    func testPendingKeyCannotEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        XCTAssertFalse(
            manager.canEncrypt(using: "test-key")
        )
    }

    func testVerifiedActiveKeyCanEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(
            makeKey(trust: .verified)
        )

        XCTAssertTrue(
            manager.canEncrypt(using: "test-key")
        )
    }

    func testArchivedKeyCannotEncrypt() throws {
        let manager = KeyManager()
        try manager.addKey(
            makeKey(trust: .verified)
        )

        try manager.archiveKey("test-key")

        XCTAssertFalse(
            manager.canEncrypt(using: "test-key")
        )
    }

    func testRevokedKeyCannotDecrypt() throws {
        let manager = KeyManager()
        try manager.addKey(makeKey())

        try manager.revokeKey("test-key")

        XCTAssertFalse(
            manager.canDecrypt(using: "test-key")
        )
    }

    func testUnknownKeyCannotEncrypt() {
        let manager = KeyManager()

        XCTAssertFalse(
            manager.canEncrypt(using: "missing-key")
        )
    }
}
