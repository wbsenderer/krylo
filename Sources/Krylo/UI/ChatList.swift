import SwiftUI

/// The chats themselves. A press on one opens it in its own profile's window.
struct ChatList: View {
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    let setUp: () -> Void
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading
            HStack(spacing: 16) {
                if config.claudeLimits.isEmpty {
                    orbits(core: 50).frame(width: 172)
                } else {
                    VStack(spacing: 7) {
                        orbits(core: 38)
                        LimitField(chats: chats)
                    }
                    .frame(width: 236)
                }
                if chats.list.isEmpty && !codeIsBusy { empty } else { rows }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(Theme.openAnimation, value: chats.list)
    }

    /// A ring per profile; those at work go round, the number is how many.
    private func orbits(core: CGFloat) -> some View {
        ZStack {
            LayerOrbits(rings: chats.rings.isEmpty ? [OrbitRing(color: .white, planets: 0)] : chats.rings)
            Circle().fill(Look.tile).frame(width: core, height: core)
            if chats.working > 0 {
                Text(verbatim: "\(chats.working)")
                    .font(.system(size: core * 0.4, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            } else {
                Image(systemName: chats.waiting > 0 ? "checkmark" : "moon.zzz.fill")
                    .font(.system(size: core * 0.32, weight: .semibold))
                    .foregroundStyle(Look.text2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .help(localized("Chats at work: %d", chats.working))
    }

    private var rows: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 6) {
                if codeIsBusy { codeRow }
                ForEach(chats.list) { chat in
                    ChatRow(
                        chat: chat, color: chats.color(of: chat.profile),
                        profile: severalProfiles ? name(chat.profile) : nil
                    ) {
                        chats.open(chat)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private var severalProfiles: Bool { chats.profiles.count > 1 }
    private func name(_ id: String) -> String { chats.profiles.first { $0.id == id }?.name ?? "" }
    private var codeIsBusy: Bool { agent.isInstalled && agent.state != .idle }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(verbatim: "Claude")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            Spacer(minLength: 6)
            ForEach(chats.profiles) { profile in
                let asleep = profile.tabs == 0 || profile.goneSince != nil
                HStack(spacing: 6) {
                    Circle()
                        .strokeBorder(chats.color(of: profile.id), lineWidth: asleep ? 1.5 : 5)
                        .frame(width: 9, height: 9)
                    Text(verbatim: profile.name).lineLimit(1)
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(asleep ? Look.text2 : Color.white)
                .help(asleep
                    ? localized("No claude.ai tab is open in this profile, so its chats cannot be seen")
                    : localized("This profile's chats are seen"))
            }
            Button(action: setUp) { Image(systemName: "gearshape.fill") }
                .buttonStyle(PillButtonStyle(height: 28, round: true))
                .help(localized("Profiles and Connection"))
        }
    }

    private var empty: some View {
        VStack(spacing: 5) {
            Text(verbatim: emptyTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Text(verbatim: emptyHint)
                .font(.system(size: 13))
                .foregroundStyle(Look.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tile(18)
    }

    private var emptyTitle: String {
        if chats.profiles.isEmpty { return localized("The browser is not here yet") }
        if chats.profiles.allSatisfy({ $0.tabs == 0 }) { return localized("No claude.ai tab is open") }
        return localized("All chats are quiet")
    }

    private var emptyHint: String {
        if let problem = chats.problem { return problem }
        if chats.profiles.isEmpty { return localized("Chrome connects by itself within half a minute of being opened") }
        if chats.profiles.allSatisfy({ $0.tabs == 0 }) {
            return localized("One open tab in each profile is enough, any chat in it")
        }
        return localized("A chat appears here when Claude starts working in it")
    }

    private var codeRow: some View {
        HStack(spacing: 12) {
            LiveEqualizer(isPlaying: agent.state == .working, color: accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Claude Code")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(verbatim: agent.log.last?.text ?? agent.project)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            Spacer(minLength: 6)
        }
        .padding(.horizontal, 13)
        .frame(height: 46)
        .tile(15)
    }
}

private struct ChatRow: View {
    let chat: ClaudeChat
    let color: Color
    /// nil when there is only one and its name would say nothing.
    let profile: String?
    let open: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                mark.frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: chat.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                    // Minutes do not need a tick every second.
                    TimelineView(.periodic(from: .now, by: 20)) { context in
                        Text(verbatim: line(at: context.date))
                            .font(.system(size: 12.5))
                            .foregroundStyle(chat.state == .asks ? color : Look.text2)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 6)
                if let profile {
                    Text(verbatim: profile)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Look.text2)
                        .lineLimit(1)
                }
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(hovered ? Color.white : Look.text2)
            }
            .padding(.horizontal, 13)
            .frame(height: 46)
            .tile(15, selected: hovered)
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(localized("Open this chat in the browser"))
    }

    @ViewBuilder
    private var mark: some View {
        switch chat.state {
        case .working: Circle().strokeBorder(color, lineWidth: 2).frame(width: 12, height: 12)
        case .answered: Circle().fill(color).frame(width: 12, height: 12)
        case .asks:
            Image(systemName: "questionmark.bubble.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(color)
        }
    }

    private func line(at now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(chat.since) / 60)
        let time = minutes < 60 ? localized("%d min", minutes) : localized("%d h", minutes / 60)
        switch chat.state {
        case .asks: return localized("Waits for your answer")
        case .working: return minutes < 1 ? localized("Working") : localized("Working for %@", time)
        case .answered:
            // Found already answered: nobody knows when.
            if !chat.fresh { return localized("Not read yet") }
            return minutes < 1 ? localized("Answered just now") : localized("Answered %@ ago", time)
        }
    }
}

/// Adding the extension, step by step. Chrome lets nobody do it but a person.
struct ClaudeSetup: View {
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    let done: () -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                step(1, localized("Open the extensions page in Chrome")) {
                    Button(localized("Open")) { ClaudeExtension.openBrowserPage() }
                        .buttonStyle(PillButtonStyle(height: 29))
                        .help(localized("If it does not open, the address is already copied: paste it into Chrome"))
                }
                step(2, localized("Turn on Developer mode, top right")) { EmptyView() }
                step(3, localized("Drag Krylo's folder onto that page")) {
                    Button(localized("Show the Folder")) { ClaudeExtension.showFolder() }
                        .buttonStyle(PillButtonStyle(height: 29))
                }
                step(4, localized("Repeat in every profile, and keep a claude.ai tab open in each")) { EmptyView() }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tile(18)
            VStack(alignment: .leading, spacing: 9) {
                connected
                Spacer(minLength: 0)
                Button(agent.isInstalled ? localized("Disconnect Claude Code") : localized("Claude Code in Terminal")) {
                    if agent.isInstalled { agent.uninstall() } else { agent.install() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Look.text2)
                HStack(spacing: 6) {
                    Button(localized("Disconnect")) {
                        chats.disconnect()
                        done()
                    }
                    .buttonStyle(PillButtonStyle(height: 30))
                    Button(localized("Done")) { done() }
                        .buttonStyle(PillButtonStyle(prominent: true, height: 30))
                        .disabled(chats.profiles.isEmpty && !ConfigStore.shared.claudeMet)
                }
            }
            .frame(width: 196, alignment: .leading)
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var connected: some View {
        Text(localized("Connected Profiles"))
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(.white)
        if let problem = chats.problem {
            Text(verbatim: problem)
                .font(.system(size: 12.5))
                .foregroundStyle(Look.bad)
        } else if chats.profiles.isEmpty {
            Text(localized("None yet. They appear here by themselves."))
                .font(.system(size: 12.5))
                .foregroundStyle(Look.text2)
        } else {
            ForEach(chats.profiles.prefix(4)) { profile in
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Look.good)
                    Text(verbatim: profile.name).foregroundStyle(.white).lineLimit(1)
                }
                .font(.system(size: 13, weight: .medium))
            }
        }
    }

    private func step(_ number: Int, _ text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 11) {
            Text(verbatim: "\(number)")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(accent)
                .frame(width: 24, height: 24)
                .background(Circle().fill(accent.opacity(0.18)))
            Text(verbatim: text)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            action()
        }
        .frame(maxHeight: .infinity)
    }
}
