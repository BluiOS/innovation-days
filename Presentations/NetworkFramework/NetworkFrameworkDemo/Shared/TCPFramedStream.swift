import Foundation
import Network

/// Reads and writes length-prefixed payloads over a TCP connection.
/// Payload encoding and session rules belong to the caller.
struct TCPFramedStream {
    private var decoder = LengthPrefixedDecoder()

    mutating func receive(from connection: NetworkConnection<TCP>) async throws -> (payloads: [Data], ended: Bool) {
        let message = try await connection.receive(atMost: 16_384)
        try Task.checkCancellation()
        let payloads = try decoder.append(message.content)
        let ended = message.content.isEmpty || message.metadata.endOfStream
        if ended { try decoder.finish() }
        return (payloads, ended)
    }

    static func send(_ payload: Data, on connection: NetworkConnection<TCP>, final: Bool) async throws {
        let frame = try LengthPrefixedDecoder.encode(payload)
        try await connection.send(frame, endOfStream: final)
    }
}
