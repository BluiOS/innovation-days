// swift-tools-version: 6.0
import PackageDescription

// The package runs protocol tests on macOS without an iOS simulator.
let package = Package(
    name: "NetworkProtocol",
    products: [.library(name: "NetworkProtocol", targets: ["NetworkProtocol"])],
    targets: [
        .target(name: "NetworkProtocol", path: "Shared", exclude: ["LabExamples.swift", "TCPFramedStream.swift"]),
        .testTarget(name: "NetworkProtocolTests", dependencies: ["NetworkProtocol"], path: "Tests")
    ]
)
