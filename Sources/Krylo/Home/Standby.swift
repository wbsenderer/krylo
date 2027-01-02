import SwiftUI

/// What the folded notch shows when nothing is going on: a ready pair, or two
/// halves of one's own.
enum Standby: String, CaseIterable, Identifiable {
    case custom, off, dateTime, clock, time, seconds, date, weekday, week
    case weather, events, tasks, countdown, cpu, memory, battery, network, power, finance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: localized("Nothing")
        case .clock: localized("Weekday and Time")
        case .dateTime: localized("Date and Time")
        case .time: localized("Only the Time")
        case .seconds: localized("With Seconds")
        case .date: localized("Date")
        case .weekday: localized("Weekday and Date")
        case .week: localized("Week Number")
        case .weather: localized("Weather")
        case .events: localized("Next Meeting")
        case .tasks: localized("Tasks")
        case .countdown: localized("Countdown")
        case .cpu: localized("Processor")
        case .memory: localized("Memory")
        case .battery: localized("Battery")
        case .network: localized("Network")
        case .power: localized("Power")
        case .finance: localized("Quote")
        case .custom: localized("Your Own")
        }
    }

    /// Left and right.
    @MainActor
    var items: (left: StandbyItem, right: StandbyItem) {
        switch self {
        case .off: (.none, .none)
        case .clock: (.weekdayDate, .time)
        case .dateTime: (.date, .time)
        case .time: (.none, .time)
        case .seconds: (.date, .seconds)
        case .date: (.none, .longDate)
        case .weekday: (.weekday, .date)
        case .week: (.date, .week)
        case .weather: (.none, .weather)
        case .events: (.none, .meeting)
        case .tasks: (.none, .tasks)
        case .countdown: (.none, .countdown)
        case .cpu: (.none, .cpu)
        case .memory: (.none, .memory)
        case .battery: (.none, .battery)
        case .network: (.none, .network)
        case .power: (.none, .power)
        case .finance: (.none, .finance)
        case .custom:
            (
                StandbyItem(rawValue: ConfigStore.shared.standbyLeft) ?? .date,
                StandbyItem(rawValue: ConfigStore.shared.standbyRight) ?? .time
            )
        }
    }

    /// Room for a lone sign.
    static let sign: CGFloat = 36

    /// Room on each side of the cutout, each as wide as what stands there.
    @MainActor
    var wings: (left: CGFloat, right: CGFloat) {
        switch self {
        // The sign stands on the left and the value on the right.
        case .time, .weather, .events, .tasks, .cpu, .memory, .battery: (Self.sign, 54)
        case .date: (Self.sign, StandbyItem.longDate.width)
        case .countdown, .network, .power: (Self.sign, 82)
        case .finance: (82, 82)
        default: (items.left.width, items.right.width)
        }
    }

    @MainActor
    static var current: Standby { Standby(rawValue: ConfigStore.shared.standby) ?? .clock }

    /// Whether any of these is on display, and so has to be kept fresh.
    @MainActor
    static func shows(_ wanted: StandbyItem...) -> Bool {
        let now = current.items
        return wanted.contains(now.left) || wanted.contains(now.right)
    }
}

/// One half of the display.
enum StandbyItem: String, CaseIterable, Identifiable {
    case none, time, seconds, date, numbers, longDate, weekday, weekdayDate, week
    case weather, meeting, tasks, countdown, cpu, memory, battery, network, power, finance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: localized("Nothing")
        case .time: localized("Time")
        case .seconds: localized("With Seconds")
        case .date: localized("Date")
        case .numbers: localized("In Numbers")
        case .longDate: localized("Full Date")
        case .weekday: localized("Weekday")
        case .weekdayDate: localized("Weekday and Date")
        case .week: localized("Week Number")
        case .weather: localized("Weather")
        case .meeting: localized("Next Meeting")
        case .tasks: localized("Tasks")
        case .countdown: localized("Countdown")
        case .cpu: localized("Processor")
        case .memory: localized("Memory")
        case .battery: localized("Battery")
        case .network: localized("Network")
        case .power: localized("Power")
        case .finance: localized("Quote")
        }
    }

    var width: CGFloat {
        switch self {
        case .none: 12
        case .time: 54
        case .date, .numbers, .tasks: 60
        case .weather, .meeting, .cpu, .memory, .battery: 70
        case .week, .longDate, .seconds: 76
        default: 82
        }
    }
}

/// The two halves of a standby display: the left and the right of the notch.
struct StandbyWing: View {
    enum Side { case left, right }

    let kind: Standby
    let side: Side
    let vm: NotchViewModel

    var body: some View {
        switch kind {
        case .off: EmptyView()
        case .time:
            if side == .left { WingSymbol(name: "clock") } else { half }
        case .date:
            if side == .left { WingSymbol(name: "calendar") } else { half }
        // Here the sign and the value stand on different sides of the notch.
        case .weather: WeatherWing(weather: vm.weather, side: side)
        case .events: MeetingWing(calendar: vm.calendar, side: side)
        case .tasks: TasksWing(tasks: vm.tasks, side: side)
        case .countdown: CountdownWing(countdowns: vm.countdowns, side: side)
        case .cpu: LoadWing(kind: .cpu, monitor: vm.system, side: side)
        case .memory: LoadWing(kind: .memory, monitor: vm.system, side: side)
        case .battery: LoadWing(kind: .battery, monitor: vm.system, side: side)
        case .network: LoadWing(kind: .network, monitor: vm.system, side: side)
        case .power: PowerWing(power: vm.power, side: side)
        case .finance: FinanceWing(finance: vm.finance, side: side)
        case .clock, .dateTime, .seconds, .weekday, .week, .custom: half
        }
    }

    private var half: some View {
        StandbyHalf(item: side == .left ? kind.items.left : kind.items.right, vm: vm)
    }
}

/// One half on its own: the sign beside the value. Each store is watched only
/// by the view that shows it.
struct StandbyHalf: View {
    let item: StandbyItem
    let vm: NotchViewModel

    var body: some View {
        switch item {
        case .none: EmptyView()
        case .time: minute { NotchDates.time.string(from: $0) }
        case .seconds:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                WingText(NotchDates.seconds.string(from: context.date))
            }
        case .date: minute { NotchDates.plain(NotchDates.date, $0) }
        case .numbers: minute { NotchDates.numbers.string(from: $0) }
        case .longDate: minute { NotchDates.day.string(from: $0) }
        case .weekday: minute { NotchDates.weekday.string(from: $0).localizedCapitalized }
        case .weekdayDate: minute { NotchDates.plain(NotchDates.short, $0) }
        case .week: minute { localized("Week %d", Calendar.current.component(.weekOfYear, from: $0)) }
        case .weather:
            pair { WeatherWing(weather: vm.weather, side: $0) }
        case .meeting:
            pair { MeetingWing(calendar: vm.calendar, side: $0) }
        case .tasks:
            pair { TasksWing(tasks: vm.tasks, side: $0) }
        case .countdown:
            pair { CountdownWing(countdowns: vm.countdowns, side: $0) }
        case .cpu:
            pair { LoadWing(kind: .cpu, monitor: vm.system, side: $0) }
        case .memory:
            pair { LoadWing(kind: .memory, monitor: vm.system, side: $0) }
        case .battery:
            pair { LoadWing(kind: .battery, monitor: vm.system, side: $0) }
        case .network:
            pair { LoadWing(kind: .network, monitor: vm.system, side: $0) }
        case .power:
            pair { PowerWing(power: vm.power, side: $0) }
        case .finance:
            FinanceWing(finance: vm.finance, side: .right)
        }
    }

    private func minute(_ text: @escaping (Date) -> String) -> some View {
        TimelineView(.everyMinute) { context in WingText(text(context.date)) }
    }

    private func pair<Wing: View>(@ViewBuilder _ wing: (StandbyWing.Side) -> Wing) -> some View {
        HStack(spacing: 4) {
            wing(.left)
            wing(.right)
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
    static let seconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
    static let numbers: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM"
        return formatter
    }()
    static let short = make("EEEdMMM")
    static let date = make("dMMM")
    static let weekday = make("EEEE")
    static let day = make("dMMMM")

    /// "2 янв", without the full stop some languages put after a cut month.
    static func plain(_ formatter: DateFormatter, _ date: Date) -> String {
        formatter.string(from: date).replacingOccurrences(of: ".", with: "")
    }

    private static func make(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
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
            Image(systemName: WeatherStore.symbol(weather.code, night: weather.isNight))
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
            WingSymbol(name: "calendar")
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
            WingSymbol(name: "checkmark", color: Look.mint)
        } else {
            WingText("\(tasks.left)")
        }
    }
}

/// The pinned countdown, or else the nearest one.
private struct CountdownWing: View {
    @ObservedObject var countdowns: CountdownStore
    let side: StandbyWing.Side

    var body: some View {
        let item = countdowns.pinnedItem ?? countdowns.items.min { $0.remaining() < $1.remaining() }
        if side == .left {
            WingSymbol(name: item?.symbol ?? "hourglass", color: item.flatMap { Color(hex: $0.color) } ?? Look.text2)
        } else if let item {
            let days = item.remaining() >= 86_400
            TimelineView(.periodic(from: .now, by: days ? 60 : 1)) { context in
                let left = item.remaining(at: context.date)
                WingText(days ? localized("%d d", Int(left) / 86_400) : TimerStore.clock(left, countdown: true))
            }
        } else {
            WingText("—")
        }
    }
}

private struct LoadWing: View {
    enum Kind { case cpu, memory, battery, network }

    let kind: Kind
    @ObservedObject var monitor: SystemMonitor
    let side: StandbyWing.Side

    var body: some View {
        if side == .left { WingSymbol(name: symbol, color: tint) } else { WingText(text) }
    }

    private var symbol: String {
        switch kind {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.75percent"
        case .network: "arrow.down"
        }
    }

    private var tint: Color {
        switch kind {
        case .cpu: Color(red: 1, green: 0.54, blue: 0.45)
        case .memory: Color(red: 0.79, green: 0.65, blue: 1)
        case .battery: Color(red: 0.65, green: 0.86, blue: 0.42)
        case .network: Look.sky
        }
    }

    private var text: String {
        let share: Double? = switch kind {
        case .cpu: monitor.cpu
        case .memory: monitor.memoryTotal > 0 ? Double(monitor.memoryUsed) / Double(monitor.memoryTotal) : nil
        case .battery: monitor.battery.map { Double($0.percent) / 100 }
        case .network: nil
        }
        if kind == .network { return SystemPane.speed(monitor.download) }
        return share.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
    }
}

private struct PowerWing: View {
    @ObservedObject var power: PowerStore
    let side: StandbyWing.Side
    @Environment(\.krAccent) private var accent

    var body: some View {
        // How long until it flips, by the minute.
        TimelineView(.everyMinute) { context in
            let now = max(context.date, power.now)
            switch power.phase(at: now) {
            case .off(let outage):
                if side == .left {
                    WingSymbol(name: "bolt.slash.fill", color: Look.bad)
                } else {
                    WingText(PowerWords.left(until: outage.end, from: now))
                }
            case .on(let next):
                if side == .left {
                    WingSymbol(name: "bolt.fill", color: accent)
                } else {
                    WingText(next.map { PowerWords.left(until: $0.start, from: now) } ?? "—")
                }
            case .unknown:
                if side == .left { WingSymbol(name: "bolt.fill", color: Look.text2) } else { WingText("—") }
            }
        }
    }
}

private struct FinanceWing: View {
    @ObservedObject var finance: FinanceStore
    let side: StandbyWing.Side
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        let asset = finance.shown.first { $0.symbol == config.financePin } ?? finance.shown.first
        let quote = asset.flatMap { finance.quotes[$0.symbol] }
        if side == .left {
            WingText(asset?.title ?? "—")
        } else {
            WingText(quote.map(FinanceStore.price) ?? "—")
        }
    }
}
