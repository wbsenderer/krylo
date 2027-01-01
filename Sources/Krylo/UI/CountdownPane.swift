import SwiftUI

/// The symbol of a countdown inside a ring that fills as time runs.
struct CountdownBadge: View {
    let item: Countdown
    let side: CGFloat

    var body: some View {
        let color = Color(hex: item.color) ?? .white
        ZStack {
            Circle().stroke(Color.white.opacity(0.14), lineWidth: 3)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Circle()
                    .trim(from: 0, to: item.progress(at: context.date))
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Image(systemName: item.symbol)
                .font(.system(size: side * 0.36, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: side, height: side)
    }
}

/// Running countdowns, and the line that adds one: a symbol, a name, how long.
struct CountdownPane: View {
    @ObservedObject var countdowns: CountdownStore
    @State private var drawer: Drawer?
    @State private var title = ""
    @State private var symbol = CountdownStore.symbols[0]
    @State private var color = Look.palette[4]
    /// How long to wait, in seconds, or the day when one was picked.
    @State private var length: TimeInterval = 900
    @State private var due: Date?

    /// What is open above the line.
    private enum Drawer { case look, length }

    var body: some View {
        VStack(spacing: 9) {
            if drawer == nil || countdowns.items.count < 2 { list }
            switch drawer {
            case .look: lookDrawer
            case .length: lengthDrawer
            case nil: EmptyView()
            }
            form
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Theme.contentAnimation, value: drawer)
        .animation(Theme.contentAnimation, value: countdowns.items)
    }

    private var list: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 7) {
                if countdowns.items.isEmpty {
                    Text(localized("Days and hours until something: a trip, a deadline, a birthday"))
                        .font(.system(size: 13.5))
                        .foregroundStyle(Look.text2)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 52)
                        .tile()
                }
                ForEach(countdowns.items) { item in row(item) }
            }
        }
    }

    private func row(_ item: Countdown) -> some View {
        let pinned = countdowns.pinned == item.id
        let tint = Color(hex: item.color) ?? .white
        return HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 7) {
                Text(verbatim: item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 10)) { context in
                    Meter(value: item.progress(at: context.date), color: tint, height: 4)
                }
            }
            TimelineView(.animation(minimumInterval: 1, paused: item.isPaused)) { context in
                let left = item.remaining(at: context.date)
                Text(verbatim: left > 0 ? Countdown.text(left) : localized("Done"))
                    .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .fixedSize()
            }
            Button { countdowns.togglePin(item.id) } label: { Image(systemName: "pin") }
                .buttonStyle(PillButtonStyle(prominent: pinned, height: 30, round: true))
                .help(localized("Show in the Notch"))
            Button { countdowns.togglePause(item.id) } label: {
                Image(systemName: item.isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(PillButtonStyle(height: 30, round: true))
            .help(item.isPaused ? localized("Resume") : localized("Pause"))
            Button { countdowns.remove(item.id) } label: { Image(systemName: "xmark") }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .help(localized("Remove"))
        }
        .padding(.horizontal, 13)
        .frame(height: 52)
        .tile()
    }

    private var form: some View {
        HStack(spacing: 8) {
            Button { drawer = drawer == .look ? nil : .look } label: {
                Image(systemName: symbol).foregroundStyle(Color(hex: color) ?? .white)
            }
            .buttonStyle(PillButtonStyle(height: 34, round: true))
            .help(localized("Symbol and Color"))
            KrField(placeholder: localized("What are we waiting for?"), text: $title, autofocus: true, onSubmit: add)
            Button { drawer = drawer == .length ? nil : .length } label: {
                Text(verbatim: lengthText).monospacedDigit()
            }
            .buttonStyle(PillButtonStyle(height: 34))
            .help(localized("How Long"))
            Button(localized("Add"), action: add)
                .buttonStyle(PillButtonStyle(prominent: true, height: 34))
        }
    }

    private var lengthText: String {
        if let due { return Countdown.text(due.timeIntervalSinceNow) }
        return Countdown.text(length)
    }

    private func add() {
        countdowns.add(title: title, symbol: symbol, color: color, due: due ?? Date().addingTimeInterval(length))
        title = ""
        due = nil
        drawer = nil
    }

    // MARK: - Drawers

    private var lookDrawer: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                ForEach(Look.palette, id: \.self) { hex in
                    ColorDot(hex: hex, selected: hex == color, side: 22) { color = hex }
                }
            }
            HStack(spacing: 5) {
                ForEach(CountdownStore.symbols, id: \.self) { name in
                    Button { symbol = name } label: {
                        Image(systemName: name)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(name == symbol ? (Color(hex: color) ?? .white) : Look.text2)
                            .frame(width: 40, height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(name == symbol ? Look.control : .clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile()
    }

    private var lengthDrawer: some View {
        HStack(spacing: 18) {
            HStack(spacing: 12) {
                dial(localized("h"), 3600, Int(length) / 3600)
                dial(localized("min"), 60, Int(length) / 60 % 60)
                dial(localized("s"), 1, Int(length) % 60)
            }
            VStack(alignment: .leading, spacing: 9) {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach([300, 900, 3600, 7200, 86_400], id: \.self) { seconds in
                        Button(presetTitle(seconds)) {
                            length = TimeInterval(seconds)
                            due = nil
                        }
                        .buttonStyle(PillButtonStyle(prominent: due == nil && Int(length) == seconds, height: 28))
                    }
                }
                HStack(spacing: 8) {
                    Text(localized("or until"))
                        .font(.system(size: 13))
                        .foregroundStyle(Look.text2)
                    // A field with steppers rather than a calendar that drops
                    // down: a menu past the panel's edge would fold it.
                    DatePicker(
                        "",
                        selection: Binding(get: { due ?? Date().addingTimeInterval(length) }, set: { due = $0 }),
                        in: Date()...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.stepperField)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .tile()
    }

    private func presetTitle(_ seconds: Int) -> String {
        switch seconds {
        case 3600: localized("1 hour")
        case 7200: localized("2 hours")
        case 86_400: localized("24 hours")
        default: localized("%d min", seconds / 60)
        }
    }

    private func dial(_ name: String, _ step: TimeInterval, _ value: Int) -> some View {
        VStack(spacing: 4) {
            Button { turn(step) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(PillButtonStyle(height: 24, round: true))
            Text(verbatim: String(format: "%02d", value))
                .font(.system(size: 27, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
            Button { turn(-step) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(PillButtonStyle(height: 24, round: true))
            Text(verbatim: name).font(.system(size: 11.5)).foregroundStyle(Look.text2)
        }
    }

    private func turn(_ seconds: TimeInterval) {
        due = nil
        length = min(max(length + seconds, 1), 99 * 3600)
    }
}

/// A round swatch, ringed when chosen.
struct ColorDot: View {
    let hex: String
    let selected: Bool
    var side: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex) ?? .white)
                .frame(width: side, height: side)
                .padding(3)
                .overlay(Circle().strokeBorder(selected ? Color.white : Color.clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
