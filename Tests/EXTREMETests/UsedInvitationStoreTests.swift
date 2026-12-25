import XCTest
@testable import EXTREME

final class UsedInvitationStoreTests: XCTestCase {

    private func makeStore() throws -> (UsedInvitationStore, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let keyStore = PairingIntegrityKeyStore(
            service: "com.extreme.tests.\(UUID().uuidString)"
        )
        let store = try UsedInvitationStore(
            fileURL: directory.appendingPathComponent("used.json"),
            keyStore: keyStore
        )
        return (store, directory)
    }

    func testNewStoreHasNoUsedInvitations() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertFalse(try store.contains(UUID()))
    }

    func testMarkedInvitationIsRemembered() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID()
        try store.markUsed(id)
        XCTAssertTrue(try store.contains(id))
    }

    func testInvitationCannotBeMarkedUsedTwice() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID()
        try store.markUsed(id)
        XCTAssertThrowsError(try store.markUsed(id))
    }

    func testSeparateStoreInstancesCannotConsumeSameInvitationTwice() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let service = "com.extreme.tests.\\(UUID().uuidString)"
        let keyStore = PairingIntegrityKeyStore(service: service)
        _ = try keyStore.loadOrCreateKey()
        let url = directory.appendingPathComponent("used.json")
        let first = try UsedInvitationStore(fileURL: url, keyStore: keyStore)
        let second = try UsedInvitationStore(fileURL: url, keyStore: keyStore)
        let id = UUID()
        let resultsLock = NSLock()
        var successes = 0
        var alreadyUsed = 0

        DispatchQueue.concurrentPerform(iterations: 2) { index in
            do {
                try (index == 0 ? first : second).markUsed(id)
                resultsLock.lock()
                successes += 1
                resultsLock.unlock()
            } catch EXTREMEError.pairingAlreadyUsed {
                resultsLock.lock()
                alreadyUsed += 1
                resultsLock.unlock()
            } catch {
                XCTFail("Unexpected persistence error: \\(error)")
            }
        }

        XCTAssertEqual(successes, 1)
        XCTAssertEqual(alreadyUsed, 1)
    }

    func testTamperedReplayDatabaseIsRejected() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.markUsed(UUID())

        let url = directory.appendingPathComponent("used.json")
        let data = try Data(contentsOf: url)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let encodedPayload = try XCTUnwrap(object["payload"] as? String)
        var payload = try XCTUnwrap(Data(base64Encoded: encodedPayload))
        payload[0] ^= 0x01
        object["payload"] = payload.base64EncodedString()
        try JSONSerialization.data(withJSONObject: object).write(to: url)

        XCTAssertThrowsError(try store.contains(UUID()))
    }
}
