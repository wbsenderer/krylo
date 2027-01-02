import SwiftUI

/// The scheduled power cuts: how long until the next switch in large letters,
/// today as a scale with the hours under it, tomorrow below.
struct PowerPane: View {
    @ObservedObject var power: PowerStore
    @ObservedObject var calendar: CalendarStore
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        // Once a minute for the countdowns; the store itself moves `now` at
        // the moments the state flips.
        TimelineView(.everyMinute) { context in
            let time = max(context.date, power.now)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: PowerWords.headline(power, at: time))
                            .font(.system(size: 25, weight: .bold))
                            .foregroundStyle(.white)
                        Text(verbatim: PowerWords.detail(power, at: time))
                            .font(.system(size: 13.5))
                            .foregroundStyle(Look.text2)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(localized("Queue %@", config.powerQueue))
                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(Look.control))
                        .help(updated)
                    Button { power.refreshNow() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(PillButtonStyle(height: 30, round: true))
                        .disabled(power.loading)
                        .help(localized("Refresh Schedule"))
                }
                if let day = power.day(offset: 0) { today(day, at: time) }
                if let clash = Self.clash(power, calendar, at: time) {
                    HStack(spacing: 9) {
                        Image(systemName: "bolt.slash.fill")
                        Text(localized("%@ at %@ falls into an outage", clash.title, PowerStore.clock.string(from: clash.start)))
                            .lineLimit(1)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(red: 1, green: 0.694, blue: 0.6))
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(red: 0.29, green: 0.13, blue: 0.08))
                    )
                }
                tomorrow
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func today(_ day: PowerStore.Day, at time: Date) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            title(localized("Today"), day: day)
            DayScale(
                outages: day.outages, date: day.date, now: time,
                meetings: calendar.visibleMeetings
                    .map(\.start)
                    .filter { $0 >= day.date && $0 < day.date.addingTimeInterval(86_400) },
                height: 34
            )
            FlowLayout(spacing: 6, lineSpacing: 6) {
                if day.outages.isEmpty {
                    chip(localized("No outages scheduled"), faded: false)
                }
                ForEach(day.outages) { outage in
                    chip(PowerStore.span(outage), faded: outage.end <= time)
                }
            }
        }
        .padding(14)
        .tile(18)
    }

    @ViewBuilder
    private var tomorrow: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let day = power.day(offset: 1) {
                title(localized("Tomorrow"), day: day)
                DayScale(outages: day.outages, date: day.date, height: 20)
            } else {
                Text(localized("No schedule for tomorrow yet"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Look.text2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile(18)
    }

    /// The day, and what it was before the operator changed it: said in the
    /// open, because a tooltip was too easy never to see.
    private func title(_ name: String, day: PowerStore.Day) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: name)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
            if let was = power.previous[day.date] {
                Text(localized("Schedule changed") + ", " + localized("was: %@", Self.list(was)))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.orange)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if day.totalMinutes > 0 {
                Text(localized("%@ without power", SystemPane.duration(day.totalMinutes)))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Look.text2)
                    .fixedSize()
            }
        }
    }

    private func chip(_ text: String, faded: Bool) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(Look.control))
            .opacity(faded ? 0.45 : 1)
    }

    /// The first meeting of today still ahead that the power will miss.
    static func clash(_ power: PowerStore, _ calendar: CalendarStore, at time: Date) -> CalendarStore.Meeting? {
        guard let day = power.day(offset: 0) else { return nil }
        return calendar.visibleMeetings.first { meeting in
            meeting.start > time && day.outages.contains { meeting.start >= $0.start && meeting.start < $0.end }
        }
    }

    private static func list(_ outages: [PowerStore.Outage]) -> String {
        outages.isEmpty
            ? localized("No outages scheduled")
            : outages.map { PowerStore.span($0) }.joined(separator: ", ")
    }

    private var updated: String {
        power.day(offset: 0)?.approvedSince ?? ""
    }
}

/// "Power for another 2 h", "Goes off at 18:00, back at 20:00" — said the same
/// way on the tab, on the home tile and in the folded notch.
@MainActor
enum PowerWords {
    static func headline(_ power: PowerStore, at time: Date) -> String {
        switch power.phase(at: time) {
        case .off(let outage): localized("No power for another %@", left(until: outage.end, from: time))
        case .on(let next?): localized("Power for another %@", left(until: next.start, from: time))
        case .on(nil): localized("No cuts ahead")
        case .unknown:
            power.failed ? localized("Can't reach the schedule site") : localized("No schedule yet")
        }
    }

    static func detail(_ power: PowerStore, at time: Date) -> String {
        switch power.phase(at: time) {
        case .off(let outage):
            return localized("Comes back at %@", PowerStore.clock.string(from: outage.end))
        case .on(let next?):
            let start = PowerStore.clock.string(from: next.start), end = PowerStore.clock.string(from: next.end)
            return PowerStore.calendar.isDate(next.start, inSameDayAs: time)
                ? localized("Goes off at %@, back at %@", start, end)
                : localized("Goes off tomorrow at %@, back at %@", start, end)
        case .on(nil): return localized("The schedule has no more outages")
        case .unknown:
            if power.failed { return localized("It will try again by itself") }
            return power.lastFetched == nil
                ? localized("The schedule is being loaded")
                : localized("No outages have been announced")
        }
    }

    static func left(until end: Date, from time: Date) -> String {
        SystemPane.duration(max(1, Int((end.timeIntervalSince(time) / 60).rounded(.up))))
    }
}
