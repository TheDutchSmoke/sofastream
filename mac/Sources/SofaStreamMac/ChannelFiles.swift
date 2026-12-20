import Foundation

/// The channel list that `tv` keeps. The app only reads it; changes go through `tv`.
public struct ChannelFiles: Sendable {
    private let folder: URL

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        folder = environment["TV_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/tv")
    }

    public func channels() -> [String] { read("favorites") }
    public func starred() -> Set<String> { Set(read("priority-favorites")) }

    private func read(_ name: String) -> [String] {
        guard let text = try? String(contentsOf: folder.appending(path: name), encoding: .utf8) else { return [] }
        var seen: Set<String> = []
        return text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { $0.wholeMatch(of: /[a-z0-9_]{1,25}/) != nil && seen.insert($0).inserted }
    }
}
