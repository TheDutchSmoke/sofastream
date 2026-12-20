import Foundation
import Observation
import SofaStreamKit
import SofaStreamMac

/// Everything the screens show. SwiftUI redraws a screen by itself when something in here changes.
@MainActor @Observable
final class AppModel {
    struct Notice: Equatable {
        enum Kind { case success, failure }
        let kind: Kind
        let text: String
    }

    private(set) var channels: [Channel] = []
    private(set) var stream = StreamStatus.unknown
    private(set) var notice: Notice?
    /// The channel that `tv` is bringing to the TV at this moment.
    private(set) var starting: String?
    private(set) var isStopping = false
    private(set) var isRefreshing = false
    /// When Twitch last answered, and whether the newest attempt failed.
    private(set) var updatedAt: Date?
    private(set) var twitchFailed = false
    var search = ""

    let tv: TVCommand?
    private let files = ChannelFiles()
    private let monitor = StreamMonitor()
    private let twitch = TwitchClient()
    private var details: [String: ChannelDetails] = [:]
    /// Goes up with every start and stop, so the result of an older start is ignored.
    private var turn = 0

    init() {
        tv = TVCommand()
        reloadFiles()
    }

    func startUpdating() {
        Task {
            while true {
                await refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        Task {
            while true {
                await updateStream()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    // MARK: What the screens show

    var groups: ChannelGroups { ChannelGroups(channels, matching: search) }

    /// The channel on its way to the TV, or already there.
    var onTV: String? {
        if case .running(let running) = stream, running.viewers > 0 { return running.channel }
        return nil
    }

    func name(of login: String) -> String { channels.first { $0.login == login }?.name ?? login }

    /// A name or link typed in the search field that is not in the list yet.
    var otherChannel: String? {
        guard let login = ChannelName.parse(search), !channels.contains(where: { $0.login == login }) else { return nil }
        return login
    }

    // MARK: Buttons

    func watch(_ login: String) async {
        guard let tv, starting == nil, !isStopping else { return }
        turn += 1
        let thisTurn = turn
        starting = login
        notice = nil
        let outcome = await tv.watch(login)
        guard thisTurn == turn else { return }  // cancelled; `tv` ends the old start by itself
        starting = nil
        report(outcome, fallback: outcome.succeeded ? "\(name(of: login)) speelt op de tv." : "\(name(of: login)) starten is niet gelukt.")
        await updateStream()
    }

    func stop() async {
        guard let tv, !isStopping else { return }
        turn += 1
        starting = nil
        isStopping = true
        let outcome = await tv.stop()
        report(outcome, fallback: "Stream gestopt.")
        await updateStream()
        isStopping = false
    }

    func toggleStar(_ login: String) async {
        guard let tv else { return }
        let outcome = await tv.toggleStar(login)
        reloadFiles()
        if !outcome.succeeded { report(outcome, fallback: "De ster wijzigen is niet gelukt.") }
    }

    func add(_ login: String) async {
        guard let tv else { return }
        let outcome = await tv.add(login)
        report(outcome, fallback: "\(login) toegevoegd.")
        if outcome.succeeded {
            search = ""
            await refresh()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        reloadFiles()
        do {
            details = try await twitch.details(for: channels.map(\.login))
            updatedAt = .now
            twitchFailed = false
        } catch {
            twitchFailed = true  // keep the previous list; the screen shows its time
        }
        reloadFiles()
    }

    // MARK: Details

    private func updateStream() async {
        let new = await monitor.status()
        if new != stream { stream = new }
    }

    private func reloadFiles() {
        let starred = files.starred()
        let new = files.channels().map {
            Channel(login: $0, isStarred: starred.contains($0), details: details[$0] ?? ChannelDetails())
        }
        if new != channels { channels = new }
    }

    private func report(_ outcome: TVCommand.Outcome, fallback: String) {
        let new = Notice(kind: outcome.succeeded ? .success : .failure,
                         text: outcome.message.isEmpty ? fallback : outcome.message)
        notice = new
        // "Started" is old news soon, and the bar at the top shows what is true now. Errors stay.
        guard outcome.succeeded else { return }
        Task {
            try? await Task.sleep(for: .seconds(8))
            if notice == new { notice = nil }
        }
    }
}
