import Foundation

struct EXTREMEVersion: Equatable, Comparable {

    let major: UInt8
    let minor: UInt8
    let patch: UInt8

    static let current = EXTREMEVersion(
        major: 1,
        minor: 0,
        patch: 0
    )

    static func < (
        lhs: EXTREMEVersion,
        rhs: EXTREMEVersion
    ) -> Bool {

        if lhs.major != rhs.major {
            return lhs.major < rhs.major
        }

        if lhs.minor != rhs.minor {
            return lhs.minor < rhs.minor
        }

        return lhs.patch < rhs.patch
    }
}
