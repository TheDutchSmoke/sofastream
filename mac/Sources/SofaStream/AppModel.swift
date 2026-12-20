import Foundation
import Observation
import SofaStreamKit
import SofaStreamMac

/// Everything the screens show. SwiftUI redraws a screen by itself when something in here changes.
@MainActor @Observable
final class AppModel {
    private(set) var channels: [Channel] = []
    private(set) var stream = StreamStatus.unknown
    /// The result of the last button, for a few seconds. Failures are shown in an alert instead.
    private(set) var notice: String?
    /// The channel that `tv` is bringing to the TV at this moment.
    private(set) var starting: String?
    private(set) var isStopping = false
    private(set) var isRefreshing = false
    /// When Twitch last answered, and whether the newest attempt failed.
    private(set) var updatedAt: Date?
    private(set) var twitchFailed = false

    /// Channels from a search through all of Twitch that are not in your list.
    var found: [Channel] { results.filter { result in !channels.contains { $0.login == result.login } } }
    private var results: [Channel] = []
    private(set) var isSearchingTwitch = false
    private(set) var twitchSearchFailed = false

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

    var groups: ChannelGroups { ChannelGroups(channels) }

    func channel(_ login: String?) -> Channel? { (channels + results).first { $0.login == login } }

    var canStart: Bool { tv != nil && starting == nil && !isStopping }

    func canWatch(_ channel: Channel?) -> Bool {
        guard let channel else { return false }
        return canStart && channel.live != nil && onTV != channel.login
    }

    /// The channel on its way to the TV, or already there.
    var onTV: String? {
        if case .running(let running) = stream, running.viewers > 0 { return running.channel }
        return nil
    }

    func name(of login: String) -> String { channel(login)?.name ?? login }

    var canStop: Bool {
        if case .running = stream { return tv != nil && !isStopping }
        return starting != nil
    }

    // MARK: Buttons

    func watch(_ login: String) async {
        guard let tv, canStart else { return }
        turn += 1
        let thisTurn = turn
        starting = login
        notice = nil
        let outcome = await tv.watch(login)
        guard thisTurn == turn else { return }  // cancelled; `tv` ends the old start by itself
        starting = nil
        report(outcome, done: "\(name(of: login)) speelt op de tv.", failed: "\(name(of: login)) speelt niet op de tv")
        await updateStream()
    }

    func stop() async {
        guard let tv, !isStopping else { return }
        turn += 1
        starting = nil
        isStopping = true
        let outcome = await tv.stop()
        report(outcome, done: "Stream gestopt.", failed: "Stoppen is niet gelukt")
        await updateStream()
        isStopping = false
    }

    func toggleStar(_ login: String) async {
        guard let tv else { return }
        // A channel found on Twitch joins your list, with its star.
        guard channels.contains(where: { $0.login == login }) else { return await add(login) }
        let outcome = await tv.toggleStar(login)
        reloadFiles()
        if !outcome.succeeded { report(outcome, done: "", failed: "De ster wijzigen is niet gelukt") }
    }

    func add(_ login: String) async {
        guard let tv else { return }
        let outcome = await tv.add(login)
        report(outcome, done: "\(login) toegevoegd.", failed: "\(login) toevoegen is niet gelukt")
        if outcome.succeeded { await refresh() }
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

    /// Called for every change in the search field; a newer change cancels this one.
    func searchTwitch(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        twitchSearchFailed = false
        guard text.count >= 2 else {
            results = []
            isSearchingTwitch = false
            return
        }
        isSearchingTwitch = true
        do {
            try await Task.sleep(for: .milliseconds(300))  // wait until you stop typing
            // A pasted link is a search for that name.
            let new = try await twitch.search(text.contains("/") ? ChannelName.parse(text) ?? text : text)
            try Task.checkCancellation()
            results = new
        } catch {
            guard !Task.isCancelled else { return }  // the newer search reports its own result
            results = []
            twitchSearchFailed = true
        }
        isSearchingTwitch = false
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

    private func report(_ outcome: TVCommand.Outcome, done: String, failed: String) {
        guard outcome.succeeded else {
            FailureAlert.show(title: failed, text: outcome.message)
            return
        }
        let new = outcome.message.isEmpty ? done : outcome.message
        notice = new
        // "Started" is old news soon, and the status bar shows what is true now.
        Task {
            try? await Task.sleep(for: .seconds(8))
            if notice == new { notice = nil }
        }
    }
}
