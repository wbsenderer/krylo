import SwiftUI

/// What the folded notch may show, by importance: the topmost one that is
/// going on right now wins.
enum NotchActivity: String, CaseIterable, Identifiable {
    case agent, timer, music, countdown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agent: "Claude Code"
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
}

struct ActivityPane: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        ActivityList(
            media: vm.media, timers: vm.timers, countdowns: vm.countdowns, agent: vm.agent
        )
    }
}

private struct ActivityList: View {
    @ObservedObject var media: MediaController
    @ObservedObject var timers: TimerStore
    @ObservedObject var countdowns: CountdownStore
    @ObservedObject var agent: AgentBridge
    @ObservedObject private var config = ConfigStore.shared
    @State private var target: NotchActivity?
    @Environment(\.krAccent) private var accent

    var body: some View {
        let order = NotchActivity.order
        let leader = order.first { isOn($0) }
        VStack(alignment: .leading, spacing: 8) {
            Text(localized("The topmost one that is on shows in the folded notch. Drag to rearrange."))
                .font(.system(size: 12.5))
                .foregroundStyle(Look.text2)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(order) { item in
                row(item, leads: item == leader)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(Theme.openAnimation, value: order)
    }

    private func row(_ item: NotchActivity, leads: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Look.text2)
            Image(systemName: item.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isOn(item) ? accent : Look.text2)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(verbatim: state(item))
                    .font(.system(size: 12))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            if leads {
                Text(localized("In the notch now"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 48)
        .tile(14, selected: target == item)
        .contentShape(Rectangle())
        .draggable(item.rawValue)
        .dropDestination(for: String.self) { items, _ in
            target = nil
            guard let raw = items.first, let moved = NotchActivity(rawValue: raw) else { return false }
            move(moved, to: item)
            return true
        } isTargeted: { over in
            if over { target = item } else if target == item { target = nil }
        }
    }

    private func move(_ item: NotchActivity, to anchor: NotchActivity) {
        var order = NotchActivity.order
        guard item != anchor, let from = order.firstIndex(of: item), let to = order.firstIndex(of: anchor) else { return }
        order.remove(at: from)
        order.insert(item, at: min(to, order.count))
        config.activities = order.map(\.rawValue)
    }

    private func isOn(_ item: NotchActivity) -> Bool {
        switch item {
        case .agent: agent.state == .working || agent.state == .asking
        case .timer: timers.isCountdownRunning || timers.isStopwatchRunning
        case .music: media.track != nil && media.isPlaying
        case .countdown: countdowns.pinnedItem != nil
        }
    }

    private func state(_ item: NotchActivity) -> String {
        switch item {
        case .agent:
            if !agent.isInstalled { return localized("Not connected") }
            return agent.log.last?.text ?? localized("Quiet")
        case .timer:
            if timers.isStopwatchRunning { return localized("Stopwatch is running") }
            return timers.isCountdownRunning ? timers.phase.title : localized("Not running")
        case .music:
            guard let track = media.track else { return localized("Nothing is playing") }
            return track.artist.isEmpty ? track.title : track.title + " · " + track.artist
        case .countdown:
            return countdowns.pinnedItem?.title ?? localized("Pin a countdown to see it here")
        }
    }
}
