# Bonjour Tic-Tac-Toe and Network Lab

The sample accompanies [Apple Network Framework: From Networking Fundamentals to Peer-to-Peer Communication](../NetworkFramework.md). It uses direct TCP communication and Bonjour discovery to demonstrate a two-peer, host-authoritative protocol. No backend, account, third-party library or internet connection is required to play.

## Requirements

- Xcode 26 or later with an iOS 26+ SDK. Verification used Xcode 27.2.
- iOS 26 or later for the app, and macOS 26 or later for the independent command-line Network Lab.
- Two devices on a local network that permits communication and Bonjour discovery. Grant the app local network access.
- For a physical device, select a signing team in Xcode and use an available device. No multicast entitlement is needed for the declared Bonjour service.

The game uses **plaintext TCP for demonstration purposes**. Invitation acceptance is application consent. Peers and their Bonjour advertisements are unauthenticated, and communication has no cryptographic confidentiality. Use the sample on a controlled network with non-sensitive data.

## Open and run

Open `NetworkFrameworkDemo.xcodeproj`, select the `NetworkFrameworkDemo` scheme, choose a simulator or physical device and run. The app advertises `_nw-xo._tcp` and browses for peer instances using Network framework. Its Info.plist contains the corresponding Bonjour declaration and a local network usage description.

## Demonstration

1. Launch the app on two compatible devices on the same local network. Allow local network access. The peer lists should update when the other app appears.
2. Invite the other player. Decline one invitation and accept the next one to observe the different application outcomes. Try inviting each other simultaneously to exercise duplicate connection handling.
3. Play alternating moves. The inviting peer is host and plays X. The other player plays O and submits commands. The host validates commands and distributes authoritative board snapshots.
4. Open Inspector while the session is active. Observe connection and session events, message kinds, frame sizes, endpoints and path information. Measure the application-level round-trip time with ping/pong.
5. Finish the game and request a rematch on both sides. Leave, then reconnect. Toggle the network on one device or terminate its app and observe cleanup.
6. Run Network Lab for examples independent of the XO protocol, including TCP stream, UDP datagrams, framing and path observation.

On iOS, permission-denial behavior is best verified on hardware. If discovery is blocked, confirm that Local Network is enabled for the app in Settings and try discovery again. See [Understanding local network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy).

## Source layout

| File | Responsibility |
|---|---|
| `App/DemoApp.swift` | Peers and Game, Network Lab and Inspector views |
| `App/Session.swift` | Discovery lifecycle, invitation and session state, bounded writer, diagnostics and game coordination |
| `Shared/TCPFramedStream.swift` | Generic TCP framed payload transport and EOF handling |
| `Shared/Framing.swift` | Length-prefixed byte encoding and incremental parsing |
| `Shared/Protocol.swift` | Codable packet schema, board logic and protocol validation |
| `Shared/LabExamples.swift` | Independent, executable TCP, UDP, framing and network-path examples |
| `Lab/NetworkLab.swift` | macOS command-line entry point for the shared lab examples |
| `Tests/ProtocolTests.swift` | Portable unit tests and iOS integration tests |

## Architecture

```mermaid
flowchart TB
    A[SwiftUI app] --> S[Session coordination]
    S --> D[Bonjour advertisement and browsing]
    S --> T[TCP connection and transport lifecycle]
    S --> P[Versioned application messages]
    P --> F[Length-prefixed JSON frames]
    S --> B[Authoritative board state]
    S --> I[Inspector and diagnostics]
    A --> L[Independent Network Lab]
```

The wire format consists of a 4-byte unsigned big-endian body length followed by UTF-8 JSON. Frame bodies are limited to 65,536 bytes. A receive loop feeds incremental byte chunks into a decoder, and sessions validate identities, roles, message kinds and state revisions before applying events. Temporary identities correlate services with peer invitations, and deterministic UUID ordering resolves crossed invitations. TCP provides reliable byte delivery while the protocol determines admission and valid state changes.

## Command-line checks

From the `Presentations/NetworkFramework` directory, build without physical-device signing and run the test scheme against an available iOS 26+ simulator. Replace the UDID with an installed simulator ID obtained using `xcrun simctl list devices available`.

```sh
xcodebuild -project NetworkFrameworkDemo/NetworkFrameworkDemo.xcodeproj \
  -scheme NetworkFrameworkDemo -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/network-demo-build CODE_SIGNING_ALLOWED=NO build

xcodebuild -project NetworkFrameworkDemo/NetworkFrameworkDemo.xcodeproj \
  -scheme NetworkFrameworkDemo -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' \
  -derivedDataPath /tmp/network-demo-build CODE_SIGNING_ALLOWED=NO test
```

Shared protocol tests can be run on macOS without a simulator:

```sh
swift test --package-path NetworkFrameworkDemo
```

Build and run the independent command-line lab on macOS 26+:

```sh
xcodebuild -project NetworkFrameworkDemo/NetworkFrameworkDemo.xcodeproj \
  -scheme NetworkLab -destination 'platform=macOS' \
  -derivedDataPath /tmp/network-lab-build CODE_SIGNING_ALLOWED=NO build
/tmp/network-lab-build/Build/Products/Debug/NetworkLab all
```

The lab uses a local listener and client for TCP/UDP loopback. `framing` exercises fragmentation/coalescing without a network dependency, and `path` reports a system network-path snapshot. The iOS app uses the same functions.
