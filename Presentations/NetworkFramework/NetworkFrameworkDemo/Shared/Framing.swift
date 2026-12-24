import Foundation

enum WireError: Error, Equatable {
    case oversized, malformed, unsupportedVersion, invalidState, invalidMove, truncated
}


/// A length-prefixed byte stream. Payload interpretation belongs to the caller.
struct LengthPrefixedDecoder {
    static let maximum = 65_536
    private var buffer = Data()

    static func encode(_ body: Data) throws -> Data {
        guard !body.isEmpty, body.count <= maximum else { throw WireError.oversized }
        var length = UInt32(body.count).bigEndian
        var result = withUnsafeBytes(of: &length) { Data($0) }
        result.append(body)
        return result
    }

    mutating func append(_ data: Data) throws -> [Data] {
        buffer.append(data)
        var bodies: [Data] = []
        while buffer.count >= 4 {
            let size = buffer.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            guard size > 0, size <= Self.maximum else { throw WireError.oversized }
            guard buffer.count >= 4 + Int(size) else { break }
            bodies.append(Data(buffer.dropFirst(4).prefix(Int(size))))
            buffer.removeFirst(4 + Int(size))
        }
        return bodies
    }

    func finish() throws {
        guard buffer.isEmpty else { throw WireError.truncated }
    }
}
