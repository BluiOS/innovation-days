import Foundation
import Network

private actor ChunkObservation {
    private var sizes: [Int] = []
    func record(_ size: Int) { sizes.append(size) }
    func snapshot() -> [Int] { sizes }
}

enum LabExamples {
    enum Failure: Error { case timeout, unexpectedReply }

    static func framing() throws -> String {
        let first = try Frame.encode(Packet(kind: .ping, nonce: "one"))
        let second = try Frame.encode(Packet(kind: .pong, nonce: "one"))
        var decoder = FrameDecoder()
        let stream = first + second
        let partial = try decoder.append(Data(stream.prefix(3)))
        let messages = try decoder.append(Data(stream.dropFirst(3)))
        try decoder.finish()
        return "First 3 bytes: \(partial.count) frames. Remaining bytes: \(messages.map { $0.kind.rawValue })."
    }

    static func tcp() async throws -> String {
        let listener = try NetworkListener(using: .parameters { TCP() })
        let observation = ChunkObservation()
        return try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                try await listener.run { connection in
                    var bytes = Data()
                    while bytes.count < 9 {
                        let chunk = try await connection.receive(atMost: 9 - bytes.count).content
                        guard !chunk.isEmpty else { throw Failure.unexpectedReply }
                        await observation.record(chunk.count)
                        bytes.append(chunk)
                    }
                    try await connection.send(bytes)
                }
                return ""
            }
            group.addTask {
                let port = try await assignedPort(listener)
                try await withNetworkConnection(to: .hostPort(host: "127.0.0.1", port: port), using: { TCP() }) { connection in
                    let payload = Data("hello TCP".utf8)
                    try await connection.send(Data(payload.prefix(3)))
                    try await connection.send(Data(payload.dropFirst(3)))
                    var reply = Data()
                    while reply.count < payload.count {
                        let chunk = try await connection.receive(atMost: payload.count - reply.count).content
                        guard !chunk.isEmpty else { throw Failure.unexpectedReply }
                        reply.append(chunk)
                    }
                    guard reply == payload else { throw Failure.unexpectedReply }
                }
                return "TCP sent in 3 + 6 byte writes, received chunks \(await observation.snapshot()), echoed 9 bytes."
            }
            group.addTask { try await Task.sleep(for: .seconds(10)); throw Failure.timeout }
            defer { group.cancelAll() }
            while let result = try await group.next() {
                if !result.isEmpty { return result }
            }
            throw Failure.unexpectedReply
        }
    }

    static func udp() async throws -> String {
        let listener = try NetworkListener(using: .parameters { UDP() })
        return try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                try await listener.run { connection in
                    for _ in 0..<2 {
                        let input = try await connection.receive()
                        try await connection.send(input.content)
                    }
                }
                return ""
            }
            group.addTask {
                let port = try await assignedPort(listener)
                try await withNetworkConnection(to: .hostPort(host: "127.0.0.1", port: port), using: { UDP() }) { connection in
                    let payloads = [Data("one".utf8), Data("two longer".utf8)]
                    for payload in payloads { try await connection.send(payload) }
                    for payload in payloads {
                        let reply = try await connection.receive().content
                        guard reply == payload else { throw Failure.unexpectedReply }
                    }
                }
                return "UDP echoed two separate datagrams of 3 and 10 bytes."
            }
            group.addTask { try await Task.sleep(for: .seconds(10)); throw Failure.timeout }
            defer { group.cancelAll() }
            while let result = try await group.next() {
                if !result.isEmpty { return result }
            }
            throw Failure.unexpectedReply
        }
    }

    static func path() async throws -> String {
        let monitor = NWPathMonitor()
        let updates = AsyncStream<String> { continuation in
            monitor.pathUpdateHandler = { path in
                let used = [NWInterface.InterfaceType.wifi, .cellular, .wiredEthernet, .loopback, .other]
                    .filter { path.usesInterfaceType($0) }.map { String(describing: $0) }
                continuation.yield("\(path.status), used types: \(used), available: \(path.availableInterfaces.map { $0.name }), expensive: \(path.isExpensive), constrained: \(path.isConstrained)")
                continuation.finish()
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "NetworkLab.path"))
        }
        defer { monitor.cancel() }
        return try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask {
                for await update in updates { return update }
                throw Failure.unexpectedReply
            }
            group.addTask { try await Task.sleep(for: .seconds(5)); throw Failure.timeout }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw Failure.unexpectedReply }
            return result
        }
    }

    private static func assignedPort<T: NetworkProtocolOptions>(_ listener: NetworkListener<T>) async throws -> NWEndpoint.Port {
        while true {
            try Task.checkCancellation()
            if let port = listener.port, port.rawValue != 0 { return port }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
