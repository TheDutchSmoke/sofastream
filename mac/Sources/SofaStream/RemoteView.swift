import AppKit
import SofaStreamKit
import SwiftUI

/// The whole remote. The window and the menu bar show this same screen.
struct RemoteView: View {
    @Bindable var model: AppModel
    var inMenuBar = false

    @State private var showOffline = false
    @State private var showUnknown = false
    @FocusState private var searching: Bool

    private var isSearching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let groups = model.groups
        VStack(spacing: 0) {
            StreamBar(model: model)
            searchField(first: isSearching ? groups.live.first : nil)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if model.tv == nil { missingCommand }
                    list(groups)
                }
                .padding(8)
            }
            Divider()
            footer
        }
        .onAppear { searching = true }
    }

    private func searchField(first: Channel?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Zoek, of typ een andere streamer", text: $model.search)
                .textFieldStyle(.plain)
                .focused($searching)
                .onSubmit { if let first { watch(first.login) } }
                .onExitCommand { model.search = "" }
            if let first {
                Text("↩ \(first.name)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if !model.search.isEmpty {
                Button("Wis zoekopdracht", systemImage: "xmark.circle.fill") { model.search = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    @ViewBuilder
    private func list(_ groups: ChannelGroups) -> some View {
        if !groups.live.isEmpty {
            heading("Live", groups.live.count)
            ForEach(groups.live) { row($0) }
        } else if !isSearching {
            Text(emptyText).foregroundStyle(.secondary).padding(12)
        }

        if let other = model.otherChannel { otherStreamer(other) }

        if !groups.offline.isEmpty {
            foldable("Offline", groups.offline, isOpen: $showOffline)
        }
        if !groups.unknown.isEmpty {
            foldable("Status onbekend", groups.unknown, isOpen: $showUnknown)
        }
        if isSearching, groups == ChannelGroups([]), model.otherChannel == nil {
            Text("Niets gevonden.").foregroundStyle(.secondary).padding(12)
        }
    }

    private var emptyText: String {
        if model.channels.isEmpty { return "Nog geen kanalen. Typ hierboven een streamer om te beginnen." }
        if model.updatedAt == nil { return model.twitchFailed ? "Twitch is niet bereikbaar." : "Kijken wie er live is…" }
        return "Er is nu niemand live."
    }

    private func heading(_ title: String, _ count: Int) -> some View {
        Text("\(title) · \(count)")
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    /// Closed by default; a search opens it, so a result is never hidden.
    @ViewBuilder
    private func foldable(_ title: String, _ channels: [Channel], isOpen: Binding<Bool>) -> some View {
        let open = isOpen.wrappedValue || isSearching
        Button { isOpen.wrappedValue.toggle() } label: {
            HStack(spacing: 4) {
                heading(title, channels.count)
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(open ? "open" : "dicht")
        if open { ForEach(channels) { row($0) } }
    }

    private func row(_ channel: Channel) -> some View {
        ChannelRow(
            channel: channel,
            isOnTV: model.onTV == channel.login,
            isStarting: model.starting == channel.login,
            canWatch: model.tv != nil && model.starting == nil && !model.isStopping,
            watch: { watch(channel.login) },
            toggleStar: { Task { await model.toggleStar(channel.login) } })
    }

    private func otherStreamer(_ login: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("**\(login)** staat nog niet in je lijst.")
            HStack {
                Button("Kijk op tv", systemImage: "play.tv") { watch(login) }.disabled(model.starting != nil)
                Button("Voeg toe", systemImage: "star") { Task { await model.add(login) } }
            }
        }
        .padding(12)
    }

    private var missingCommand: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Het tv-commando ontbreekt", systemImage: "exclamationmark.triangle").font(.headline)
            Text("Installeer het in Terminal met:").foregroundStyle(.secondary)
            Text("brew install TheDutchSmoke/sofastream/sofastream").font(.callout.monospaced()).textSelection(.enabled)
        }
        .padding(12)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let notice = model.notice {
                Label(notice.text, systemImage: notice.kind == .success ? "checkmark.circle" : "xmark.octagon")
                    .font(.callout)
                    .foregroundStyle(notice.kind == .success ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Text(snapshotText).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if model.isRefreshing { ProgressView().controlSize(.mini) }
                Button("Ververs", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                    .disabled(model.isRefreshing).help("Vraag Twitch opnieuw wie er live is")
                MoreMenu(tv: model.tv?.executable, inMenuBar: inMenuBar)
            }
            .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var snapshotText: String {
        guard let time = model.updatedAt?.formatted(.dateTime.hour().minute().locale(.dutch)) else { return "" }
        return model.twitchFailed ? "Twitch niet bereikbaar · stand \(time)" : "Stand \(time)"
    }

    private func watch(_ login: String) { Task { await model.watch(login) } }
}

private struct MoreMenu: View {
    let tv: URL?
    let inMenuBar: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Menu("Meer", systemImage: "ellipsis.circle") {
            if inMenuBar {
                Button("Open venster") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
            }
            if let tv {
                // Pairing, settings and importing still live in the terminal menu.
                Button("Instellingen en beheer in Terminal") {
                    let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                    NSWorkspace.shared.open([tv], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
                }
            }
            Divider()
            Button("Sluit SofaStream (video speelt door)") { NSApp.terminate(nil) }
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }
}

extension Locale {
    static let dutch = Locale(identifier: "nl_NL")
}
