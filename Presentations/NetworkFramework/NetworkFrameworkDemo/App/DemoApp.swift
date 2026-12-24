import SwiftUI

@main struct NetworkFrameworkDemoApp: App {
    @StateObject private var session = Session()
    var body: some Scene {
        WindowGroup {
            TabView {
                GameView(session: session)
                    .tabItem { Label("Peers & Game", systemImage: "square.grid.3x3") }
                LabView()
                    .tabItem { Label("Network Lab", systemImage: "network") }
                InspectorView(session: session)
                    .tabItem { Label("Inspector", systemImage: "waveform.path") }
            }
            .onAppear { session.start() }
        }
    }
}

struct GameView: View {
    @ObservedObject var session: Session
    var body: some View {
        NavigationStack {
            List {
                Section("Local device") {
                    Text(session.name)
                    Text("Plaintext LAN demo · peers are unauthenticated")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(session.status).foregroundStyle(.secondary)
                    LabeledContent("Browser", value: session.browserState.rawValue)
                    LabeledContent("Listener", value: session.listenerState.rawValue)
                    Button("Restart discovery") { session.retry() }.disabled(session.busy)
                }
                if let incoming = session.incoming {
                    Section("Invitation") {
                        Text("\(incoming) wants to play")
                        Button("Accept") { session.accept() }
                        Button("Decline", role: .destructive) { session.decline() }
                    }
                }
                if let board = session.board {
                    Section("Game with \(session.remoteName)") {
                        Text(session.host ? "You are X" : "You are O").foregroundStyle(.secondary)
                        Text(board.winner.map { $0 == 0 ? "Draw" : "Player \($0) wins" } ?? "Player \(board.turn)'s turn")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                            ForEach(0..<9) { index in
                                Button { session.move(index) } label: {
                                    Text(board.cells[index] == 1 ? "X" : board.cells[index] == 2 ? "O" : "·")
                                        .font(.largeTitle).frame(maxWidth: .infinity, minHeight: 64)
                                }.buttonStyle(.bordered)
                                .disabled(board.finished || board.cells[index] != 0 ||
                                          board.turn != (session.host ? 1 : 2) || session.pendingMove != nil)
                            }
                        }
                        if board.finished {
                            Button(session.rematchRequested ? "Rematch requested" : "Request rematch") { session.rematch() }
                                .disabled(session.rematchRequested)
                            if session.remoteRematch { Text("Peer requested a rematch") }
                        }
                    }
                }
                if session.busy {
                    Button("Leave session", role: .destructive) { session.leave() }
                }
                Section("Discovered peers") {
                    if session.peers.isEmpty { Text("Waiting for nearby peers…").foregroundStyle(.secondary) }
                    ForEach(session.peers) { peer in
                        Button("Invite \(peer.name)") { session.invite(peer) }.disabled(session.busy)
                    }
                }
            }.navigationTitle("Network Tic-Tac-Toe")
        }
    }
}

struct InspectorView: View {
    @ObservedObject var session: Session
    var body: some View {
        NavigationStack {
            List {
                Section("Transport") {
                    LabeledContent("Session", value: session.phase.rawValue)
                    LabeledContent("Browser", value: session.browserState.rawValue)
                    LabeledContent("Listener", value: session.listenerState.rawValue)
                    LabeledContent("Registration", value: session.registration)
                    LabeledContent("State", value: session.status)
                    Text(session.endpoints).font(.caption.monospaced())
                    Text(session.path).font(.caption.monospaced())
                    LabeledContent("App RTT", value: session.rtt.map { String(format: "%.1f ms", $0) } ?? "—")
                    Button("Measure RTT") { session.ping() }.disabled(session.board == nil)
                }
                Section("Discovered endpoints") {
                    ForEach(session.peers) { peer in
                        VStack(alignment: .leading) {
                            Text(peer.name)
                            Text(String(describing: peer.endpoint.nwEndpoint)).font(.caption.monospaced())
                        }
                    }
                }
                Section("Events · newest first") {
                    ForEach(session.traces.reversed()) { trace in
                        VStack(alignment: .leading) {
                            Text(trace.date.formatted(date: .omitted, time: .standard)).font(.caption)
                            Text(trace.text).font(.caption.monospaced()).textSelection(.enabled)
                        }
                    }
                }
            }.navigationTitle("Network Inspector")
        }
    }
}

struct LabView: View {
    @State private var output = "Choose an example to run on loopback."
    @State private var running = false
    @State private var task: Task<Void, Never>?
    var body: some View {
        NavigationStack {
            List {
                Section("Examples") {
                    Button("TCP fragmented writes") { run { try await LabExamples.tcp() } }
                    Button("UDP datagram boundaries") { run { try await LabExamples.udp() } }
                    Button("Frame decoding") { run { try LabExamples.framing() } }
                    Button("Network path") { run { try await LabExamples.path() } }
                }.disabled(running)
                Section("Result") {
                    Text(output).textSelection(.enabled)
                    if running { Button("Cancel") { task?.cancel() } }
                }
            }.navigationTitle("Network Lab")
            .onDisappear { task?.cancel() }
        }
    }
    private func run(_ example: @escaping @Sendable () async throws -> String) {
        running = true
        output = "Running…"
        task = Task {
            defer { running = false; task = nil }
            do { output = try await example() }
            catch { output = "Example ended: \(error)" }
        }
    }
}
