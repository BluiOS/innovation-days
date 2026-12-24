import XCTest
#if canImport(NetworkFrameworkDemo)
@testable import NetworkFrameworkDemo
#else
@testable import NetworkProtocol
#endif

final class ProtocolTests: XCTestCase {
    func testFragmentedAndCoalescedFrames() throws {
        let a = try Frame.encode(Packet(kind: .ping, nonce: "a"))
        let b = try Frame.encode(Packet(kind: .pong, nonce: "a"))
        var decoder = FrameDecoder()
        XCTAssertTrue(try decoder.append(Data(a.prefix(2))).isEmpty)
        let packets = try decoder.append(Data(a.dropFirst(2)) + b)
        XCTAssertEqual(packets.map(\.kind), [.ping, .pong])
        XCTAssertNoThrow(try decoder.finish())
    }
    func testOversizeTruncatedAndVersion() throws {
        var decoder = FrameDecoder()
        XCTAssertThrowsError(try decoder.append(Data([0, 1, 0, 1]))) { XCTAssertEqual($0 as? WireError, .oversized) }
        var partial = FrameDecoder()
        _ = try partial.append(Data([0, 0, 0, 5, 1]))
        XCTAssertThrowsError(try partial.finish())
        var packet = Packet(kind: .ping)
        packet.version = 2
        let body = try JSONEncoder().encode(packet)
        XCTAssertThrowsError(try Frame.decode(body)) { XCTAssertEqual($0 as? WireError, .unsupportedVersion) }
    }
    func testDisconnectAtFrameBoundaryAndMidFrame() throws {
        let bytes = try Frame.encode(Packet(kind: .leave, session: UUID().uuidString))
        var complete = FrameDecoder()
        XCTAssertEqual(try complete.append(bytes).count, 1)
        XCTAssertNoThrow(try complete.finish())
        for end in 1..<bytes.count {
            var partial = FrameDecoder()
            _ = try partial.append(Data(bytes.prefix(end)))
            XCTAssertThrowsError(try partial.finish(), "Expected truncated frame at byte \(end)")
        }
    }
    func testInvitationValidationAndCollision() {
        let a = "00000000-0000-0000-0000-000000000001"
        let b = "00000000-0000-0000-0000-000000000002"
        var invite = Packet(kind: .invite, peer: a, name: "Player", session: UUID().uuidString)
        XCTAssertTrue(SessionRules.validInvite(invite))
        invite.session = "bad"
        XCTAssertFalse(SessionRules.validInvite(invite))
        XCTAssertTrue(SessionRules.yieldOutgoing(local: b, expectedPeer: a, incoming: a, connecting: true))
        XCTAssertFalse(SessionRules.yieldOutgoing(local: a, expectedPeer: b, incoming: b, connecting: true))
        XCTAssertFalse(SessionRules.yieldOutgoing(local: b, expectedPeer: a, incoming: a, connecting: false))
        XCTAssertFalse(SessionRules.yieldOutgoing(local: b, expectedPeer: nil, incoming: a, connecting: true))
    }
    func testSnapshotValidation() throws {
        let initial = Board()
        var next = initial
        try next.move(0, player: 1, expected: 0)
        XCTAssertTrue(next.isValidSuccessor(of: initial))
        var forged = next
        forged.winner = 1
        XCTAssertFalse(forged.isValidSuccessor(of: initial))
        XCTAssertFalse(initial.isValidSuccessor(of: next))
    }
    func testAuthoritativeBoard() throws {
        var board = Board()
        XCTAssertThrowsError(try board.move(0, player: 2, expected: 0))
        try board.move(0, player: 1, expected: 0)
        XCTAssertThrowsError(try board.move(1, player: 2, expected: 0))
        XCTAssertThrowsError(try board.move(0, player: 2, expected: 1))
        try board.move(3, player: 2, expected: 1)
        try board.move(1, player: 1, expected: 2)
        try board.move(4, player: 2, expected: 3)
        try board.move(2, player: 1, expected: 4)
        XCTAssertEqual(board.winner, 1)
        XCTAssertThrowsError(try board.move(8, player: 2, expected: 5))
    }
}

extension ProtocolTests {
    func testPendingMoveRequiresExactIndexAndRevision() throws {
        var previous = Board()
        try previous.move(0, player: 1, expected: 0)
        var correct = previous
        try correct.move(4, player: 2, expected: 1)
        var different = previous
        try different.move(8, player: 2, expected: 1)
        let pending = PendingMove(index: 4, revision: 1)
        XCTAssertTrue(pending.matches(correct, previous: previous))
        XCTAssertFalse(pending.matches(different, previous: previous))
        XCTAssertFalse(PendingMove(index: 4, revision: 0).matches(correct, previous: previous))
    }
    func testZeroLengthAndMalformedFrames() {
        var decoder = FrameDecoder()
        XCTAssertThrowsError(try decoder.append(Data([0, 0, 0, 0])))
        var malformed = FrameDecoder()
        XCTAssertThrowsError(try malformed.append(Data([0, 0, 0, 1, 0xff])))
    }
}

#if canImport(NetworkFrameworkDemo)
extension ProtocolTests {
    @MainActor func testLoopbackLabAndCancellation() async throws {
        _ = try await LabExamples.tcp()
        _ = try await LabExamples.udp()
        let task = Task { try await LabExamples.tcp() }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelled example should stop")
        } catch { }
    }

    @MainActor func testTwoSessionsPlayRematchAndDisconnect() async throws {
        let a = Session()
        let b = Session()
        a.start(); b.start()
        defer { a.stop(); b.stop() }
        func wait(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now.advanced(by: .seconds(15))
            while !condition() {
                if ContinuousClock.now >= deadline { throw LabExamples.Failure.timeout }
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        try await wait { a.peers.contains { $0.id == b.identity } }
        let peer = try XCTUnwrap(a.peers.first { $0.id == b.identity })
        a.invite(peer)
        try await wait { b.phase == .invited }
        b.accept()
        try await wait { a.phase == .playing && b.phase == .playing }
        for (player, index) in [(a, 0), (b, 3), (a, 1), (b, 4), (a, 2)] {
            player.move(index)
            let revision = (player.board?.revision ?? 0)
            try await wait { a.board == b.board && (a.board?.revision ?? 0) >= revision && b.pendingMove == nil }
        }
        try await wait { a.board?.winner == 1 && b.board?.winner == 1 }
        a.rematch(); b.rematch()
        try await wait { a.board == Board() && b.board == Board() }
        b.leave()
        try await wait { a.phase == .idle && b.phase == .idle }
    }
}
#endif

#if canImport(NetworkFrameworkDemo)
extension ProtocolTests {
    @MainActor func testSimultaneousInvitationsChooseOneConnection() async throws {
        let a = Session(), b = Session()
        a.start(); b.start()
        defer { a.stop(); b.stop() }
        func wait(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now.advanced(by: .seconds(15))
            while !condition() {
                if ContinuousClock.now >= deadline { throw LabExamples.Failure.timeout }
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        try await wait {
            a.peers.contains { $0.id == b.identity } && b.peers.contains { $0.id == a.identity }
        }
        let ab = try XCTUnwrap(a.peers.first { $0.id == b.identity })
        let ba = try XCTUnwrap(b.peers.first { $0.id == a.identity })
        a.invite(ab); b.invite(ba)
        try await wait { a.phase == .invited || b.phase == .invited }
        let guest = a.phase == .invited ? a : b
        let host = guest === a ? b : a
        guest.accept()
        try await wait { a.phase == .playing && b.phase == .playing }
        XCTAssertEqual(host.identity, min(a.identity, b.identity))
        XCTAssertTrue(host.host)
        XCTAssertFalse(guest.host)
        host.leave()
        try await wait { a.phase == .idle && b.phase == .idle }
    }
}
#endif

#if canImport(NetworkFrameworkDemo)
extension ProtocolTests {
    @MainActor func testDeclineCancellationAndRecovery() async throws {
        let a = Session(), b = Session()
        a.start(); b.start()
        defer { a.stop(); b.stop() }
        func wait(_ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now.advanced(by: .seconds(15))
            while !condition() {
                if ContinuousClock.now >= deadline { throw LabExamples.Failure.timeout }
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        func peer() throws -> Peer { try XCTUnwrap(a.peers.first { $0.id == b.identity }) }
        try await wait { a.peers.contains { $0.id == b.identity } }
        a.invite(try peer())
        try await wait { b.phase == .invited }
        b.decline()
        try await wait { a.phase == .idle && b.phase == .idle }
        a.invite(try peer())
        try await wait { b.phase == .invited }
        a.leave()
        try await wait { a.phase == .idle && b.phase == .idle }
        a.invite(try peer())
        try await wait { b.phase == .invited }
        b.accept()
        try await wait { a.phase == .playing && b.phase == .playing }
        a.ping()
        try await wait { a.rtt != nil }
        b.stop()
        try await wait { a.phase == .idle }
        b.start()
        try await wait { a.peers.contains { $0.id == b.identity } }
        a.invite(try peer())
        try await wait { b.phase == .invited }
        b.accept()
        try await wait { a.phase == .playing && b.phase == .playing }
    }

    @MainActor func testPathExample() async throws {
        let result = try await LabExamples.path()
        XCTAssertTrue(result.contains("available:"))
        let task = Task { try await LabExamples.tcp() }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelled example should stop")
        } catch {
            XCTAssertTrue(task.isCancelled)
        }
    }
}
#endif

extension ProtocolTests {
    func testPayloadFramingIsIndependentOfGame() throws {
        let body = Data([0, 255, 17])
        let frame = try LengthPrefixedDecoder.encode(body)
        var decoder = LengthPrefixedDecoder()
        XCTAssertTrue(try decoder.append(Data(frame.prefix(2))).isEmpty)
        XCTAssertEqual(try decoder.append(Data(frame.dropFirst(2))), [body])
        XCTAssertNoThrow(try decoder.finish())
    }
}
