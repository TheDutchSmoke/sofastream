import AppKit
import SofaStreamKit
import SwiftUI

/// Like `.plain`, but a row that cannot be clicked stays readable. The channel on TV is one of those.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct ChannelRow: View {
    let channel: Channel
    let isOnTV: Bool
    let isStarting: Bool
    let canWatch: Bool
    let watch: () -> Void
    let toggleStar: () -> Void

    @State private var isHovering = false

    private var isPlayable: Bool { channel.live != nil && canWatch && !isOnTV }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: watch) { content }
                .buttonStyle(RowButtonStyle())
                .disabled(!isPlayable)
                .accessibilityHint(isPlayable ? "Speelt dit kanaal op de Apple TV" : "")
            Button(channel.isStarred ? "Haal ster weg" : "Geef ster", systemImage: channel.isStarred ? "star.fill" : "star",
                   action: toggleStar)
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .foregroundStyle(channel.isStarred ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
                .help(channel.isStarred ? "Haal de ster weg" : "Zet bovenaan met een ster")
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(background, in: .rect(cornerRadius: 8))
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("Kijk op tv", action: watch).disabled(!isPlayable)
            Button(channel.isStarred ? "Haal ster weg" : "Geef ster", action: toggleStar)
            Button("Open op twitch.tv") {
                if let url = URL(string: "https://www.twitch.tv/\(channel.login)") { NSWorkspace.shared.open(url) }
            }
        }
    }

    private var background: AnyShapeStyle {
        if isOnTV { return AnyShapeStyle(.green.opacity(0.14)) }
        return isHovering && isPlayable ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)
    }

    private var content: some View {
        HStack(spacing: 10) {
            avatar
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(channel.name).fontWeight(.semibold)
                    if isOnTV { Text("OP TV").font(.caption2.weight(.bold)).foregroundStyle(.green) }
                }
                if let live = channel.live {
                    Text(summary(of: live)).font(.callout)
                    if let title = live.title, !title.isEmpty {
                        Text(title).font(.caption).foregroundStyle(.secondary).help(title)
                    }
                } else if channel.details.state == .missing {
                    Text("Bestaat niet (meer) op Twitch").font(.callout).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            if isStarting {
                ProgressView().controlSize(.small)
            } else if let viewers = channel.live?.viewers {
                Label(viewers.formatted(.number.locale(.dutch)), systemImage: isHovering && isPlayable ? "play.tv" : "person.fill")
                    .labelStyle(.titleAndIcon).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityLabel("\(viewers) kijkers")
            }
        }
        .contentShape(.rect)
    }

    private func summary(of live: LiveInfo) -> String {
        [live.game, live.startedAt.flatMap { Display.uptime(since: $0) }].compactMap(\.self).joined(separator: " · ")
    }

    private var avatar: some View {
        AsyncImage(url: channel.details.avatar) { $0.resizable() } placeholder: {
            Circle().fill(.quaternary).overlay { Text(channel.login.prefix(1).uppercased()).foregroundStyle(.secondary) }
        }
        .frame(width: channel.live == nil ? 24 : 38, height: channel.live == nil ? 24 : 38)
        .clipShape(.circle)
        .saturation(channel.live == nil ? 0 : 1)
        .accessibilityHidden(true)
    }
}
