import Foundation
import Network
import Combine
import os

struct Peer: Identifiable {
    let endpoint: Bonjour.Endpoint
    let id: String
    let name: String
}

struct Trace: Identifiable {
    let id = UUID()
    let date = Date()
    let text: String
}

enum SessionPhase: String {
    case idle, connecting, invited, playing, closing
}

enum ServiceState: String {
    case stopped, starting, ready, waiting, failed
}

@MainActor final class Session: ObservableObject {
    static let service = "_nw-xo._tcp"
    private let logger = Logger(subsystem: "app.innovation.NetworkFrameworkDemo", category: "session")
    let identity = UUID().uuidString.lowercased()
    @Published var name = "Player " + String(UUID().uuidString.prefix(4))
    @Published private(set) var peers: [Peer] = []
    @Published private(set) var browserState = ServiceState.stopped
    @Published private(set) var listenerState = ServiceState.stopped
    @Published private(set) var registration = "Not registered"
    @Published private(set) var phase = SessionPhase.idle
    @Published private(set) var status = "No active session"
    @Published private(set) var traces: [Trace] = []
    @Published private(set) var path = "No connection"
    @Published private(set) var endpoints = "—"
    @Published private(set) var rtt: Double?
    @Published private(set) var incoming: String?
    @Published private(set) var board: Board?
    @Published private(set) var remoteName = ""
    @Published private(set) var host = false
    @Published private(set) var rematchRequested = false
    @Published private(set) var remoteRematch = false
    @Published private(set) var pendingMove: PendingMove?
    private var browserTask: Task<Void, Never>?
    private var listenerTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var connection: NetworkConnection<TCP>?
    private var writer: Task<Void, Never>?
    private var queue: [(Data, Packet.Kind)] = []
    private var incomingTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var handshakeTimeout: Task<Void, Never>?
    private var moveTimeout: Task<Void, Never>?
    private var closeTimeout: Task<Void, Never>?
    private var generation = UUID()
    private var sessionID: String?
    private var remoteID: String?
    private var pings: [String: ContinuousClock.Instant] = [:]
    private var receivedWindow = ContinuousClock.now
    private var receivedCount = 0
    var busy: Bool { phase != .idle }

    func log(_ text: String) {
        logger.info("\(text, privacy: .public)")
        traces.append(Trace(text: text))
        if traces.count > 300 { traces.removeFirst(traces.count - 300) }
    }

    func start() {
        guard browserTask == nil, listenerTask == nil else { return }
        let token = UUID()
        generation = token
        status = "No active session"
        browserState = .starting
        listenerState = .starting
        registration = "Registering"
        let browser = NetworkBrowser(for: .bonjour(Self.service, includeTxtRecord: true))
        browser.onStateUpdate { [weak self] _, state in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.log("Browser: \(state)")
                switch state {
                case .ready: self.browserState = .ready
                case .waiting: self.browserState = .waiting
                case .failed, .cancelled: self.browserState = .failed
                default: break
                }
            }
        }
        browserTask = Task { [weak self] in
            do {
                try await browser.run { [weak self] results in
                    guard let self, self.generation == token else { return }
                    var found: [String: Peer] = [:]
                    for endpoint in results {
                        let txt = endpoint.txtRecord
                        guard txt["v"] == "1", let id = txt["id"],
                              let uuid = UUID(uuidString: id), uuid.uuidString.lowercased() == id,
                              id != self.identity, let name = txt["name"],
                              !name.isEmpty, name.utf8.count <= 128 else { continue }
                        // A service may appear on multiple interfaces. Keep one endpoint per identity.
                        if found[id] == nil { found[id] = Peer(endpoint: endpoint, id: id, name: name) }
                    }
                    self.peers = found.values.sorted { $0.id < $1.id }
                    self.log("Discovery: \(self.peers.count) peer(s)")
                }
            } catch { self?.log("Browser ended: \(error)") }
            if let self, self.generation == token {
                self.browserTask = nil
                self.browserState = .failed
                self.peers = []
            }
        }
        do {
            let txt = NWTXTRecord(["id": identity, "name": String(name.prefix(32)), "v": "1"])
            let listener = try NetworkListener(for: .bonjour(name: identity, type: Self.service, txtRecord: txt)) { TCP() }
            listener.onStateUpdate { [weak self] _, state in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    self.log("Listener: \(state)")
                    switch state {
                    case .ready: self.listenerState = .ready
                    case .waiting: self.listenerState = .waiting
                    case .failed, .cancelled: self.listenerState = .failed
                    default: break
                    }
                }
            }
            listener.onServiceRegistrationUpdate { [weak self] _, change in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    switch change {
                    case .add(let endpoint): self.registration = String(describing: endpoint)
                    case .remove: self.registration = "Not registered"
                    @unknown default: break
                    }
                }
            }
            listenerTask = Task { [weak self] in
                do {
                    try await listener.run { [weak self] connection in
                        guard let self, self.generation == token else { return }
                        await self.serveIncoming(connection, generation: token)
                    }
                } catch { self?.log("Listener ended: \(error)") }
                if let self, self.generation == token {
                    self.listenerTask = nil
                    self.listenerState = .failed
                    self.registration = "Not registered"
                }
            }
        } catch {
            listenerState = .failed
            registration = "Not registered"
            log("Listener setup failed: \(error)")
        }
    }

    func retry() { stop(); start() }

    func stop() {
        generation = UUID()
        browserTask?.cancel(); browserTask = nil
        listenerTask?.cancel(); listenerTask = nil
        clear("Stopped")
        for task in incomingTasks.values { task.cancel() }
        incomingTasks.removeAll()
        peers = []; browserState = .stopped; listenerState = .stopped
        registration = "Not registered"
    }

    func invite(_ peer: Peer) {
        guard !busy else { return }
        phase = .connecting; host = true; remoteID = peer.id; remoteName = peer.name
        sessionID = UUID().uuidString
        status = "Connecting"
        let endpoint = peer.endpoint.nwEndpoint
        let attempt = sessionID
        armTimeout()
        connectionTask = Task { [weak self] in
            do {
                try await withNetworkConnection(to: endpoint, using: { TCP() }) { [weak self] c in
                    guard let self, self.sessionID == attempt, !Task.isCancelled else { return }
                    self.connection = c
                    self.observe(c)
                    self.send(Packet(kind: .invite, peer: self.identity, name: self.name, session: self.sessionID))
                    await self.receiveConnection(c, outgoing: true)
                }
            } catch {
                if let self, self.sessionID == attempt { self.clear("Connection failed: \(error)") }
            }
        }
    }

    private func serveIncoming(_ c: NetworkConnection<TCP>, generation token: UUID) async {
        guard generation == token, !Task.isCancelled else { return }
        guard incomingTasks.count < 8 else { log("Incoming connection limit reached"); return }
        let key = ObjectIdentifier(c)
        let reader = Task<Void, Never> { [weak self] in
            guard let self, self.generation == token, !Task.isCancelled else { return }
            await self.receiveConnection(c, outgoing: false, generation: token)
        }
        incomingTasks[key] = reader
        let initialTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            if self?.connection !== c { reader.cancel() }
        }
        await withTaskCancellationHandler {
            await reader.value
        } onCancel: {
            reader.cancel()
        }
        initialTimeout.cancel()
        incomingTasks.removeValue(forKey: key)
    }

    private func observe(_ c: NetworkConnection<TCP>) {
        updatePath(c)
        c.onPathUpdate { [weak self] connection, path in
            Task { @MainActor in
                guard let self, self.connection === connection else { return }
                self.log("Path changed: \(path.status)")
                self.updatePath(connection)
            }
        }
        c.onStateUpdate { [weak self] connection, state in
            Task { @MainActor in
                guard let self, self.connection === connection else { return }
                self.log("Connection: \(state)")
            }
        }
    }

    private func armTimeout() {
        handshakeTimeout?.cancel()
        let attempt = sessionID
        handshakeTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, self.sessionID == attempt, self.phase != .playing, self.busy else { return }
            self.clear("Invitation timed out")
        }
    }

    private func receiveConnection(_ c: NetworkConnection<TCP>, outgoing: Bool, generation token: UUID? = nil) async {
        var stream = TCPFramedStream()
        do {
            while !Task.isCancelled {
                let batch = try await stream.receive(from: c)
                if let token, generation != token { return }
                for payload in batch.payloads {
                    let packet = try Frame.decode(payload)
                    let frameSize = payload.count + 4
                    if connection !== c {
                        guard !outgoing, SessionRules.validInvite(packet),
                              let id = packet.peer, id != identity,
                              let sid = packet.session else { throw WireError.invalidState }
                        if busy {
                            guard SessionRules.yieldOutgoing(local: identity, expectedPeer: remoteID,
                                                             incoming: id, connecting: phase == .connecting)
                            else { throw WireError.invalidState }
                            clear("Resolving simultaneous invitations")
                        }
                        connection = c; connectionTask = incomingTasks[ObjectIdentifier(c)]
                        observe(c)
                        host = false; remoteID = id; sessionID = sid
                        remoteName = packet.name ?? "Peer"
                        incoming = remoteName; phase = .invited; status = "Invitation received"
                        armTimeout()
                        log("Incoming invitation from \(remoteName)")
                    } else {
                        if receivedWindow.duration(to: .now) >= .seconds(1) {
                            receivedWindow = .now; receivedCount = 0
                        }
                        receivedCount += 1
                        guard receivedCount <= 60 else { throw WireError.invalidState }
                        try handle(packet)
                    }
                    log("RX \(packet.kind.rawValue) · \(frameSize) B framed")
                    if connection !== c { return }
                }
                if connection !== c && outgoing { return }
                if batch.ended { break }
            }
        } catch {
            if !Task.isCancelled { log("Connection ended: \(error)") }
        }
        if connection === c { clear("Disconnected") }
    }

    func accept() {
        guard phase == .invited else { return }
        handshakeTimeout?.cancel(); handshakeTimeout = nil
        incoming = nil; phase = .playing; board = Board(); status = "Playing"
        send(Packet(kind: .accept, peer: identity, name: name, session: sessionID))
    }

    func decline() {
        guard phase == .invited else { return }
        sendThenClose(Packet(kind: .decline, session: sessionID), reason: "Declined")
    }

    private func handle(_ p: Packet) throws {
        guard p.session == sessionID else { throw WireError.invalidState }
        switch p.kind {
        case .accept:
            guard host, phase == .connecting, p.peer == remoteID,
                  let name = p.name, !name.isEmpty, name.utf8.count <= 128 else { throw WireError.invalidState }
            remoteName = name
            handshakeTimeout?.cancel(); handshakeTimeout = nil
            phase = .playing; board = Board(); status = "Playing"
        case .decline:
            guard host, phase == .connecting else { throw WireError.invalidState }
            clear("Invitation declined")
        case .move:
            guard host, phase == .playing, let index = p.index, let rev = p.revision,
                  var b = board else { throw WireError.invalidState }
            try b.move(index, player: 2, expected: rev)
            board = b; send(Packet(kind: .snapshot, session: sessionID, board: b))
        case .snapshot:
            guard !host, phase == .playing, let b = p.board, let previous = board else { throw WireError.invalidState }
            let valid: Bool
            if let pendingMove { valid = pendingMove.matches(b, previous: previous) }
            else {
                valid = (previous.turn == 1 && b.isValidSuccessor(of: previous)) ||
                    (b == Board() && previous.finished && rematchRequested && remoteRematch)
            }
            guard valid else { throw WireError.invalidState }
            board = b; pendingMove = nil; moveTimeout?.cancel(); moveTimeout = nil
            if b.revision == 0 { rematchRequested = false; remoteRematch = false }
        case .rematch:
            guard phase == .playing, board?.finished == true else { throw WireError.invalidState }
            remoteRematch = true
            if host && rematchRequested { resetBoard() }
        case .ping:
            guard phase == .playing, let nonce = p.nonce, nonce.utf8.count <= 64 else { throw WireError.invalidState }
            send(Packet(kind: .pong, session: sessionID, nonce: nonce))
        case .pong:
            guard phase == .playing, let nonce = p.nonce, nonce.utf8.count <= 64 else { throw WireError.invalidState }
            if let date = pings.removeValue(forKey: nonce) {
                let elapsed = date.duration(to: .now).components
                rtt = Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
            }
        case .leave: clear("Peer left")
        case .invite: throw WireError.invalidState
        }
    }

    func move(_ index: Int) {
        guard phase == .playing, pendingMove == nil, var b = board, b.turn == (host ? 1 : 2), !b.finished else { return }
        if host {
            do {
                try b.move(index, player: 1, expected: b.revision)
                board = b; send(Packet(kind: .snapshot, session: sessionID, board: b))
            } catch { log("Move rejected") }
        } else {
            guard b.cells.indices.contains(index), b.cells[index] == 0 else { return }
            let pending = PendingMove(index: index, revision: b.revision)
            pendingMove = pending
            send(Packet(kind: .move, session: sessionID, index: index, revision: b.revision))
            moveTimeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(10)) } catch { return }
                guard let self, self.pendingMove == pending else { return }
                self.clear("Move acknowledgement timed out")
            }
        }
    }

    func rematch() {
        guard phase == .playing, board?.finished == true, !rematchRequested else { return }
        rematchRequested = true
        send(Packet(kind: .rematch, session: sessionID))
        if host && remoteRematch { resetBoard() }
    }

    private func resetBoard() {
        board = Board(); rematchRequested = false; remoteRematch = false
        send(Packet(kind: .snapshot, session: sessionID, board: Board()))
    }

    func ping() {
        guard phase == .playing else { return }
        pings = pings.filter { $0.value.duration(to: .now) < .seconds(10) }
        guard pings.count < 16 else { return }
        let nonce = UUID().uuidString
        pings[nonce] = .now
        send(Packet(kind: .ping, session: sessionID, nonce: nonce))
    }

    // One writer owns the bounded queue for the current connection.
    private func send(_ packet: Packet) {
        guard let c = connection else { return }
        do {
            let data = try JSONEncoder().encode(packet)
            guard data.count <= LengthPrefixedDecoder.maximum else { throw WireError.oversized }
            guard queue.count < 32 else { clear("Outgoing queue limit reached"); return }
            queue.append((data, packet.kind))
            guard writer == nil else { return }
            writer = Task { [weak self] in
                guard let self else { return }
                while !Task.isCancelled, self.connection === c, !self.queue.isEmpty {
                    let (data, kind) = self.queue.removeFirst()
                    do {
                        try await TCPFramedStream.send(data, on: c, final: kind == .leave || kind == .decline)
                        guard self.connection === c, !Task.isCancelled else { return }
                        self.log("TX \(kind.rawValue) · \(data.count + 4) B framed")
                        self.updatePath(c)
                        if self.phase == .closing && (kind == .leave || kind == .decline) {
                            self.clear(self.closeReason); return
                        }
                    } catch {
                        if self.connection === c { self.clear("Send failed: \(error)") }
                        return
                    }
                }
                if self.connection === c { self.writer = nil }
            }
        } catch { clear("Encoding failed: \(error)") }
    }

    private var closeReason = ""
    private func sendThenClose(_ packet: Packet, reason: String) {
        guard let c = connection else { clear(reason); return }
        phase = .closing; closeReason = reason
        send(packet)
        closeTimeout?.cancel()
        closeTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if self?.connection === c { self?.clear(reason) }
        }
    }

    func leave() {
        guard phase != .closing else { return }
        if connection != nil { sendThenClose(Packet(kind: .leave, session: sessionID), reason: "Left session") }
        else { clear("Left session") }
    }

    private func updatePath(_ c: NetworkConnection<TCP>) {
        guard connection === c else { return }
        endpoints = "\(String(describing: c.localEndpoint)) → \(String(describing: c.remoteEndpoint))"
        if let p = c.currentPath {
            let used = [NWInterface.InterfaceType.wifi, .cellular, .wiredEthernet, .loopback, .other]
                .filter { p.usesInterfaceType($0) }.map { String(describing: $0) }.joined(separator: ", ")
            path = "\(p.status) · used: \(used) · available: \(p.availableInterfaces.map { $0.name }.joined(separator: ", ")) · expensive \(p.isExpensive) · constrained \(p.isConstrained)"
        }
    }

    private func clear(_ reason: String) {
        handshakeTimeout?.cancel(); handshakeTimeout = nil
        moveTimeout?.cancel(); moveTimeout = nil
        closeTimeout?.cancel(); closeTimeout = nil
        connectionTask?.cancel(); connectionTask = nil
        writer?.cancel(); writer = nil; queue.removeAll()
        connection = nil; sessionID = nil; remoteID = nil; phase = .idle
        incoming = nil; board = nil; host = false; remoteName = ""
        rematchRequested = false; remoteRematch = false; pendingMove = nil; rtt = nil; pings = [:]
        receivedWindow = .now; receivedCount = 0
        endpoints = "—"; path = "No connection"; status = reason
        log(reason)
    }
}
