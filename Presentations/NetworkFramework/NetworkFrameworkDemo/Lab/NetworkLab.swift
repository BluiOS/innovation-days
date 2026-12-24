import Foundation

// Run with NetworkLab [all|tcp|udp|framing|path].
@main struct NetworkLab {
    static func main() async {
        do {
            switch CommandLine.arguments.dropFirst().first ?? "all" {
            case "tcp": print(try await LabExamples.tcp())
            case "udp": print(try await LabExamples.udp())
            case "framing": print(try LabExamples.framing())
            case "path": print(try await LabExamples.path())
            case "all":
                print(try LabExamples.framing())
                print(try await LabExamples.tcp())
                print(try await LabExamples.udp())
                print(try await LabExamples.path())
            default: print("Usage: NetworkLab [all|tcp|udp|framing|path]")
            }
        } catch {
            print("Lab failed: \(error)")
            exit(1)
        }
    }
}
