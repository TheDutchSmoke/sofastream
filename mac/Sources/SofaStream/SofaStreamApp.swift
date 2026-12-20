import SwiftUI

@main
struct SofaStreamApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        model.startUpdating()
        _model = State(initialValue: model)
    }

    var body: some Scene {
        Window("SofaStream", id: "main") {
            RemoteView(model: model)
                .frame(minWidth: 340, idealWidth: 420, minHeight: 360, idealHeight: 620)
        }
        .defaultSize(width: 420, height: 620)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Ververs") { Task { await model.refresh() } }.keyboardShortcut("r")
                Button("Stop stream") { Task { await model.stop() } }.keyboardShortcut(".")
            }
        }

        MenuBarExtra("SofaStream", systemImage: model.onTV == nil ? "sofa" : "sofa.fill") {
            RemoteView(model: model, inMenuBar: true)
                .frame(width: 380, height: 520)
        }
        .menuBarExtraStyle(.window)
    }
}
