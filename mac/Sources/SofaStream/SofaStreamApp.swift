import AppKit
import SofaStreamKit
import SwiftUI

@main
struct SofaStreamApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel
    @State private var browser = Browser()
    @AppStorage(AppDelegate.menuBarKey) private var showsMenuBarIcon = true

    init() {
        let model = AppModel()
        model.startUpdating()
        _model = State(initialValue: model)
    }

    var body: some Scene {
        Window("SofaStream", id: AppDelegate.windowID) {
            MainWindow(model: model, browser: browser).frame(minWidth: 720, minHeight: 320)  // every column fits
        }
        .defaultSize(width: 980, height: 560)
        .defaultLaunchBehavior(.presented)
        .commands { commands }

        Settings { SettingsView(model: model) }

        MenuBarExtra("SofaStream", systemImage: model.onTV == nil ? "sofa" : "sofa.fill", isInserted: $showsMenuBarIcon) {
            MenuBarMenu(model: model)
        }
    }

    @CommandsBuilder
    private var commands: some Commands {
        SidebarCommands()
        CommandGroup(replacing: .newItem) {
            Button("Voeg kanaal toe…", systemImage: "plus") { browser.isAdding = true }.keyboardShortcut("n")
        }
        CommandGroup(before: .sidebar) {
            ForEach(Array([ListKind.live, .starred, .all, .offline].enumerated()), id: \.element) { index, kind in
                Button(kind.title, systemImage: kind.symbol) {
                    browser.search = ""
                    browser.kind = kind
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Divider()
            Button("Sorteer op sterren en kijkers") { browser.sortOrder = Browser.starsFirst }
            Button("Ververs", systemImage: "arrow.clockwise") { Task { await model.refresh() } }.keyboardShortcut("r")
            Divider()
        }
        CommandMenu("Kanaal") {
            ChannelActions(model: model, channel: model.channel(browser.selection), withShortcuts: true)
            Divider()
            Button("Stop stream", systemImage: "stop") { Task { await model.stop() } }
                .keyboardShortcut(".").disabled(!model.canStop)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let menuBarKey = "showsMenuBarIcon"
    static let windowID = "channels"

    /// With the sofa in the menu bar, closing the window leaves the app there.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        UserDefaults.standard.object(forKey: Self.menuBarKey) as? Bool == false
    }
}

/// The menu under the sofa: an ordinary Mac menu, for a quick pick.
private struct MenuBarMenu: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    private let limit = 15

    var body: some View {
        let live = model.groups.live
        Text(model.onTV == nil ? model.streamTitle : "\(model.streamTitle) speelt op de tv")
        if model.canStop { Button("Stop stream", systemImage: "stop") { Task { await model.stop() } } }
        Divider()
        Section("Live") {
            ForEach(live.prefix(limit)) { channel in
                Button { Task { await model.watch(channel.login) } } label: {
                    Text(channel.isStarred ? "★ \(channel.name)" : channel.name)
                    Text([channel.live?.game, channel.live?.viewers.map { "\($0.formatted(.number.locale(.dutch))) kijkers" }]
                        .compactMap(\.self).joined(separator: " · "))
                }
                .disabled(!model.canWatch(channel))
            }
            if live.isEmpty { Text("Niemand") }
        }
        if live.count > limit { Button("Nog \(live.count - limit) in het venster…", action: openMain) }
        Divider()
        Button("Open SofaStream", action: openMain)
        Button("Ververs") { Task { await model.refresh() } }
        SettingsLink { Text("Instellingen…") }
        Divider()
        Button("Sluit SofaStream (video speelt door)") { NSApp.terminate(nil) }
    }

    private func openMain() {
        openWindow(id: AppDelegate.windowID)
        NSApp.activate()
    }
}

private struct SettingsView: View {
    let model: AppModel
    @AppStorage(AppDelegate.menuBarKey) private var showsMenuBarIcon = true

    var body: some View {
        Form {
            Toggle("Toon het bankje in de menubalk", isOn: $showsMenuBarIcon)
            if let tv = model.tv?.executable {
                LabeledContent("Apple TV kiezen, koppelen, 2K en importeren") {
                    Button("Open in Terminal") {
                        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                        NSWorkspace.shared.open([tv], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
    }
}
