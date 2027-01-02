import SwiftUI

/// Choosing a day and an hour in place: quick days, a month, a clock. Inside
/// the panel rather than in a window of its own, which would fold it.
struct MomentPicker: View {
    @Binding var moment: Date
    /// Stands over the right column.
    let head: AnyView
    @State private var month = Date()
    @Environment(\.krAccent) private var accent

    private static let hours = [10, 12, 15, 18]
    private var calendar: Calendar { .current }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            grid.frame(width: 262)
            VStack(alignment: .leading, spacing: 10) {
                head
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(Self.quickDays(from: Date(), calendar: calendar)) { day in quick(day) }
                }
                clock
                HStack(spacing: 6) {
                    ForEach(Self.hours, id: \.self) { hour in
                        let on = calendar.component(.hour, from: moment) == hour
                            && calendar.component(.minute, from: moment) == 0
                        Button(String(format: "%d:00", hour)) { set(hour: hour, minute: 0) }
                            .buttonStyle(PillButtonStyle(prominent: on, height: 28))
                    }
                }
            }
        }
        .onAppear { month = moment }
    }

    // MARK: - Days

    struct QuickDay: Identifiable {
        let title: String
        let date: Date
        var id: String { title }
    }

    static func quickDays(from now: Date, calendar: Calendar) -> [QuickDay] {
        let today = calendar.startOfDay(for: now)
        func after(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: today) ?? today }
        // Monday is 2; on a Monday, the next one.
        let toMonday = (2 - calendar.component(.weekday, from: today) + 7) % 7
        return [
            QuickDay(title: localized("Today"), date: today),
            QuickDay(title: localized("Tomorrow"), date: after(1)),
            QuickDay(title: localized("On Monday"), date: after(toMonday == 0 ? 7 : toMonday)),
            QuickDay(title: localized("In a Week"), date: after(7)),
        ]
    }

    private func quick(_ day: QuickDay) -> some View {
        let on = calendar.isDate(day.date, inSameDayAs: moment)
        return Button { set(day: day.date) } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: day.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(on ? accent : Color.white)
                Text(verbatim: NotchDates.plain(NotchDates.short, day.date))
                    .font(.system(size: 12))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(on ? accent.opacity(0.2) : Look.control.opacity(0.6))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var grid: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Text(verbatim: CalendarBoard.monthName.string(from: month).sentenceCased)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                turn("chevron.left", -1).help(localized("Earlier"))
                turn("chevron.right", 1).help(localized("Later"))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(CalendarBoard.weekdays, id: \.self) { name in
                    Text(verbatim: name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Look.text2)
                        .frame(height: 17)
                }
                ForEach(Self.days(of: month, calendar: calendar), id: \.self) { date in day(date) }
            }
        }
    }

    private func turn(_ symbol: String, _ step: Int) -> some View {
        Button { month = calendar.date(byAdding: .month, value: step, to: month) ?? month } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(PillButtonStyle(height: 26, round: true))
    }

    /// Six weeks, from the first day of the week the month begins in: the
    /// grid never changes its height.
    static func days(of month: Date, calendar: Calendar) -> [Date] {
        guard let first = calendar.dateInterval(of: .month, for: month)?.start else { return [] }
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - lead, to: first) }
    }

    private func day(_ date: Date) -> some View {
        let on = calendar.isDate(date, inSameDayAs: moment)
        let today = calendar.isDateInToday(date)
        let past = date < calendar.startOfDay(for: Date())
        let inside = calendar.isDate(date, equalTo: month, toGranularity: .month)
        return Button { set(day: date) } label: {
            Text(verbatim: "\(calendar.component(.day, from: date))")
                .font(.system(size: 13, weight: on || today ? .bold : .medium).monospacedDigit())
                .foregroundStyle(on ? Look.ink : Color.white.opacity(past ? 0.25 : (inside ? 1 : 0.45)))
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? accent : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(today && !on ? accent.opacity(0.7) : Color.clear, lineWidth: 1.5)
                        .allowsHitTesting(false)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(past)
    }

    // MARK: - Hours

    private var clock: some View {
        HStack(spacing: 5) {
            Text(localized("Time"))
                .font(.system(size: 13))
                .foregroundStyle(Look.text2)
            Spacer(minLength: 0)
            step("minus", -3600)
            number(calendar.component(.hour, from: moment))
            step("plus", 3600)
            Text(verbatim: ":").font(.system(size: 18, weight: .bold)).foregroundStyle(Look.text2)
            step("minus", -300)
            number(calendar.component(.minute, from: moment))
            step("plus", 300)
        }
    }

    private func number(_ value: Int) -> some View {
        Text(verbatim: String(format: "%02d", value))
            .font(.system(size: 20, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
            .frame(width: 28)
    }

    private func step(_ symbol: String, _ seconds: TimeInterval) -> some View {
        Button { change(to: moment.addingTimeInterval(seconds)) } label: { Image(systemName: symbol) }
            .buttonStyle(PillButtonStyle(height: 26, round: true))
    }

    private func set(day: Date) {
        let time = calendar.dateComponents([.hour, .minute], from: moment)
        change(to: calendar.date(
            bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day
        ) ?? day)
    }

    private func set(hour: Int, minute: Int) {
        change(to: calendar.date(bySettingHour: hour, minute: minute, second: 0, of: moment) ?? moment)
    }

    /// Nothing can be counted down to the past: an hour that is gone today
    /// means the same hour tomorrow.
    private func change(to date: Date) {
        let next = date > Date() ? date : calendar.date(byAdding: .day, value: 1, to: date) ?? date
        guard next > Date() else { return }
        moment = next
        if !calendar.isDate(next, equalTo: month, toGranularity: .month) { month = next }
    }
}
