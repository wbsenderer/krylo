import SwiftUI

/// One limit as a small orbit: the ring and the liquid inside both show what
/// is left, or what is used if that is how it is counted.
struct LimitOrbit: View {
    let left: Int?
    let color: Color
    var size: CGFloat = 44
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        let low = (left ?? 100) <= ClaudeLimits.low
        let shown = left.map { config.limitsAsUsed ? 100 - $0 : $0 }
        ZStack {
            LayerTank(share: Double(shown ?? 0) / 100, color: low ? Look.bad : color)
            Text(verbatim: shown.map(String.init) ?? "—")
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 1.5)
        }
        .frame(width: size, height: size)
    }
}

/// Both limits of the watched profile, under the big orbit. A press opens
/// Claude's own page about them.
struct LimitField: View {
    @ObservedObject var chats: ClaudeChats
    @State private var hovered = false

    var body: some View {
        // The five hours run out by the clock, with nobody reporting it.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Button { chats.openUsage() } label: { content(at: context.date) }
                .buttonStyle(.plain)
                .onHover { hovered = $0 }
                .help(help(at: context.date))
        }
    }

    private func content(at now: Date) -> some View {
        Group {
            if let limits = chats.limits {
                let color = chats.color(of: limits.profile)
                HStack(spacing: 4) {
                    cell(limits.session(at: now), localized("5 Hours"), sessionNote(limits, now), color)
                    cell(limits.week, localized("Week"), weekNote(limits), color)
                }
                .opacity(limits.isStale(at: now) ? 0.5 : 1)
            } else {
                Text(localized("The limits will show once a claude.ai tab has been in the background for a while"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 62)
        .tile(15, selected: hovered)
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func cell(_ left: Int?, _ name: String, _ note: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            LimitOrbit(left: left, color: color, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(verbatim: note)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sessionNote(_ limits: ClaudeLimits, _ now: Date) -> String {
        guard let ends = limits.sessionEnds, ends > now else { return localized("no data") }
        return localized("until %@", ends.formatted(ClaudeLimits.clock))
    }

    private func weekNote(_ limits: ClaudeLimits) -> String {
        guard let day = limits.weekDay else { return localized("left") }
        return day >= 7 ? localized("under 1 d more") : localized("%d d more", 7 - day)
    }

    private func help(at now: Date) -> String {
        guard let limits = chats.limits else { return localized("Open Usage in the browser") }
        let time = limits.at.formatted(date: .omitted, time: .shortened)
        return ConfigStore.shared.limitsAsUsed
            ? localized("Per cent used. Updated at %@", time)
            : localized("Per cent left. Updated at %@", time)
    }
}

/// The profiles and whose limits to watch; adding and leaving are here too.
struct ClaudeProfiles: View {
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    let add: () -> Void
    let done: () -> Void
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localized("Watch the Limits Of"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 6)
                Segments(
                    [false, true], title: { $0 ? localized("Used") : localized("Left") },
                    selection: config.limitsAsUsed
                ) { config.limitsAsUsed = $0 }
            }
            .frame(height: 34)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    ForEach(chats.profiles) { profile in
                        row(profile.name, chats.color(of: profile.id), on: config.claudeLimits == profile.id) {
                            chats.watchLimits(of: profile.id)
                        }
                    }
                    row(localized("Nobody"), Look.text2, on: config.claudeLimits.isEmpty) { chats.watchLimits(of: nil) }
                }
            }
            HStack(spacing: 6) {
                Button(localized("Add a Profile"), action: add)
                    .buttonStyle(PillButtonStyle(height: 30))
                Button(localized("Disconnect")) {
                    chats.disconnect()
                    done()
                }
                .buttonStyle(PillButtonStyle(height: 30))
                Button(agent.isInstalled ? localized("Disconnect Claude Code") : localized("Claude Code in Terminal")) {
                    if agent.isInstalled { agent.uninstall() } else { agent.install() }
                }
                .buttonStyle(PillButtonStyle(height: 30))
                Spacer(minLength: 0)
                Button(localized("Done"), action: done)
                    .buttonStyle(PillButtonStyle(prominent: true, height: 30))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ name: String, _ color: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Circle().fill(color).frame(width: 11, height: 11)
                Text(verbatim: name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Circle()
                    .strokeBorder(on ? accent : Color.white.opacity(0.35), lineWidth: on ? 5.5 : 2)
                    .frame(width: 19, height: 19)
            }
            .padding(.horizontal, 13)
            .frame(height: 38)
            .tile(13, selected: on)
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
