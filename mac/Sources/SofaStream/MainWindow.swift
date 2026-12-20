import SofaStreamKit
import SwiftUI

struct MainWindow: View {
    let model: AppModel
    @Bindable var browser: Browser
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 185, ideal: 195, max: 260)
        } detail: {
            detail
                .safeAreaInset(edge: .bottom, spacing: 0) { StatusBar(model: model) }
                .navigationTitle(browser.isSearching ? "Zoekresultaten" : browser.kind.title)
                .navigationSubtitle(subtitle)
        }
        .toolbar { toolbar }
        .searchable(text: $browser.search, placement: .toolbar, prompt: "Zoeken")
        .searchFocused($isSearchFocused)
        .onSubmit(of: .search) { watchSelection() }
        .onChange(of: browser.search) { browser.selectBestResult(in: browser.rows(from: model.channels)) }
        .onChange(of: model.found) {
            // Results from Twitch come later: keep a selection that can already play.
            guard browser.isSearching, model.channel(browser.selection)?.live == nil else { return }
            browser.selectBestResult(in: browser.rows(from: model.channels) + browser.sorted(model.found))
        }
        .task(id: browser.search) { await model.searchTwitch(browser.search) }
        .sheet(isPresented: $browser.isAdding) { AddChannelSheet(model: model) }
        .background {  // Cmd-F, as in other Mac apps
            Button("Zoek") { isSearchFocused = true }.keyboardShortcut("f").hidden()
        }
    }

    private var sidebar: some View {
        List(selection: Binding { browser.isSearching ? nil : browser.kind } set: { kind in
            guard let kind else { return }
            browser.search = ""
            browser.kind = kind
        }) {
            Section("Kanalen") {
                ForEach(ListKind.allCases) { kind in
                    let count = model.channels.count(where: kind.contains)
                    if kind != .unknown || count > 0 {
                        Label(kind.title, systemImage: kind.symbol).badge(count)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        let rows = browser.rows(from: model.channels)
        let found = browser.isSearching ? browser.sorted(model.found) : []
        if model.tv == nil {
            ContentUnavailableView {
                Label("Het tv-commando ontbreekt", systemImage: "terminal")
            } description: {
                Text("Installeer het in Terminal en open SofaStream opnieuw:\n`brew install TheDutchSmoke/sofastream/sofastream`")
                    .textSelection(.enabled)
            }
        } else if !rows.isEmpty || !found.isEmpty {
            ChannelTable(model: model, browser: browser, rows: rows, found: found)
        } else if model.isSearchingTwitch {
            ProgressView("Zoeken…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let login = browser.newChannel(notIn: model.channels) {
            ContentUnavailableView {
                Label("“\(login)” staat niet in je lijst", systemImage: "magnifyingglass")
            } actions: {
                Button("Kijk op tv") { Task { await model.watch(login) } }.disabled(!model.canStart)
                Button("Voeg toe") { Task { await model.add(login) } }
            }
        } else if browser.isSearching {
            ContentUnavailableView.search(text: browser.search)
        } else {
            ContentUnavailableView(emptyTitle, systemImage: browser.kind.symbol, description: Text(emptyHint))
        }
    }

    private var emptyTitle: String {
        if model.channels.isEmpty { return "Nog geen kanalen" }
        if model.updatedAt == nil { return model.twitchFailed ? "Twitch is niet bereikbaar" : "Kijken wie er live is…" }
        return browser.kind == .starred ? "Nog geen favorieten" : "Niemand in deze lijst"
    }

    private var emptyHint: String {
        if model.channels.isEmpty { return "Voeg een streamer toe met de plusknop." }
        return browser.kind == .starred ? "Klik op het sterretje voor een kanaal." : ""
    }

    private var subtitle: String {
        if browser.isSearching {
            if model.isSearchingTwitch { return "Zoeken…" }
            if model.twitchSearchFailed { return "Alleen je eigen kanalen: Twitch is niet bereikbaar" }
            let count = browser.rows(from: model.channels).count + model.found.count
            return count == 1 ? "1 resultaat" : "\(count) resultaten"
        }
        guard let time = model.updatedAt?.formatted(.dateTime.hour().minute().locale(.dutch)) else { return "" }
        return model.twitchFailed ? "Twitch niet bereikbaar, stand van \(time)" : "Bijgewerkt om \(time)"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        let selected = model.channel(browser.selection)
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Kijk op tv", systemImage: "play.fill", action: watchSelection)
                .disabled(!model.canWatch(selected))
                .help("Speel het geselecteerde kanaal op de Apple TV")
            Button("Voeg kanaal toe", systemImage: "plus") { browser.isAdding = true }
                .help("Voeg een streamer toe of open er een op de tv")
            Button("Ververs", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                .disabled(model.isRefreshing)
                .help("Vraag Twitch opnieuw wie er live is")
        }
    }

    private func watchSelection() {
        guard let channel = model.channel(browser.selection), model.canWatch(channel) else { return }
        Task { await model.watch(channel.login) }
    }
}

/// For a streamer that is not in the list.
private struct AddChannelSheet: View {
    let model: AppModel
    @State private var input = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let login = ChannelName.parse(input)
        VStack(alignment: .leading, spacing: 12) {
            Text("Kanaal toevoegen").font(.headline)
            TextField("Kanaalnaam of Twitch-link", text: $input)
            Text(input.isEmpty || login != nil ? "Bijvoorbeeld chess of twitch.tv/chess" : "Dit is geen kanaalnaam of kanaallink.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Kijk op tv") { finish { await model.watch($0) } }.disabled(login == nil || !model.canStart)
                Spacer()
                Button("Annuleer", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Voeg toe") { finish { await model.add($0) } }.keyboardShortcut(.defaultAction).disabled(login == nil)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func finish(_ action: @escaping (String) async -> Void) {
        guard let login = ChannelName.parse(input) else { return }
        dismiss()
        Task { await action(login) }
    }
}

extension Locale {
    static let dutch = Locale(identifier: "nl_NL")
}
