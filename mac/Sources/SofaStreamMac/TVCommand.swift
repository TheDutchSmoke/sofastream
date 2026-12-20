import Foundation

/// Runs the `tv` command. It already knows how to wake the Apple TV, open VLC and stream,
/// so the app only presses its buttons.
public struct TVCommand: Sendable {
    public struct Outcome: Equatable, Sendable {
        public let succeeded: Bool
        public let message: String

        public init(succeeded: Bool, message: String) {
            self.succeeded = succeeded
            self.message = message
        }
    }

    public let executable: URL
    private let environment: [String: String]

    /// Nil when SofaStream's command is not installed. `SOFASTREAM_TV` points to another one for tests.
    public init?(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let candidates = environment["SOFASTREAM_TV"].map { [$0] } ?? ["/opt/homebrew/bin/tv", "/usr/local/bin/tv"]
        guard let path = candidates.first(where: FileManager.default.isExecutableFile(atPath:)) else { return nil }
        executable = URL(fileURLWithPath: path)
        // An app opened from Finder does not get the PATH of your terminal.
        var environment = environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        environment["LANG"] = environment["LANG"] ?? "nl_NL.UTF-8"
        self.environment = environment
    }

    public func watch(_ login: String) async -> Outcome { await run(executable, [Self.link(login)]) }
    public func stop() async -> Outcome { await run(executable, ["stop"]) }
    public func add(_ login: String) async -> Outcome { await run(executable, ["fav", "add", Self.link(login)]) }

    /// `tv` has no command for only the star, so this asks the script behind its menu.
    public func toggleStar(_ login: String) async -> Outcome {
        let script = executable.resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "app/tui.py")
        guard FileManager.default.fileExists(atPath: script.path) else {
            return Outcome(succeeded: false, message: "Ster wijzigen kan niet: SofaStream is niet volledig geïnstalleerd.")
        }
        return await run(URL(fileURLWithPath: "/usr/bin/env"), ["python3", script.path, "--toggle-key", "channel:\(login)"])
    }

    /// Always a link: a channel called "stop" or "log" would otherwise run that command.
    static func link(_ login: String) -> String { "https://www.twitch.tv/\(login)" }

    private func run(_ program: URL, _ arguments: [String]) async -> Outcome {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let output = Pipe()
                process.executableURL = program
                process.arguments = arguments
                process.environment = environment
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = output
                process.standardError = output
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: Outcome(succeeded: false, message: "Het tv-commando start niet: \(error.localizedDescription)"))
                    return
                }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: Outcome(
                    succeeded: process.terminationStatus == 0,
                    message: Self.tidy(String(decoding: data, as: UTF8.self))))
            }
        }
    }

    /// The app draws its own icon, so the symbols and colours meant for a terminal go.
    static func tidy(_ text: String) -> String {
        text.replacing(/\u{1B}\[[0-9;]*[A-Za-z]/, with: "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "❌✕✓★▶ \t\r")) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
