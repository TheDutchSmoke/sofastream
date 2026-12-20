import AppKit
import SofaStreamKit
import SwiftUI

/// The list as a Mac table: click a heading to sort, drag it to move or resize a column, right-click
/// it to hide one. Double-click or Enter plays a channel.
struct ChannelTable: View {
    let model: AppModel
    @Bindable var browser: Browser
    let rows: [Channel]
    /// Search results from Twitch that are not in your list.
    let found: [Channel]
    @AppStorage("columns") private var columns = TableColumnCustomization<Channel>()

    var body: some View {
        Table(of: Channel.self, selection: $browser.selection, sortOrder: $browser.sortOrder, columnCustomization: $columns) {
            TableColumn("★", sortUsing: KeyPathComparator(\Channel.starOrder, order: .reverse)) { channel in
                Button(channel.isStarred ? "Haal ster weg" : "Geef ster", systemImage: channel.isStarred ? "star.fill" : "star") {
                    Task { await model.toggleStar(channel.login) }
                }
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .foregroundStyle(channel.isStarred ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
            }
            .width(22).customizationID("star")

            TableColumn("Kanaal", value: \.login) { channel in
                HStack(spacing: 6) {
                    avatar(channel)
                    Text(channel.name)
                    if model.starting == channel.login {
                        ProgressView().controlSize(.mini)
                    } else if model.onTV == channel.login {
                        Image(systemName: "play.tv.fill").foregroundStyle(.green).help("Speelt op de tv")
                            .accessibilityLabel("Speelt op de tv")
                    }
                }
            }
            .width(min: 110, ideal: 150).customizationID("name").disabledCustomizationBehavior(.visibility)

            TableColumn("Game", value: \.gameOrder) { channel in
                if let live = channel.live { Text(live.game ?? "—") } else { Text(state(of: channel)).foregroundStyle(.secondary) }
            }
            .width(min: 80, ideal: 140).customizationID("game")

            TableColumn("Kijkers", sortUsing: KeyPathComparator(\Channel.viewerOrder, order: .reverse)) { channel in
                Text(channel.live?.viewers?.formatted(.number.locale(.dutch)) ?? "").monospacedDigit()
            }
            .width(min: 60, ideal: 72).alignment(.trailing).customizationID("viewers")

            TableColumn("Duur", sortUsing: KeyPathComparator(\Channel.uptimeOrder, order: .reverse)) { channel in
                Text(channel.live?.startedAt.flatMap { Display.uptime(since: $0) } ?? "").monospacedDigit()
            }
            .width(min: 54, ideal: 64).alignment(.trailing).customizationID("uptime")

            TableColumn("Titel", value: \.titleOrder) { channel in
                Text(channel.live?.title ?? "").foregroundStyle(.secondary).help(channel.live?.title ?? "")
            }
            .width(min: 80, ideal: 180).customizationID("title")
        } rows: {
            if browser.isSearching {
                let starred = rows.filter(\.isStarred), others = rows.filter { !$0.isStarred }
                if !starred.isEmpty { Section("Favorieten") { ForEach(starred) } }
                if !others.isEmpty { Section("Mijn kanalen") { ForEach(others) } }
                if !found.isEmpty { Section("Twitch") { ForEach(found) } }
            } else {
                ForEach(rows)
            }
        }
        .contextMenu(forSelectionType: Channel.ID.self) { logins in
            if let channel = model.channel(logins.first) { ChannelActions(model: model, channel: channel) }
        } primaryAction: { logins in
            watch(logins.first)
        }
        .onKeyPress(.return) {
            watch(browser.selection)
            return .handled
        }
    }

    private func watch(_ login: String?) {
        guard let channel = model.channel(login), model.canWatch(channel) else { return }
        Task { await model.watch(channel.login) }
    }

    private func state(of channel: Channel) -> String {
        switch channel.details.state {
        case .live: ""
        case .offline: "Offline"
        case .missing: "Bestaat niet op Twitch"
        case .unknown: "Onbekend"
        }
    }

    private func avatar(_ channel: Channel) -> some View {
        AsyncImage(url: channel.details.avatar) { $0.resizable() } placeholder: { Circle().fill(.quaternary) }
            .frame(width: 18, height: 18)
            .clipShape(.circle)
            .accessibilityHidden(true)
    }
}

/// The same actions in the right-click menu and in the Kanaal menu at the top of the screen.
struct ChannelActions: View {
    let model: AppModel
    let channel: Channel?
    var withShortcuts = false

    var body: some View {
        Button("Kijk op tv", systemImage: "play.tv") { act { await model.watch($0.login) } }
            .keyboardShortcut(withShortcuts ? KeyboardShortcut(.return) : nil)
            .disabled(!model.canWatch(channel))
        Button(channel?.isStarred == true ? "Haal ster weg" : "Geef ster", systemImage: "star") {
            act { await model.toggleStar($0.login) }
        }
        .keyboardShortcut(withShortcuts ? KeyboardShortcut("d") : nil)
        .disabled(channel == nil)
        Button("Open op twitch.tv", systemImage: "safari") {
            if let channel, let url = URL(string: "https://www.twitch.tv/\(channel.login)") { NSWorkspace.shared.open(url) }
        }
        .disabled(channel == nil)
    }

    private func act(_ action: @escaping (Channel) async -> Void) {
        if let channel { Task { await action(channel) } }
    }
}
