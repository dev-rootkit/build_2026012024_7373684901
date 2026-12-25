import XCTest
@testable import EXTREME

final class KeychainSymmetricKeyStoreTests: XCTestCase {
    private func makeStore() -> (KeychainSymmetricKeyStore, String) {
        let service = "dev-rootkit.EXTREME.tests.\(UUID().uuidString)"
        return (KeychainSymmetricKeyStore(service: service), service)
    }

    private func makeReference() throws -> ChatKeyReference {
        try ChatKeyReference(chatID: 42, keyID: "key-test-01")
    }

    func testStoresAndLoadsA256BitKey() throws {
        let (store, _) = makeStore()
        let reference = try makeReference()
        let key = Data(repeating: 0x5a, count: 32)
        try store.store(key, for: reference)
        XCTAssertEqual(try store.load(for: reference), key)
        try store.delete(for: reference)
    }

    func testRejectsNon256BitKey() throws {
        let (store, _) = makeStore()
        XCTAssertThrowsError(
            try store.store(Data(repeating: 0x01, count: 31), for: makeReference())
        )
    }

    func testRejectsDuplicateKeyInsteadOfOverwriting() throws {
        let (store, _) = makeStore()
        let reference = try makeReference()
        let original = Data(repeating: 0x11, count: 32)
        try store.store(original, for: reference)

        XCTAssertThrowsError(
            try store.store(Data(repeating: 0x22, count: 32), for: reference)
        )
        XCTAssertEqual(try store.load(for: reference), original)
        try store.delete(for: reference)
    }

    func testMissingKeyReturnsKeyNotFound() throws {
        let (store, _) = makeStore()
        XCTAssertThrowsError(try store.load(for: makeReference())) { error in
            XCTAssertEqual(error as? EXTREMEError, .keyNotFound)
        }
    }

    func testDifferentChatsHaveSeparateKeyEntries() throws {
        let (store, _) = makeStore()
        let first = try ChatKeyReference(chatID: 1, keyID: "same")
        let second = try ChatKeyReference(chatID: 2, keyID: "same")
        let firstKey = Data(repeating: 0x31, count: 32)
        let secondKey = Data(repeating: 0x32, count: 32)

        try store.store(firstKey, for: first)
        try store.store(secondKey, for: second)
        XCTAssertEqual(try store.load(for: first), firstKey)
        XCTAssertEqual(try store.load(for: second), secondKey)
        try store.delete(for: first)
        try store.delete(for: second)
    }
}
