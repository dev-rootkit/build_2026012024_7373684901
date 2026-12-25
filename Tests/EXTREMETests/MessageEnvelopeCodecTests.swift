import XCTest
@testable import EXTREME

final class MessageEnvelopeCodecTests: XCTestCase {
    private func makeEnvelope(
        algorithm: EncryptionAlgorithm = .chaCha20Poly1305
    ) -> MessageEnvelope {
        MessageEnvelope(
            version: 1,
            algorithm: algorithm,
            keyID: "test-key-01",
            nonce: Data(repeating: 0x11, count: 12),
            ciphertext: Data([0x41, 0x42, 0x43]),
            authenticationTag: Data(repeating: 0x22, count: 16)
        )
    }

    func testRoundTripForSupportedAlgorithms() throws {
        for algorithm in EncryptionAlgorithm.allCases {
            let original = makeEnvelope(algorithm: algorithm)
            let encoded = try MessageEnvelopeCodec.encode(original)
            XCTAssertEqual(try MessageEnvelopeCodec.decode(encoded), original)
        }
    }

    func testDecoderRejectsTruncatedEnvelope() throws {
        let encoded = try MessageEnvelopeCodec.encode(makeEnvelope())
        XCTAssertThrowsError(
            try MessageEnvelopeCodec.decode(Data(encoded.dropLast()))
        )
    }

    func testDecoderRejectsInputLargerThanMaximumEnvelope() throws {
        let oversized = Data(
            repeating: 0,
            count: 7 + 1 + 1 + 2 + 256 + 12 + 4 + MessageEnvelopeCodec.maximumCiphertextLength + 17
        )
        XCTAssertThrowsError(try MessageEnvelopeCodec.decode(oversized))
    }

    func testDecoderRejectsTrailingBytes() throws {
        var encoded = try MessageEnvelopeCodec.encode(makeEnvelope())
        encoded.append(0xff)
        XCTAssertThrowsError(try MessageEnvelopeCodec.decode(encoded))
    }

    func testDecoderRejectsUnknownAlgorithm() throws {
        var encoded = [UInt8](try MessageEnvelopeCodec.encode(makeEnvelope()))
        encoded[8] = 0xff
        XCTAssertThrowsError(
            try MessageEnvelopeCodec.decode(Data(encoded))
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .unsupportedAlgorithm)
        }
    }

    func testDecoderRejectsUnsupportedVersion() throws {
        var encoded = [UInt8](try MessageEnvelopeCodec.encode(makeEnvelope()))
        encoded[7] = 2
        XCTAssertThrowsError(
            try MessageEnvelopeCodec.decode(Data(encoded))
        ) { error in
            XCTAssertEqual(error as? EXTREMEError, .unsupportedProtocolVersion)
        }
    }

    func testDecoderRejectsInvalidMagic() throws {
        var encoded = [UInt8](try MessageEnvelopeCodec.encode(makeEnvelope()))
        encoded[0] = 0
        XCTAssertThrowsError(try MessageEnvelopeCodec.decode(Data(encoded)))
    }
}
