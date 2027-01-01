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

struct CountdownPane: View {
    @ObservedObject var countdowns: CountdownStore
    @State private var adding = false
    @State private var title = ""
    @State private var symbol = CountdownStore.symbols[0]
    @State private var color = Look.palette[0]
    @State private var due = Date().addingTimeInterval(7 * 86_400)

    var body: some View {
        Group {
            if adding {
                form
            } else if countdowns.items.isEmpty {
                VStack(spacing: 12) {
                    Text(localized("Days and hours until something: a trip, a deadline, a birthday"))
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Look.text2)
                        .multilineTextAlignment(.center)
                    Button(localized("Add a countdown")) { adding = true }
                        .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
        .animation(Theme.contentAnimation, value: adding)
        .animation(Theme.contentAnimation, value: countdowns.items)
    }

    private var list: some View {
        VStack(spacing: 10) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 7) {
                    ForEach(countdowns.items) { item in
                        row(item)
                    }
                }
            }
            HStack {
                Text(localized("The pinned one shows in the folded notch"))
                    .font(.system(size: 12))
                    .foregroundStyle(Look.text2)
                Spacer()
                Button(localized("Add")) { adding = true }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 30))
            }
        }
    }

    private func row(_ item: Countdown) -> some View {
        let pinned = countdowns.pinned == item.id
        return HStack(spacing: 13) {
            CountdownBadge(item: item, side: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Look.text2)
                TimelineView(.animation(minimumInterval: 1, paused: item.isPaused)) { context in
                    let left = item.remaining(at: context.date)
                    Text(verbatim: left > 0 ? Countdown.text(left) : localized("It is here"))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            Button { countdowns.togglePin(item.id) } label: { Image(systemName: pinned ? "pin.fill" : "pin") }
                .buttonStyle(PillButtonStyle(prominent: pinned, height: 30, round: true))
                .help(localized("Show in the Notch"))
            Button { countdowns.togglePause(item.id) } label: {
                Image(systemName: item.isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(PillButtonStyle(height: 30, round: true))
            .help(item.isPaused ? localized("Resume") : localized("Pause"))
            Button { countdowns.remove(item.id) } label: { Image(systemName: "trash") }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .help(localized("Remove"))
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .tile()
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                KrField(placeholder: localized("What are we waiting for?"), text: $title, autofocus: true, onSubmit: save)
                // Stepper fields rather than a calendar that drops down: a
                // menu opening past the panel's edge would fold it.
                DatePicker("", selection: $due, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.stepperField)
                    .labelsHidden()
                    .fixedSize()
            }
            HStack(spacing: 6) {
                quick(localized("1 hour"), 3600)
                quick(localized("Tomorrow"), 86_400)
                quick(localized("Week"), 7 * 86_400)
                quick(localized("Month"), 30 * 86_400)
                Spacer(minLength: 0)
            }
            HStack(spacing: 5) {
                ForEach(CountdownStore.symbols, id: \.self) { name in
                    Button { symbol = name } label: {
                        Image(systemName: name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(name == symbol ? (Color(hex: color) ?? .white) : Look.text2)
                            .frame(width: 36, height: 34)
                            .tile(11, selected: name == symbol)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 9) {
                ForEach(Look.palette, id: \.self) { hex in
                    ColorDot(hex: hex, selected: hex == color) { color = hex }
                }
                Spacer()
                Button(localized("Cancel")) { adding = false }
                    .buttonStyle(PillButtonStyle(height: 32))
                Button(localized("Add"), action: save)
                    .buttonStyle(PillButtonStyle(prominent: true, height: 32))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func quick(_ title: String, _ seconds: TimeInterval) -> some View {
        Button(title) { due = Date().addingTimeInterval(seconds) }
            .buttonStyle(PillButtonStyle(height: 28))
    }

    private func save() {
        countdowns.add(title: title, symbol: symbol, color: color, due: due)
        title = ""
        adding = false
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
