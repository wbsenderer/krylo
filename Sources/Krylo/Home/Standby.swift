import SwiftUI

/// What the folded notch shows when nothing is going on.
enum Standby: String, CaseIterable, Identifiable {
    case off, clock, date, weather, events, tasks, cpu, memory, battery, power, finance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: localized("Nothing")
        case .clock: localized("Date and Time")
        case .date: localized("Date")
        case .weather: localized("Weather")
        case .events: localized("Next Meeting")
        case .tasks: localized("Tasks")
        case .cpu: localized("Processor")
        case .memory: localized("Memory")
        case .battery: localized("Battery")
        case .power: localized("Power")
        case .finance: localized("Quote")
        }
    }

    var symbol: String {
        switch self {
        case .off: "moon.zzz"
        case .clock: "clock"
        case .date: "calendar.badge.clock"
        case .weather: "cloud.sun.fill"
        case .events: "calendar"
        case .tasks: "checklist"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.75percent"
        case .power: "bolt.fill"
        case .finance: "chart.line.uptrend.xyaxis"
        }
    }

    @MainActor
    static var current: Standby { Standby(rawValue: ConfigStore.shared.standby) ?? .clock }
}

/// The two halves of a standby display: the left and the right of the notch.
/// Each store is watched only by the view that shows it.
struct StandbyWing: View {
    enum Side { case left, right }

    let kind: Standby
    let side: Side
    let vm: NotchViewModel

    var body: some View {
        switch kind {
        case .off: EmptyView()
        case .clock:
            TimelineView(.everyMinute) { context in
                if side == .left {
                    WingText(NotchDates.short.string(from: context.date).tidyDate)
                } else {
                    WingText(NotchDates.time.string(from: context.date))
                }
            }
        case .date:
            TimelineView(.everyMinute) { context in
                WingText((side == .left ? NotchDates.weekday : NotchDates.day).string(from: context.date).tidyDate)
            }
        case .weather: WeatherWing(weather: vm.weather, side: side)
        case .events: MeetingWing(calendar: vm.calendar, side: side)
        case .tasks: TasksWing(tasks: vm.tasks, side: side)
        case .cpu, .memory, .battery: LoadWing(kind: kind, monitor: vm.system, side: side)
        case .power: PowerWing(power: vm.power, side: side)
        case .finance: FinanceWing(finance: vm.finance, side: side)
        }
    }
}

@MainActor
enum NotchDates {
    /// The Mac's own time zone — unlike `PowerStore.clock`, which is always
    /// Ukraine's.
    static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    static let short = make("EEEd")
    static let weekday = make("EEE")
    static let day = make("dMMM")

    private static func make(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }
}

extension String {
    /// "чт, 10" → "Чт 10".
    var tidyDate: String {
        replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "").sentenceCased
    }
}

struct WingText: View {
    let text: String
    var color: Color

    init(_ text: String, color: Color = Color.white.opacity(0.88)) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

struct WingSymbol: View {
    let name: String
    var color: Color = Color.white.opacity(0.88)

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(color)
    }
}

private struct WeatherWing: View {
    @ObservedObject var weather: WeatherStore
    let side: StandbyWing.Side

    var body: some View {
        if side == .left {
            Image(systemName: WeatherStore.symbol(weather.code))
                .font(.system(size: 13, weight: .semibold))
                .symbolRenderingMode(.multicolor)
        } else {
            WingText(weather.temperature.map(WeatherStore.degrees) ?? "—")
        }
    }
}

private struct MeetingWing: View {
    @ObservedObject var calendar: CalendarStore
    let side: StandbyWing.Side

    var body: some View {
        if side == .left {
            WingSymbol(name: "calendar", color: Look.sky)
        } else {
            WingText(calendar.next.map { NotchDates.time.string(from: $0.start) } ?? "—")
        }
    }
}

private struct TasksWing: View {
    @ObservedObject var tasks: TaskStore
    let side: StandbyWing.Side

    var body: some View {
        if side == .left {
            WingSymbol(name: "checklist", color: Look.mint)
        } else {
            WingText("\(tasks.left)")
        }
    }
}

private struct LoadWing: View {
    let kind: Standby
    @ObservedObject var monitor: SystemMonitor
    let side: StandbyWing.Side

    var body: some View {
        if side == .left {
            WingSymbol(name: kind.symbol)
        } else {
            WingText(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
        }
    }

    private var value: Double? {
        switch kind {
        case .cpu: monitor.cpu
        case .memory: monitor.memoryTotal > 0 ? Double(monitor.memoryUsed) / Double(monitor.memoryTotal) : nil
        default: monitor.battery.map { Double($0.percent) / 100 }
        }
    }
}

private struct PowerWing: View {
    @ObservedObject var power: PowerStore
    let side: StandbyWing.Side

    var body: some View {
        switch power.phase(at: max(Date(), power.now)) {
        case .off(let outage):
            if side == .left {
                WingSymbol(name: "bolt.slash.fill", color: Look.bad)
            } else {
                WingText(PowerStore.clock.string(from: outage.end), color: Look.good)
            }
        case .on(let next):
            if side == .left {
                WingSymbol(name: "bolt.fill", color: Look.good)
            } else {
                WingText(next.map { PowerStore.clock.string(from: $0.start) } ?? "—")
            }
        case .unknown:
            if side == .left { WingSymbol(name: "bolt.fill", color: Look.text2) } else { WingText("—") }
        }
    }
}

private struct FinanceWing: View {
    @ObservedObject var finance: FinanceStore
    let side: StandbyWing.Side
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        let asset = finance.assets.first { $0.symbol == config.financePin } ?? finance.assets.first
        let quote = asset.flatMap { finance.quotes[$0.symbol] }
        if side == .left {
            WingText(asset?.short ?? "—")
        } else {
            WingText(
                quote.map(FinanceStore.change)?.replacingOccurrences(of: " %", with: "%") ?? "—",
                color: (quote?.change ?? 0) >= 0 ? Look.good : Look.bad
            )
        }
    }
}
