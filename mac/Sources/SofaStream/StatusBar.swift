import SofaStreamMac
import SwiftUI

/// The bar at the bottom of the window: what the TV gets now, and the stop button.
struct StatusBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            icon.frame(width: 20)
            Text(model.streamTitle).fontWeight(.medium)
            Text(model.notice ?? model.streamDetail).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if model.canStop {
                // While something plays, `tv stop` ends that too, so then it is not just a cancel.
                Button(model.stream == .stopped ? "Annuleer" : "Stop") { Task { await model.stop() } }
                    .controlSize(.small)
            }
        }
        .lineLimit(1)
        .font(.callout)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private var icon: some View {
        if model.isBusy {
            ProgressView().controlSize(.small)
        } else if model.onTV != nil {
            Image(systemName: "play.tv.fill").foregroundStyle(.green)
        } else {
            Image(systemName: "tv").foregroundStyle(.secondary)
        }
    }
}

/// The stream in words, for the status bar and the menu bar.
extension AppModel {
    private var running: StreamStatus.Running? {
        if case .running(let running) = stream { return running }
        return nil
    }

    var isBusy: Bool { starting != nil || isStopping || running?.pending != nil }

    var streamTitle: String {
        if isStopping { return "Stoppen…" }
        if let starting { return "\(name(of: starting)) openen…" }
        if let next = running?.pending { return "Wisselen naar \(name(of: next))…" }
        if let running { return running.channel.map(name) ?? "Stream start…" }
        return stream == .unknown ? "Streamstatus onbekend" : "Geen stream"
    }

    var streamDetail: String {
        if isStopping { return "" }
        if starting != nil { return "Kanaal controleren en openen op de Apple TV" }
        if let running {
            return [running.viewers > 0 ? "Speelt op de tv" : "Wacht op de tv", running.quality]
                .compactMap(\.self).joined(separator: " · ")
        }
        return stream == .stopped ? "Dubbelklik op een kanaal om op de tv te kijken" : ""
    }
}
