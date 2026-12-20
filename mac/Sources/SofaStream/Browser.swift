import Foundation
import Observation
import SofaStreamKit

/// The lists in the sidebar.
enum ListKind: String, CaseIterable, Identifiable {
    case live, starred, all, offline, unknown

    var id: Self { self }

    var title: String {
        switch self {
        case .live: "Live"
        case .starred: "Favorieten"
        case .all: "Alle kanalen"
        case .offline: "Offline"
        case .unknown: "Status onbekend"
        }
    }

    var symbol: String {
        switch self {
        case .live: "dot.radiowaves.left.and.right"
        case .starred: "star"
        case .all: "list.bullet"
        case .offline: "moon"
        case .unknown: "questionmark.circle"
        }
    }

    func contains(_ channel: Channel) -> Bool {
        switch self {
        case .live: channel.live != nil
        case .starred: channel.isStarred
        case .all: true
        case .offline: channel.details.state == .offline
        case .unknown: [.unknown, .missing].contains(channel.details.state)
        }
    }
}

/// What you are looking at in the window. The window and the menus at the top of the screen share it.
@MainActor @Observable
final class Browser {
    var kind = ListKind.live { didSet { if kind != oldValue { selection = nil } } }
    var search = ""
    var selection: Channel.ID?
    var sortOrder = Browser.starsFirst
    var isAdding = false

    /// The order of the `tv` menu: stars, then viewers.
    static var starsFirst: [KeyPathComparator<Channel>] {
        [KeyPathComparator(\.starOrder, order: .reverse), KeyPathComparator(\.viewerOrder, order: .reverse)]
    }

    private var needle: String { search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    var isSearching: Bool { !needle.isEmpty }

    /// A search looks through your whole list, so a result is never hidden in another part of it.
    /// Its favorites come first, whatever column you sort by: they have their own heading.
    func rows(from channels: [Channel]) -> [Channel] {
        let rows = sorted(channels.filter { isSearching ? $0.matches(needle) : kind.contains($0) })
        return isSearching ? rows.filter(\.isStarred) + rows.filter { !$0.isStarred } : rows
    }

    func sorted(_ channels: [Channel]) -> [Channel] {
        channels.sorted(using: sortOrder + [KeyPathComparator(\.login)])
    }

    /// Like Spotlight: the best result is selected, so you see what Enter will start. The exact name
    /// wins, then the first live channel.
    func selectBestResult(in rows: [Channel]) {
        guard isSearching else { return selection = nil }
        let exact = rows.first { $0.login == ChannelName.parse(search) }
        selection = (exact ?? rows.first { $0.live != nil } ?? rows.first)?.id
    }

    /// A typed name or link that is not in the list yet.
    func newChannel(notIn channels: [Channel]) -> String? {
        guard let login = ChannelName.parse(search), !channels.contains(where: { $0.login == login }) else { return nil }
        return login
    }
}

/// Values to sort the columns by; a channel that is not live comes last or first, never in between.
extension Channel {
    var starOrder: Int { isStarred ? 1 : 0 }
    var viewerOrder: Int { live?.viewers ?? -1 }
    var gameOrder: String { live?.game?.lowercased() ?? "\u{10FFFF}" }
    var titleOrder: String { live?.title?.lowercased() ?? "\u{10FFFF}" }
    var uptimeOrder: Double { live?.startedAt.map { -$0.timeIntervalSince1970 } ?? -.infinity }
}
