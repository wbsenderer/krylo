import SwiftUI

/// What the folded notch may show, by importance: the topmost one that is
/// going on right now wins.
enum NotchActivity: String, CaseIterable, Identifiable {
    case agent, timer, music, countdown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agent: "Claude"
        case .timer: localized("Timer and Stopwatch")
        case .music: localized("Music")
        case .countdown: localized("Countdown")
        }
    }

    var symbol: String {
        switch self {
        case .agent: "sparkles"
        case .timer: "timer"
        case .music: "music.note"
        case .countdown: "hourglass"
        }
    }

    /// As arranged, with anything the saved list does not know at the end.
    @MainActor
    static var order: [NotchActivity] {
        var seen = Set<NotchActivity>()
        let saved = ConfigStore.shared.activities.compactMap(NotchActivity.init(rawValue:))
        return (saved + allCases).filter { seen.insert($0).inserted }
    }

    /// Whether the folded notch may show it at all.
    @MainActor
    var isAllowed: Bool { !ConfigStore.shared.activitiesOff.contains(rawValue) }
}

struct ActivityPane: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        ActivityList(
            media: vm.media, timers: vm.timers, countdowns: vm.countdowns, agent: vm.agent, chats: vm.chats,
            fold: { vm.fold() }
        )
    }
}

private struct ActivityList: View {
    @ObservedObject var media: MediaController
    @ObservedObject var timers: TimerStore
    @ObservedObject var countdowns: CountdownStore
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    let fold: () -> Void
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    var body: some View {
        let order = NotchActivity.order
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(localized("Happening Now"))
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white)
                Text(localized("The first line that is on shows in the folded notch"))
                    .font(.system(size: 13))
                    .foregroundStyle(Look.text2)
            }
            ForEach(Array(order.enumerated()), id: \.element) { index, item in
                row(item, at: index, of: order.count)
            }
            Spacer(minLength: 0)
            Button(action: fold) { Text(localized("Fold the Notch and Look")).frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle(height: 34))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(Theme.openAnimation, value: order)
    }

    private func row(_ item: NotchActivity, at index: Int, of count: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol(item))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title(item))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(verbatim: isOn(item) ? state(item) : localized("Not running"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            .opacity(isOn(item) && item.isAllowed ? 1 : 0.5)
            Spacer(minLength: 6)
            Button { move(index, by: -1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .disabled(index == 0)
                .help(localized("Higher"))
            Button { move(index, by: 1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .disabled(index == count - 1)
                .help(localized("Lower"))
            Toggle(isOn: allowed(item)) { EmptyView() }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(accent)
                .help(localized("Show in the folded notch"))
        }
        .padding(.horizontal, 13)
        .frame(height: 46)
        .tile(15)
    }

    private func allowed(_ item: NotchActivity) -> Binding<Bool> {
        Binding(
            get: { item.isAllowed },
            set: { on in
                config.activitiesOff = config.activitiesOff.filter { $0 != item.rawValue } + (on ? [] : [item.rawValue])
            }
        )
    }

    private func move(_ index: Int, by step: Int) {
        var order = NotchActivity.order
        guard order.indices.contains(index), order.indices.contains(index + step) else { return }
        order.swapAt(index, index + step)
        config.activities = order.map(\.rawValue)
    }

    private func isOn(_ item: NotchActivity) -> Bool {
        switch item {
        case .agent: agent.state == .working || agent.state == .asking || chats.working > 0
        case .timer: timers.isCountdownRunning || timers.isStopwatchRunning
        case .music: media.track != nil && media.isPlaying
        case .countdown: countdowns.pinnedItem != nil
        }
    }

    private func title(_ item: NotchActivity) -> String {
        switch item {
        case .timer: timers.isStopwatchRunning ? TimerStore.Phase.stopwatch.title : timers.phase.title
        case .countdown: countdowns.pinnedItem?.title ?? item.title
        default: item.title
        }
    }

    private func symbol(_ item: NotchActivity) -> String {
        item == .countdown ? countdowns.pinnedItem?.symbol ?? item.symbol : item.symbol
    }

    private func state(_ item: NotchActivity) -> String {
        switch item {
        case .agent:
            let titles = chats.list.filter { $0.state == .working }.map(\.title)
            return titles.isEmpty ? agent.log.last?.text ?? localized("Working") : titles.joined(separator: ", ")
        case .timer:
            if timers.isStopwatchRunning { return localized("Stopwatch is running") }
            return timers.endsAt.map { localized("Until %@", NotchDates.time.string(from: $0)) } ?? ""
        case .music:
            guard let track = media.track else { return "" }
            return track.artist.isEmpty ? track.title : track.title + ", " + track.artist
        case .countdown: return localized("Pinned in the notch")
        }
    }
}
