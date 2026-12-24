import Foundation


struct Board: Codable, Equatable {
    var cells = Array(repeating: 0, count: 9)
    var turn = 1
    var revision = 0
    var winner: Int? = nil
    var finished: Bool { winner != nil }
    func isValidSuccessor(of previous: Board) -> Bool {
        guard previous.cells.count == 9, cells.count == 9 else { return false }
        for index in 0..<9 {
            var candidate = previous
            if (try? candidate.move(index, player: previous.turn, expected: previous.revision)) != nil,
               candidate == self { return true }
        }
        return false
    }
    mutating func move(_ index: Int, player: Int, expected: Int) throws {
        guard cells.count == 9, !finished, expected == revision, player == turn,
              cells.indices.contains(index), cells[index] == 0 else { throw WireError.invalidMove }
        cells[index] = player
        revision += 1
        let lines = [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]]
        if lines.contains(where: { $0.allSatisfy { cells[$0] == player } }) { winner = player }
        else if revision == 9 { winner = 0 }
        else { turn = 3 - player }
    }
}

struct Packet: Codable {
    enum Kind: String, Codable {
        case invite, accept, decline, snapshot, move, rematch, leave, ping, pong
    }
    var version = 1
    var kind: Kind
    var peer: String? = nil
    var name: String? = nil
    var session: String? = nil
    var board: Board? = nil
    var index: Int? = nil
    var revision: Int? = nil
    var nonce: String? = nil
}

enum Frame {
    static let maximum = LengthPrefixedDecoder.maximum
    static func encode(_ packet: Packet) throws -> Data {
        let body = try JSONEncoder().encode(packet)
        guard body.count <= maximum else { throw WireError.oversized }
        return try LengthPrefixedDecoder.encode(body)
    }
    static func decode(_ body: Data) throws -> Packet {
        let packet = try JSONDecoder().decode(Packet.self, from: body)
        guard packet.version == 1 else { throw WireError.unsupportedVersion }
        return packet
    }
}

struct FrameDecoder {
    private var stream = LengthPrefixedDecoder()
    private(set) var lastFrameSizes: [Int] = []
    mutating func append(_ data: Data) throws -> [Packet] {
        let bodies = try stream.append(data)
        lastFrameSizes = bodies.map { $0.count + 4 }
        return try bodies.map(Frame.decode)
    }
    func finish() throws { try stream.finish() }
}

struct PendingMove: Equatable {
    let index: Int
    let revision: Int
    func matches(_ next: Board, previous: Board) -> Bool {
        var expected = previous
        return (try? expected.move(index, player: 2, expected: revision)) != nil && expected == next
    }
}

enum SessionRules {
    static func validInvite(_ packet: Packet) -> Bool {
        guard packet.kind == .invite, let peer = packet.peer,
              let id = UUID(uuidString: peer), peer == id.uuidString.lowercased(),
              let session = packet.session, UUID(uuidString: session) != nil,
              let name = packet.name, !name.isEmpty, name.utf8.count <= 128 else { return false }
        return true
    }

    // The lower identity keeps its outgoing connection. Both peers make the same choice.
    static func yieldOutgoing(local: String, expectedPeer: String?, incoming: String, connecting: Bool) -> Bool {
        connecting && expectedPeer == incoming && local > incoming
    }
}
