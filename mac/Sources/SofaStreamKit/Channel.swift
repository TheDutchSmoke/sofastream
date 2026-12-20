import Foundation

/// What Twitch says about a channel that is on air.
public struct LiveInfo: Equatable, Sendable {
    public var viewers: Int?
    public var game: String?
    public var title: String?
    public var startedAt: Date?

    public init(viewers: Int? = nil, game: String? = nil, title: String? = nil, startedAt: Date? = nil) {
        self.viewers = viewers
        self.game = game
        self.title = title
        self.startedAt = startedAt
    }
}

public enum ChannelState: Equatable, Sendable {
    case live(LiveInfo)
    case offline
    case missing  // Twitch does not know this name
    case unknown  // not asked yet, or Twitch did not answer
}

/// The public Twitch details of one channel.
public struct ChannelDetails: Equatable, Sendable {
    public var displayName: String?
    public var avatar: URL?
    public var state: ChannelState

    public init(displayName: String? = nil, avatar: URL? = nil, state: ChannelState = .unknown) {
        self.displayName = displayName
        self.avatar = avatar
        self.state = state
    }
}

/// One row in the list.
public struct Channel: Identifiable, Equatable, Sendable {
    public let login: String
    public var isStarred: Bool
    public var details: ChannelDetails

    public var id: String { login }

    /// Twitch display names can be in another script; then the login is the recognisable part.
    public var name: String {
        guard let display = details.displayName, display.lowercased() == login else { return login }
        return display
    }

    public var live: LiveInfo? {
        if case .live(let info) = details.state { return info }
        return nil
    }

    public init(login: String, isStarred: Bool = false, details: ChannelDetails = ChannelDetails()) {
        self.login = login
        self.isStarred = isStarred
        self.details = details
    }
}

/// The list in the order of the `tv` menu: stars first, then by viewers, then by name.
public struct ChannelGroups: Equatable, Sendable {
    public var live: [Channel] = []
    public var offline: [Channel] = []
    public var unknown: [Channel] = []

    public init(_ channels: [Channel], matching search: String = "") {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for channel in channels where needle.isEmpty || channel.matches(needle) {
            switch channel.details.state {
            case .live: live.append(channel)
            case .offline: offline.append(channel)
            case .missing, .unknown: unknown.append(channel)
            }
        }
        live.sort(by: Self.order)
        offline.sort(by: Self.order)
        unknown.sort(by: Self.order)
    }

    private static func order(_ a: Channel, _ b: Channel) -> Bool {
        if a.isStarred != b.isStarred { return a.isStarred }
        let (viewersA, viewersB) = (a.live?.viewers ?? -1, b.live?.viewers ?? -1)
        if viewersA != viewersB { return viewersA > viewersB }
        return a.login < b.login
    }
}

extension Channel {
    /// `needle` in lower case, without spaces around it.
    public func matches(_ needle: String) -> Bool {
        login.contains(needle)
            || name.lowercased().contains(needle)
            || (live?.game?.lowercased().contains(needle) ?? false)
    }
}

public enum ChannelName {
    /// First path parts on twitch.tv that are pages, not channels.
    private static let pages: Set<String> = [
        "videos", "directory", "settings", "downloads", "search", "subscriptions", "wallet", "drops", "p", "login", "signup",
    ]

    /// "ohnePixel", "@ohnepixel" or a twitch.tv channel link → "ohnepixel"; nil for anything else.
    public static func parse(_ input: String) -> String? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.contains("/") {
            let link = value.contains("://") ? value : "https://" + value
            guard let url = URLComponents(string: link), ["http", "https"].contains(url.scheme?.lowercased()),
                  ["twitch.tv", "www.twitch.tv", "m.twitch.tv"].contains(url.host?.lowercased()), url.user == nil
            else { return nil }
            let parts = url.path.split(separator: "/")
            guard parts.count == 1, !pages.contains(parts[0].lowercased()) else { return nil }
            value = String(parts[0])
        } else if value.hasPrefix("@") {
            value.removeFirst()
        }
        let login = value.lowercased()
        guard login.wholeMatch(of: /[a-z0-9_]{1,25}/) != nil else { return nil }
        return login
    }
}

public enum Display {
    /// "2u 14m" since the start of the stream, or nil for a start in the future.
    public static func uptime(since start: Date, now: Date = .now) -> String? {
        let minutes = Int(now.timeIntervalSince(start)) / 60
        guard now >= start else { return nil }
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)u \(String(format: "%02d", minutes % 60))m"
    }

    /// Text from Twitch on one line, without control characters or text-direction tricks.
    public static func clean(_ text: String) -> String {
        let scalars = text.unicodeScalars.map { scalar -> Character in
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: " "
            case .format where scalar.value != 0x200D: " "  // keep the joiner inside emoji
            default: Character(scalar)
            }
        }
        return String(String.UnicodeScalarView(scalars.flatMap(\.unicodeScalars)))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
