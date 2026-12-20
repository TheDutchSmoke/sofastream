import SofaStreamMac
import SwiftUI

/// The bar at the top: what the TV gets now, and the stop button.
struct StreamBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(1)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if canStop {
                // While something plays, `tv stop` ends that too, so then it is not just a cancel.
                Button(running == nil && model.starting != nil ? "Annuleer" : "Stop", systemImage: "stop.fill") {
                    Task { await model.stop() }
                }
                .disabled(model.isStopping)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 54)
        .background(model.onTV == nil ? AnyShapeStyle(.clear) : AnyShapeStyle(.green.opacity(0.14)))
    }

    private var running: StreamStatus.Running? {
        if case .running(let running) = model.stream { return running }
        return nil
    }

    private var canStop: Bool { model.tv != nil && (running != nil || model.starting != nil) }

    private var title: String {
        if model.isStopping { return "Stoppen…" }
        if let login = model.starting { return "\(model.name(of: login)) openen…" }
        if let next = running?.pending { return "Wisselen naar \(model.name(of: next))…" }
        if let running { return running.channel.map(model.name) ?? "Stream start…" }
        return model.stream == .unknown ? "Streamstatus onbekend" : "Geen stream"
    }

    private var subtitle: String? {
        if model.isStopping { return nil }
        if model.starting != nil { return "Kanaal controleren en openen op de Apple TV" }
        if let running {
            return [running.viewers > 0 ? "Speelt op de tv" : "Wacht op de tv", running.quality].compactMap(\.self).joined(separator: " · ")
        }
        return model.stream == .stopped ? "Klik op een kanaal om op de tv te kijken" : nil
    }

    @ViewBuilder
    private var icon: some View {
        if model.starting != nil || model.isStopping || running?.pending != nil {
            ProgressView().controlSize(.small)
        } else if model.onTV != nil {
            Image(systemName: "play.tv.fill").font(.title2).foregroundStyle(.green)
        } else {
            Image(systemName: "tv").font(.title2).foregroundStyle(.secondary)
        }
    }
}
