import SwiftUI

/// The calendar tab: a month on the left, the chosen day on the right.
struct CalendarBoard: View {
    @ObservedObject var calendar: CalendarStore
    let hidden: Bool
    @State private var month = Calendar.current.startOfDay(for: Date())
    @State private var day = Calendar.current.startOfDay(for: Date())
    @Environment(\.krAccent) private var accent

    private static let week = Calendar.current

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            monthTile.frame(width: 320)
            agenda
        }
        .onAppear { calendar.loadMonth(month) }
        .onChange(of: month) { _, next in calendar.loadMonth(next) }
    }

    // MARK: - Month

    private var monthTile: some View {
        VStack(spacing: 7) {
            HStack {
                Text(verbatim: Self.monthName.string(from: month).sentenceCased)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                arrow("chevron.left", localized("Earlier"), -1)
                arrow("chevron.right", localized("Later"), 1)
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Self.weekdays, id: \.self) { name in
                    Text(verbatim: name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Look.text2)
                        .frame(height: 20)
                }
                ForEach(cells) { cell in
                    if let date = cell.date { dayButton(date) } else { Color.clear.frame(height: 30) }
                }
            }
        }
        .padding(13)
        .tile(18)
    }

    private func arrow(_ symbol: String, _ help: String, _ step: Int) -> some View {
        Button {
            if let next = Self.week.date(byAdding: .month, value: step, to: month) { month = next }
        } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(PillButtonStyle(height: 28, round: true))
        .help(help)
    }

    private func dayButton(_ date: Date) -> some View {
        let chosen = Self.week.isDate(date, inSameDayAs: day)
        let today = Self.week.isDateInToday(date)
        return Button { day = date } label: {
            Text(verbatim: "\(Self.week.component(.day, from: date))")
                .font(.system(size: 13, weight: today || chosen ? .bold : .medium).monospacedDigit())
                .foregroundStyle(chosen ? Look.ink : (today ? accent : Color.white))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(Capsule().fill(chosen ? accent : Color.clear))
                .overlay(alignment: .bottom) {
                    if calendar.hasMeeting(on: date) {
                        Circle().fill(chosen ? Look.ink : Color.white).frame(width: 4, height: 4).padding(.bottom, 3)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private struct Cell: Identifiable {
        let id: Int
        let date: Date?
    }

    /// The month as weeks that start on the day the Mac's calendar says.
    private var cells: [Cell] {
        guard let span = Self.week.dateInterval(of: .month, for: month) else { return [] }
        let lead = (Self.week.component(.weekday, from: span.start) - Self.week.firstWeekday + 7) % 7
        let days = Self.week.range(of: .day, in: .month, for: month)?.count ?? 30
        var list = (0..<lead).map { Cell(id: -1 - $0, date: nil) }
        for index in 0..<days {
            list.append(Cell(id: index, date: Self.week.date(byAdding: .day, value: index, to: span.start)))
        }
        return list
    }

    private static let weekdays: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        let names = formatter.shortStandaloneWeekdaySymbols ?? []
        guard names.count == 7 else { return [] }
        let first = week.firstWeekday - 1
        return (0..<7).map { names[(first + $0) % 7] }
    }()

    private static let monthName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.dateFormat = "LLLL yyyy"
        return formatter
    }()

    private static let dayName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter
    }()

    // MARK: - Day

    private var agenda: some View {
        let meetings = calendar.meetings(on: day)
        return VStack(alignment: .leading, spacing: 9) {
            Text(verbatim: Self.dayName.string(from: day).sentenceCased)
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                // Clear of the refresh arrow and the gear in the corner.
                .padding(.trailing, 54)
                .frame(height: 24)
            if meetings.isEmpty {
                Text(localized("No meetings on this day"))
                    .font(.system(size: 13.5))
                    .foregroundStyle(Look.text2)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 46)
                    .tile(14)
            }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 7) {
                    ForEach(meetings) { meeting in row(meeting) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ meeting: CalendarStore.Meeting) -> some View {
        let over = meeting.end <= calendar.now
        return HStack(spacing: 11) {
            Text(verbatim: NotchDates.time.string(from: meeting.start))
                .font(.system(size: 14, weight: .bold).monospacedDigit())
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 1) {
                SpoilerText(
                    text: meeting.title, hidden: hidden, font: .system(size: 13.5, weight: .semibold),
                    seed: UInt64(bitPattern: Int64(meeting.id.hashValue)), truncation: .tail
                )
                Text(verbatim: meeting.provider ?? NotchDates.time.string(from: meeting.start) + "–"
                    + NotchDates.time.string(from: meeting.end))
                    .font(.system(size: 12))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            // After the end too: a call is often rejoined past its slot.
            if meeting.link != nil {
                Button(localized("Join")) { calendar.join(meeting) }
                    .buttonStyle(PillButtonStyle(prominent: !over, height: 30))
            }
        }
        .padding(.horizontal, 13)
        .frame(height: 50)
        .tile(15)
        .opacity(over ? 0.6 : 1)
    }
}
