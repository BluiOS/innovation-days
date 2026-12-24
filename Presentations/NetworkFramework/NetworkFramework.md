# Apple Network Framework: From Networking Fundamentals to Peer-to-Peer Communication

**Engineering deep dive · Swift · iOS 26+ · December 2026**

Two iPhones running the same app on Wi-Fi can discover each other, connect, exchange commands and maintain shared state without internet access. This scenario exposes networking responsibilities normally hidden by HTTP clients and multiplayer SDKs. We will follow a message through discovery, transport, framing, validation and application processing, using Bonjour Tic-Tac-Toe as a practical example.

## Core reading path (60 minutes)

| Part | Subject | Time |
|---|---|---:|
| I | Networking fundamentals | 10 min |
| II | Network framework architecture | 8 min |
| III | Bonjour and service discovery | 8 min |
| IV | Connections, framing and sessions | 10 min |
| V | Security and production behavior | 7 min |
| VI | Technology selection | 5 min |
| VII | Live demonstration | 12 min |

The appendices are optional reference material. Modern API declarations were checked against the iPhoneOS 27.2 SDK. Deployment begins at iOS 26.

## Part I — Networking Fundamentals

### Layers and encapsulation

The TCP/IP model separates concerns. Each layer consumes a service from below and offers a service above.

```mermaid
flowchart TB
    A[Application: HTTP, DNS, XO messages] --> B[Transport: TCP or UDP]
    B --> C[Internet: IPv4 or IPv6]
    C --> D[Link: Wi-Fi or Ethernet]
    D --> E[Radio or cable]
```

| Layer | Responsibility | Unit |
|---|---|---|
| Application | Message meaning and serialization | Message |
| Transport | Process-to-process communication | TCP segment / UDP datagram |
| Internet | Host addressing and routing | IP packet |
| Link | Delivery over a network segment | Frame |

Alice serializes a game move. TCP accepts bytes, assigns sequence numbers and constructs segments. IP adds source and destination addresses. Wi-Fi transmits link-layer frames. A router may replace the link header at each hop. Bob's stack reconstructs the TCP stream and supplies bytes to the application, which decodes and validates the move. Packet boundaries and the number of transmissions are independent of application send calls.

### Addresses, ports, endpoints and sockets

IPv4 addresses contain 32 bits and IPv6 addresses contain 128 bits. A device can have multiple interfaces and addresses, which may change over time. IPv6 link-local addresses (`fe80::/10`) also require interface scope. An address is a routing destination and a poor persistent peer identity.

Ports are 16-bit numbers distinguishing transport endpoints. TCP port 443 and UDP port 443 belong to distinct namespaces. A listener binds to a port, often an OS-assigned ephemeral port for peer services. The transport protocol and local/remote IP/port tuples identify an individual flow. Many clients can share a listening port while each accepted connection carries a separate conversation.

A socket is an operating-system communication endpoint with configuration, buffers and a lifecycle. BSD sockets expose descriptors and operations such as `bind`, `listen`, `accept` and `connect`. Network framework integrates these concerns with name resolution, protocol configuration and path selection. An `NWEndpoint` can represent a host and port or a Bonjour service, enabling connection by name while the system handles address selection and interface scope.

### Client-server and peer-to-peer

```mermaid
flowchart LR
    subgraph Client-server
      C1[Client A] <--> S[Server]
      C2[Client B] <--> S
    end
    subgraph Peer-to-peer
      P1[Peer A] <--> P2[Peer B]
      P2 <--> P3[Peer C]
      P3 <--> P1
    end
```

A server often owns authoritative state. A peer can both listen and initiate connections. Peer-to-peer describes topology while client/server describe roles on an individual connection. A transferable server role is compatible with a peer application. A full mesh with N peers requires N(N−1)/2 connections. Two players need only one bidirectional connection. Local Wi-Fi access still requires a usable IP path between devices, which guest isolation and firewalls may prevent.

### TCP and UDP

TCP establishes a connection through an exchange of SYN and ACK flags. The two sides negotiate sequence spaces and maintain independent byte streams in each direction. The receiver acknowledges progress, and the sender retransmits lost data. Out-of-order bytes wait for missing ranges. Flow control protects receiver capacity, while congestion control adjusts transmission according to inferred network capacity.

```mermaid
sequenceDiagram
    participant C as Client
    participant S as Server
    C->>S: SYN (sequence x)
    S->>C: SYN + ACK (sequence y, ack x+1)
    C->>S: ACK (y+1)
    C->>S: Bytes in sequence space
    S-->>C: ACK (next expected byte)
    S->>C: Independent reverse stream
```

UDP sends independent datagrams with source and destination ports. It provides best-effort delivery without built-in connection establishment, retransmission, ordering or congestion control. Datagram boundaries are preserved when delivery succeeds. Large datagrams can exceed the path MTU and encounter fragmentation or loss.

| Property | TCP | UDP |
|---|---|---|
| Transport state | Connection | Connectionless |
| Delivery | Reliable ordered stream while connection succeeds | Best-effort datagrams |
| Boundaries | Application-defined | Transport-defined |
| Retransmission | Built in | Upper protocol responsibility |
| Congestion control | Built in | Upper protocol responsibility |
| Use | Commands, transactional messages, files | Time-sensitive samples, DNS, QUIC substrate |

TCP reliability is bounded by the lifetime of the connection. Following failure, the sender may be uncertain whether its last command was executed. UDP can be appropriate when retransmission would deliver stale data. See [RFC 9293](https://www.rfc-editor.org/rfc/rfc9293), [RFC 5681](https://www.rfc-editor.org/rfc/rfc5681) and [RFC 768](https://www.rfc-editor.org/rfc/rfc768).

### Latency, throughput and serialization

Latency measures elapsed time. RTT measures an outbound operation and response on one clock. Throughput measures delivered bytes per unit time. Bandwidth is path capacity. A 100 Mbps path with a 100 ms RTT can contain about 1.25 MB in flight. Filling it requires sufficient transport windows. TCP loss can delay later bytes behind a missing range, called head-of-line blocking.

Serialization converts in-memory data to an agreed wire format. JSON is readable and interoperable. Binary encodings trade readability for compactness and schema discipline. `Codable` transforms values, while a communication protocol also specifies boundaries, versions, state transitions and authorization. A move command such as `{ "cell": 4, "revision": 7 }` requires both decoding and validation against session state.

## Part II — Network Framework Architecture

Apple introduced Network framework at WWDC18. `URLSession` is designed for HTTP workflows, including redirects, caching, proxy behavior and background transfers. Network framework exposes transport stacks, connections, listeners and discovery for applications implementing their own communication protocols. BSD sockets expose lower-level operations and require more manual integration.

| Responsibility | Modern API (iOS 26+) | Earlier API |
|---|---|---|
| Connection | `NetworkConnection<P>` | `NWConnection` |
| Listener | `NetworkListener<P>` | `NWListener` |
| Discovery | `NetworkBrowser<Provider>` | `NWBrowser` |
| Configuration | Protocol stack builders, `NWParametersBuilder` | `NWParameters`, `NWProtocolOptions` |
| Endpoint | `NWEndpoint`, `Connectable` | `NWEndpoint` |
| Framing | `TLV`, `Coder`, `Framer<T>` | `NWProtocolFramer` |
| Path/errors | `NWPath`, `NWPathMonitor`, `NWError` | Same |

The modern generic family is available on Apple OS 26 releases. `NWConnection`, `NWListener` and `NWPathMonitor` date to iOS 12. `NWBrowser` and `NWProtocolFramer` date to iOS 13. The earlier APIs remain supported according to their symbol availability and deprecation annotations. Modern code can still use `NWPathMonitor`.

The generic parameter P determines available send and receive operations. A stream receives counted bytes, UDP receives individual datagrams and TLV receives framed messages. Builders express the protocol stack declaratively.

```mermaid
flowchart LR
    A[App serialization] --> B[TCP] --> C[IP]
    D[App messages] --> E[TLV] --> F[TLS] --> G[TCP] --> H[IP]
    I[App streams] --> J[QUIC with TLS handshake] --> K[UDP] --> L[IP]
```

Parameters can also constrain interfaces or allow expensive paths and peer-to-peer Wi-Fi. Each constraint may reduce available connection candidates.

```swift
import Foundation
import Network

func exchange(with endpoint: NWEndpoint) async throws {
    try await withNetworkConnection(to: endpoint, using: { TCP() }) { connection in
        try await connection.send(Data("hello".utf8))
        let chunk = try await connection.receive(atLeast: 1, atMost: 4096)
        print(chunk.content.count)
    }
}
```

This receives an arbitrary stream chunk. A real request/response protocol defines where a complete response ends. Scoped `withNetworkConnection` establishes the connection for its asynchronous body. Avoid passing it to detached work that outlives that body.

```swift
func echoOneChunk() async throws {
    let listener = try NetworkListener { TCP() }
    try await listener.run { connection in
        let input = try await connection.receive(atLeast: 1, atMost: 4096)
        try await connection.send(input.content, endOfStream: true)
    }
}
```

The listener's `run` manages accepted flows using child tasks. Handle individual client failures within their handler if the listener should survive. Browsing and listening tasks require explicit ownership and cancellation. Async operations integrate errors into Swift control flow. Cancellation remains cooperative for application code.

```mermaid
stateDiagram-v2
    [*] --> setup
    setup --> preparing
    preparing --> waiting
    waiting --> preparing
    preparing --> ready
    preparing --> failed
    ready --> failed
    waiting --> cancelled
    ready --> cancelled
```

This is a conceptual view of common transitions. `NetworkChannel.State` and `NWConnection.State` expose setup, preparing, waiting, ready, failed and cancelled. Waiting can be recoverable. `NWError` represents families including POSIX, DNS and TLS errors. Log the domain and reason. Transport readiness precedes application admission, and listener readiness precedes independently observable Bonjour registration.

Sources: [Network](https://developer.apple.com/documentation/network), [TN3151: Choosing the right networking API](https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api), [Use structured concurrency with Network framework, WWDC25](https://developer.apple.com/videos/play/wwdc2025/250/).

## Part III — Bonjour and Service Discovery

DNS is a distributed namespace associating names with resource records. Traditional resolvers query configured servers. Multicast DNS (mDNS) uses DNS-format queries over UDP 5353 at `224.0.0.251` (IPv4) and `ff02::fb` (IPv6), normally scoped to the local link. Devices can claim and resolve `.local.` names independently of a configured DNS server.

DNS-Based Service Discovery (DNS-SD) specifies resource records for enumerating and resolving services. It can operate with mDNS or configured unicast DNS. Bonjour is Apple's zero-configuration networking technology, comprising mDNS, DNS-SD and link-local addressing.

| Record | Purpose | Example |
|---|---|---|
| PTR | Maps service type to instance | `_nw-xo._tcp.local.` → `Alice._nw-xo._tcp.local.` |
| SRV | Target host, port, priority, weight | `alice.local.:53001` |
| TXT | Small application metadata | `id=…`, `v=1` |
| A | Target IPv4 address | `192.168.1.20` |
| AAAA | Target IPv6 address | `fe80::1234` |

`_nw-xo._tcp` identifies an application service using TCP. Instance names identify services within a type and domain. TXT records can carry a temporary peer ID, display name and protocol version. Their contents are visible to other browsing applications and remain untrusted input.

```mermaid
sequenceDiagram
    participant A as Alice listener
    participant D as mDNS / DNS-SD
    participant B as Bob browser
    participant C as Bob connection
    A->>D: Advertise service and records
    B->>D: Browse _nw-xo._tcp.local.
    D-->>B: Instance and metadata
    B->>C: Select service endpoint
    C->>D: Resolve service target and addresses
    D-->>C: SRV and A/AAAA
    C->>A: Establish TCP connection
    C->>A: Invitation
    A-->>C: Acceptance
    C<<->>A: Application messages
```

Passing the discovered service endpoint directly to the connection API allows Network framework to resolve it and select suitable address candidates. Manual address resolution is unnecessary here.

```swift
func advertise() async throws {
    let listener = try NetworkListener(for: .bonjour(
        name: "XO Demo", type: "_nw-xo._tcp"
    )) { TCP() }
    try await listener.run { connection in
        let chunk = try await connection.receive(atLeast: 1, atMost: 4096)
        try await connection.send(chunk.content)
    }
}

func browse() async throws {
    let browser = NetworkBrowser(for: .bonjour("_nw-xo._tcp", includeTxtRecord: true))
    try await browser.run { endpoints in
        for endpoint in endpoints {
            print(endpoint.name, endpoint.nwEndpoint, endpoint.txtRecord)
        }
    }
}
```

The browser returns changing snapshots. Reconcile current endpoints, filter self-discovery and deduplicate logical peer identities. Bonjour may rename a service to resolve a conflict. An independent temporary UUID helps correlate display names and connections. Graceful departures can send goodbye records with zero TTL. Abrupt departures may take time to disappear as caches expire. A disappearing service and a failed session are independent events.

Bonjour discovers service endpoints on its discovery domain. NAT traversal, peer authentication, transport establishment and application sessions require their own mechanisms. Guest Wi-Fi isolation and multicast filtering can prevent discovery.

### Local network privacy

Declare the specific services and explain local access in Info.plist.

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>Discover nearby XO players and exchange game messages.</string>
<key>NSBonjourServices</key>
<array>
    <string>_nw-xo._tcp</string>
</array>
```

Bonjour registration, browsing and resolution require local network access. The first qualifying operation can trigger the system alert. Operations may wait or fail during the permission decision. Expose listener/browser errors and give users a retry or access to the relevant Settings screen. An empty list cannot distinguish a denied permission from an empty network. Test privacy behavior on physical hardware. Declared Bonjour services normally need no multicast entitlement. Arbitrary multicast and broadcast on iOS generally require `com.apple.developer.networking.multicast`.

Sources: [RFC 6762 (mDNS)](https://www.rfc-editor.org/rfc/rfc6762), [RFC 6763 (DNS-SD)](https://www.rfc-editor.org/rfc/rfc6763), [TN3179: Understanding local network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy).

## Part IV — Connections and Data Exchange

### Transport, invitation and session

An outbound connection and an accepted connection expose bidirectional exchange. A TCP listener continues accepting others while individual connections manage their own lifetime. Once connected, application-level identity, invitation, acceptance and shared-state initialization determine whether the peers can interact.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Connecting: outbound invitation
    Idle --> Invited: inbound invitation
    Connecting --> Playing: acceptance
    Invited --> Playing: accept
    Invited --> Idle: decline
    Connecting --> Idle: failure or timeout
    Playing --> Playing: move or rematch
    Playing --> Idle: leave, failure or disconnect
```

A valid message in the wrong phase is a protocol error. Simultaneous invitations create duplicate TCP connections. Both participants need the same deterministic rule: if Alice's UUID sorts before Bob's, Alice keeps her outgoing connection while Bob keeps his incoming connection. Close the other candidate and associate its cleanup with that candidate so a late cancellation cannot reset the winning session.

### Why TCP needs framing

TCP transports ordered bytes. Two sends can be combined or fragmented during reception. Boundaries depend on buffering, scheduling, recovery and the consumer's receive requests.

```text
Sender writes:   [ABC] [DEFG] [HI]
TCP stream:       A B C D E F G H I
Receiver reads:  [A B] [C D E F] [G H I]
```

A UTF-8 character may be split between receives, and ordinary `JSONDecoder` expects a complete JSON value rather than concatenated or partial values. Frame raw bytes before decoding.

### Length-prefix framing

A frame can use a four-byte unsigned big-endian byte count followed by that exact number of JSON bytes.

```text
00 00 00 07 | 7B 22 61 22 3A 31 7D
length = 7  | {"a":1}

Stream:    [header 1][body 1][header 2][body 2]
Receive A: [first 2 bytes]
Receive B:   [rest header 1][part body 1]
Receive C:                    [rest body 1][frame 2]
```

The parser waits for four header bytes, validates the announced length against a strict maximum, accumulates the complete body and extracts it. Continue until no full frames remain. EOF with buffered bytes is truncation. EOF at a frame boundary is a clean transport end. Oversized messages, invalid JSON and unexpected versions require defined error handling. Limit buffering as well as individual frames.

```swift
func makeFrame(_ payload: Data) throws -> Data {
    enum FrameError: Error { case invalidLength }
    guard (1...65_536).contains(payload.count) else {
        throw FrameError.invalidLength
    }
    var length = UInt32(payload.count).bigEndian
    var result = withUnsafeBytes(of: &length) { Data($0) }
    result.append(payload)
    return result
}
```

The sample uses an incremental decoder fed by bounded stream chunks. Another implementation can use `receive(exactly: 4)`, validate the header and read the exact body size, accounting for early EOF.

| Strategy | Trade-off |
|---|---|
| Fixed-size | Simple, inefficient for varied content |
| Delimiter | Requires escaping and bounded scanning |
| Length prefix | Efficient for binary data, explicit bounds essential |
| TLV | Includes type metadata; both sides agree on field widths |
| WebSocket | Standard message protocol with handshake overhead |

The iOS 26 `TLV` builder provides built-in type-length-value framing. `Coder` encapsulates serialization and framing for `Codable` values. Network framework also supports custom framers through `NWProtocolFramer` and the modern `Framer<T>` builder. Choose a wire format that meets interoperability, size limits and diagnostic needs.

```swift
func typedExchange(to endpoint: NWEndpoint) async throws {
    try await withNetworkConnection(to: endpoint, using: {
        TLV(type: UInt8.self, length: UInt16.self) { TCP() }
    }) { connection in
        try await connection.send(Data("hello".utf8), type: 1)
        let reply = try await connection.receive()
        print(reply.content, reply.metadata.type)
    }
}
```

Sources: [TLV](https://developer.apple.com/documentation/network/tlv), [Coder](https://developer.apple.com/documentation/network/coder), [NWProtocolFramer](https://developer.apple.com/documentation/network/nwprotocolframer).

### Application protocol and synchronized state

A versioned envelope includes a message kind, session identity and relevant payload. Token fields correlate ping/pong, and a state revision expresses authoritative progress. TCP already handles transport sequence numbers.

```mermaid
sequenceDiagram
    participant H as Host
    participant G as Guest
    H->>G: Invitation / identity and version
    G-->>H: Acceptance
    Note over H,G: Initialize board revision 0
    H->>G: Authoritative update revision 1
    G->>H: Move command, expected revision 1
    H->>H: Validate turn, revision, cell
    H-->>G: Authoritative update revision 2
```

The host validates commands and advances state. The guest verifies incoming snapshots against the preceding state. Session admission, sender roles, revision, index bounds and expected turns are checked before mutation. Rematch requires agreement and a reset. If a connection breaks, the simple game abandons the session. A persistent collaborative system would need resumable identities, command deduplication and durable outcomes.

### Delivery and backpressure

```mermaid
sequenceDiagram
    participant S as Sender app
    participant N as Local stack
    participant T as Remote stack
    participant R as Remote app
    S->>N: await send(frame)
    N-->>S: Processed locally
    N->>T: TCP bytes
    T-->>N: TCP acknowledgment
    T->>R: Stream contents
    R->>R: Decode and apply
    R-->>S: Application acknowledgment / snapshot
```

Send completion reflects local processing. TCP acknowledgement reports transport progress. Successful remote application processing is established by an application response. One receive loop owns the stream and a serialized writer preserves frame order. Actor isolation does not guarantee atomicity across suspension points because actors are reentrant. Commit transitions before awaiting or serialize events.

Send suspension helps manage backpressure, while spawning unlimited send tasks bypasses it. Bound queues, incoming connections and handshake durations. Graceful shutdown sends a termination message and closes after local processing. A peer acknowledgement is needed to confirm that message was processed. TCP `endOfStream: true` requests an outgoing half-close. Unexpected EOF, errors and cancellation must release session resources and allow a fresh connection.

## Part V — Security, Diagnostics, and Production Considerations

### Trust and TLS

Local network membership grants proximity. Plaintext TCP exposes data to observers and cannot authenticate peers. A UUID or advertised name can be impersonated. The XO demo uses plaintext TCP for educational simplicity and lacks confidentiality and cryptographic peer authentication. Invitations provide consent to join a session.

TLS provides confidentiality, integrity and authentication when certificate trust is established. Public servers typically use a trusted CA and validated hostname. Nearby peers need a suitable trust model, such as a private CA or securely paired public key. Configure a TLS listener with a local identity, and use client authentication or an application pairing protocol when required. Never accept arbitrary certificates with a permissive verification callback. ALPN negotiates the application protocol where applicable.

```swift
func secureExchange(to endpoint: NWEndpoint) async throws {
    // Use an endpoint with an appropriate trusted server identity.
    try await withNetworkConnection(to: endpoint, using: {
        TLS { TCP() }
    }) { connection in
        // Read a protocol greeting from the server, if it sends one.
        _ = try await connection.receive(atMost: 4096)
    }
}
```

Keep TXT data minimal. Validate message sizes, types, versions, session IDs, identities, names and payload semantics. Treat malformed input as a protocol failure. See [RFC 8446](https://www.rfc-editor.org/rfc/rfc8446).

### Network paths and diagnostics

`NWPathMonitor` observes system path status. Connections expose path and viability updates specific to their flows. Expensive and constrained paths reflect policy such as cellular cost and Low Data Mode. A satisfied path can still fail endpoint resolution, authentication or establishment. A monitor informs UI and transfer policy. Initiate the desired operation to determine its actual outcome.

```swift
let monitor = NWPathMonitor()
monitor.pathUpdateHandler = { path in
    print(path.status, path.usesInterfaceType(.wifi),
          path.isExpensive, path.isConstrained)
}
monitor.start(queue: DispatchQueue(label: "network.path.monitor"))
// Retain the monitor for its lifetime, then call cancel().
```

| Diagnostic | Interpretation |
|---|---|
| Listener and browser states | Local readiness and discovery observations |
| Connection state and endpoints | Transport lifecycle and selected addresses |
| Session event | Application protocol progress |
| Frame byte count | Wire representation size at application level |
| Ping/pong elapsed duration | Application round-trip time |
| Establishment report | DNS, establishment attempts and handshake details |

Measure ping/pong using a monotonic clock and a matching token. Its elapsed time includes scheduling, queues, transport and peer processing. It cannot establish transport RTT, throughput, packet loss or signal strength. Use `Logger` and bounded in-app events without exposing secrets. Earlier `NWConnection.requestEstablishmentReport(queue:completion:)` provides optional establishment diagnostics. See [NWPathMonitor](https://developer.apple.com/documentation/network/nwpathmonitor), [NWConnection.EstablishmentReport](https://developer.apple.com/documentation/network/nwconnection/establishmentreport).

### Recovery

Expire pending invitations, bound input and output buffers, and isolate cleanup by connection identity. Known persistent services can retry with backoff and jitter. User-initiated sessions may need renewed consent. Ordinary TCP can fail following interface changes, while QUIC supports migration under applicable conditions. iOS app suspension also affects connection lifetimes. Network framework does not confer indefinite background execution. Test interruptions, denied permissions, peer disappearance and discovery recovery independently.

## Part VI — Additional Capabilities and Technology Selection

| Technology | Purpose | Considerations |
|---|---|---|
| UDP | Best-effort datagrams | Loss, reordering, MTU and congestion control |
| TLS | Authenticated encrypted transport | Certificate and identity configuration |
| WebSocket | Standard bidirectional messages | Opening handshake, control frames and closing |
| QUIC | Secure multiplexed transport | TLS/ALPN, independent streams, UDP support |
| Custom framer | Transform stream into messages | Parsing bounds and wire compatibility |
| Connection groups / multicast | One-to-many datagrams | Membership, entitlement, infrastructure |
| Apple peer-to-peer Wi-Fi | Direct Apple-device networking | Opt-in and radio scheduling costs |
| Wi-Fi Aware | Standard direct Wi-Fi and paired discovery | Hardware, service declaration, entitlement |

Network framework models UDP as flows grouped by IP/port tuples, even though UDP itself has no connection handshake. QUIC builds secure reliable streams over UDP with per-stream ordering and shared congestion control. Optional QUIC datagrams support best-effort data. WebSocket has standardized framing and can be layered over TLS/TCP. The earlier `NWConnectionGroup` and `NWMulticastGroup` expose group communication. Arbitrary multicast requires the appropriate iOS entitlement.

Peer-to-peer Wi-Fi is available via `peerToPeerIncluded(true)` in modern builders or `NWParameters.includePeerToPeer`. Both discovery and connection configuration need compatible choices. Wi-Fi Aware uses direct paired links on supported hardware (including iPhone 12 and later), requires iOS 26+, the `com.apple.developer.wifi-aware` entitlement and service declarations. Apple documents Wi-Fi Aware with QUIC starting in iOS 27 and aligned releases. See [TN3111](https://developer.apple.com/documentation/technotes/tn3111-ios-wifi-api-overview) and [Adopting Wi-Fi Aware](https://developer.apple.com/documentation/wifiaware/adopting-wi-fi-aware).

### Choose the appropriate abstraction

| API | Strength | Complexity / limitations |
|---|---|---|
| URLSession | HTTP(S), WebSocket client, background transfers | HTTP-oriented, no generic listener |
| Network framework | Custom transport, protocols, listeners and discovery | Requires application session and trust design |
| BSD sockets | Portable low-level control | More manual resolution, path and lifecycle work |
| CFNetwork | Older C networking interfaces | Check symbol-specific deprecations |
| Multipeer Connectivity | High-level peer sessions and discovery | Framework deprecated in Xcode 27 |
| Higher-level libraries | Domain-specific messaging and synchronization | Depends on library assumptions and deployment |

Apple's [TN3213 migration guidance](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework) covers topology, peer identity, deduplication, security, QUIC and resource transfer. Moving an existing Multipeer Connectivity app requires deciding which application responsibilities to take ownership of. For REST use URLSession. Custom nearby TCP communication suits Network framework. Evaluate QUIC for independent secure streams, and a WebSocket task for standard WebSocket clients.

## Part VII — Live Demo and Code Walkthrough

Open the [sample project](NetworkFrameworkDemo/). Use devices with iOS 26+ on the same local network and grant local-network access. The demo focuses on observable networking behavior.

| Time | Action | Explain |
|---|---|---|
| 0–2 min | Launch both apps and inspect peer list | Advertise, browse, select Bonjour endpoints |
| 2–4 min | Decline an invitation, then accept one | Transport precedes application consent |
| 4–6 min | Play turns on both devices | Authoritative commands and revisioned snapshots |
| 6–8 min | Inspect messages, bytes and ping/pong | Frame boundaries, typed packets, application RTT |
| 8–10 min | Leave, reconnect and interrupt Wi-Fi | Session cleanup and independent discovery |
| 10–12 min | Run Network Lab | Compare TCP, UDP and framing behavior |

```mermaid
flowchart TB
    UI[SwiftUI game / inspector] --> S[Session coordinator]
    S --> D[Bonjour browser and listener]
    S --> B[Authoritative board]
    S --> F[Packet and frame codec]
    F --> C[TCP connection]
    D --> N[Local network]
    C <--> N
```

Walk through [`Session.swift`](NetworkFrameworkDemo/App/Session.swift) for discovery, invitations, bounded writes and state transitions. [`TCPFramedStream.swift`](NetworkFrameworkDemo/Shared/TCPFramedStream.swift) reads and writes raw framed payloads over a connection and reports stream termination. [`Protocol.swift`](NetworkFrameworkDemo/Shared/Protocol.swift) defines versioned packets and board revision validation. [`Framing.swift`](NetworkFrameworkDemo/Shared/Framing.swift) extracts bounded message bodies from the byte stream. [`DemoApp.swift`](NetworkFrameworkDemo/App/DemoApp.swift) exposes the peer list, game and inspector. [`NetworkLab.swift`](NetworkFrameworkDemo/Lab/NetworkLab.swift) provides independent executable experiments backed by [`LabExamples.swift`](NetworkFrameworkDemo/Shared/LabExamples.swift), also exposed in the in-app Network Lab. Distinguish TCP's byte delivery from acceptance of valid application commands.

## Optional deep dives and references

### Earlier API and custom framers

The callback-oriented API registers state and receive handlers and explicitly starts the connection on a queue. Each completion must register the next receive.

```swift
let connection = NWConnection(to: endpoint, using: .tcp)
connection.stateUpdateHandler = { state in print(state) }
connection.start(queue: DispatchQueue(label: "network.connection"))
connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
    data, _, isComplete, error in
    // Feed the bytes to a framer and register the next receive.
}
// Cancel when the operation owner finishes.
```

`NWListener` and `NWBrowser` have similar start, callback and cancel lifecycles. When wrapping callbacks with continuations, coordinate cancellation and single-resume behavior. A custom `NWProtocolFramerImplementation` parses headers through its instance, delivers message metadata and writes headers/payloads on output. `Framer<T>` offers modern protocol integration. Test arbitrary fragmented input, maximum lengths, malformed frames and EOF positions.

### Further reading

- [WWDC25: Use structured concurrency with Network framework](https://developer.apple.com/videos/play/wwdc2025/250/)
- [Apple Network framework](https://developer.apple.com/documentation/network)
- [Apple TN3151: API selection](https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api)
- [Apple TN3179: Local network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)
- [Apple TN3213: Multipeer Connectivity migration](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework)
- IPv6 [RFC 8200](https://www.rfc-editor.org/rfc/rfc8200), DNS [RFC 1034](https://www.rfc-editor.org/rfc/rfc1034), JSON [RFC 8259](https://www.rfc-editor.org/rfc/rfc8259)
- UDP usage guidelines [RFC 8085](https://www.rfc-editor.org/rfc/rfc8085), QUIC [RFC 9000](https://www.rfc-editor.org/rfc/rfc9000), QUIC TLS [RFC 9001](https://www.rfc-editor.org/rfc/rfc9001), QUIC datagrams [RFC 9221](https://www.rfc-editor.org/rfc/rfc9221), WebSocket [RFC 6455](https://www.rfc-editor.org/rfc/rfc6455)
