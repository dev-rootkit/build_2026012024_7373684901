import Foundation

enum EXTREMEConfiguration {

    enum Application {
        static let name = "EXTREME"
        static let version = "1.0.0"
        static let build = "001"
    }

    enum ProtocolInfo {
        static let identifier = "EXTREME"
        static let currentVersion: UInt8 = 1
    }

    enum Security {
        static let minimumPINLength = 8
        static let maximumPINAttempts = 5
        static let backgroundLockInterval: TimeInterval = 300
    }

    enum Pairing {
        static let invitationLifetime: TimeInterval = 600
    }

    enum Clipboard {
        static let expirationInterval: TimeInterval = 60
    }
}
