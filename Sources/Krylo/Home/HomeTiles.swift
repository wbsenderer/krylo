import SwiftUI

// The faces of the home page's tiles. Each watches only its own store, so a
// song's progress does not redraw the weather.

// MARK: - Music

struct MusicTile: View {
    @ObservedObject var media: MediaController
    let open: () -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        if let track = media.track {
            VStack(spacing: 10) {
                HStack(spacing: 11) {
                    CoverArt(image: media.artwork, side: 52, radius: 11)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: track.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(verbatim: track.artist)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Look.text2)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    LiveEqualizer(isPlaying: media.isPlaying, color: accent)
                        .frame(width: 20)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
                HStack(spacing: 4) {
                    step("backward.end.fill") { media.previous() }
                    Button { media.togglePlayPause() } label: {
                        Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 36, round: true))
                    step("forward.end.fill") { media.next() }
                    Meter(value: media.duration > 0 ? media.position / media.duration : 0)
                        .padding(.leading, 8)
                }
            }
            .padding(14)
        } else {
            EmptyTile(symbol: "music.note", text: localized("Nothing is playing"), action: open)
        }
    }

    private func step(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!media.canSkip)
        .opacity(media.canSkip ? 1 : 0.35)
    }
}

/// A cover, or a note where there is none.
struct CoverArt: View {
    let image: NSImage?
    let side: CGFloat
    var radius: CGFloat = 12

    var body: some View {
        ZStack {
            Look.control
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.36, weight: .medium))
                    .foregroundStyle(Look.text2)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        // Clipping hides the overflow but leaves it clickable.
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// What a tile says when it has nothing to show.
struct EmptyTile: View {
    let symbol: String
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Look.text2)
                Text(verbatim: text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Look.text2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Focus and break

struct FocusTile: View {
    @ObservedObject var timers: TimerStore
    let compact: Bool

    var body: some View {
        if compact {
            HStack(spacing: 11) {
                playButton(34)
                time(size: 21)
                Spacer(minLength: 4)
                Button(timers.phase.title) { chooseNext() }
                    .buttonStyle(PillButtonStyle(height: 28))
            }
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 10) {
                Segments(
                    TimerStore.Phase.allCases, title: { $0.title }, selection: timers.phase, fill: true
                ) { timers.choose($0) }
                HStack(spacing: 11) {
                    playButton(38)
                    time(size: 27).frame(minWidth: 84, alignment: .leading)
                    if timers.phase == .stopwatch {
                        Spacer(minLength: 0)
                        Button { timers.resetStopwatch() } label: { Image(systemName: "arrow.counterclockwise") }
                            .buttonStyle(PillButtonStyle(height: 30, round: true))
                            .disabled(!timers.hasStopwatchTime)
                    } else {
                        ruler
                    }
                }
            }
            .padding(12)
        }
    }

    private func chooseNext() {
        let all = TimerStore.Phase.allCases
        let index = all.firstIndex(of: timers.phase) ?? 0
        timers.choose(all[(index + 1) % all.count])
    }

    private func playButton(_ side: CGFloat) -> some View {
        Button { timers.toggle() } label: {
            Image(systemName: timers.isRunning ? "pause.fill" : "play.fill")
        }
        .buttonStyle(PillButtonStyle(prominent: true, height: side, round: true))
    }

    private func time(size: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !timers.isRunning)) { context in
            Text(verbatim: text(at: context.date))
                .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private func text(at date: Date) -> String {
        timers.phase == .stopwatch
            ? TimerStore.clock(timers.elapsed(at: date))
            : TimerStore.clock(timers.remaining(at: date), countdown: true)
    }

    private var ruler: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !timers.isRunning)) { context in
            MinuteRuler(minutes: timers.remaining(at: context.date) / 60) { timers.setMinutes($0) }
        }
        .frame(height: 44)
    }
}

/// A strip of minutes dragged past a fixed mark.
struct MinuteRuler: View {
    let minutes: Double
    let set: (Double) -> Void
    @State private var base: Double?
    @Environment(\.krAccent) private var accent

    private let step: CGFloat = 9

    private func tick(_ minute: Int, at x: CGFloat, middle: CGFloat) -> some View {
        let long = minute % 5 == 0
        let fade = max(0, 1 - Double(abs(x - middle) / max(middle, 1)))
        return ZStack(alignment: .top) {
            Capsule()
                .fill(Color.white.opacity(long ? 0.9 : 0.45))
                .frame(width: 1.5, height: long ? 18 : 10)
                .padding(.top, long ? 4 : 8)
            if long {
                Text(verbatim: "\(minute)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.75))
                    .fixedSize()
                    .padding(.top, 28)
            }
        }
        .frame(width: 24, height: 44, alignment: .top)
        .opacity(fade)
        .position(x: x, y: 22)
    }

    var body: some View {
        GeometryReader { proxy in
            let middle = proxy.size.width / 2
            let reach = Int(middle / step) + 1
            let center = Int(minutes.rounded())
            ForEach(max(0, center - reach)...max(0, center + reach), id: \.self) { minute in
                tick(minute, at: middle + (CGFloat(minute) - CGFloat(minutes)) * step, middle: middle)
            }
        }
        .clipped()
        .overlay(alignment: .top) {
            Capsule().fill(accent).frame(width: 3, height: 26)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let start = base ?? minutes
                    base = start
                    set((start - Double(value.translation.width / step)).rounded())
                }
                .onEnded { _ in base = nil }
        )
        .help(localized("Drag to set the minutes"))
    }
}

// MARK: - Volume and brightness

private struct LevelTile: View {
    let value: Double
    let symbol: String
    var available = true
    let set: (Double) -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let level = CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .bottom) {
                Color.clear
                Rectangle()
                    .fill(accent)
                    .frame(height: height * level)
                VStack {
                    Text(verbatim: available ? "\(Int((value * 100).rounded()))" : "—")
                        .font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundStyle(level > 0.86 ? Look.ink : Color.white)
                    Spacer()
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(level > 0.2 ? Look.ink : Color.white)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard height > 0, available else { return }
                        set(Double(1 - drag.location.y / height))
                    }
            )
        }
        .opacity(available ? 1 : 0.45)
    }
}

struct VolumeTile: View {
    @ObservedObject var sound: SoundControl

    var body: some View {
        LevelTile(
            value: sound.isMuted ? 0 : sound.volume,
            symbol: sound.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
            set: { sound.setVolume($0) }
        )
        .help(localized("Volume"))
    }
}

struct BrightnessTile: View {
    @ObservedObject var sound: SoundControl

    var body: some View {
        LevelTile(
            value: sound.brightness ?? 0,
            symbol: "sun.max.fill",
            available: sound.brightness != nil,
            set: { sound.setBrightness($0) }
        )
        .help(localized("Brightness"))
    }
}

// MARK: - Meeting

struct MeetingTile: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var privacy: PrivacyMode
    let open: () -> Void

    var body: some View {
        if let next = calendar.next {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: privacy.covers(.calendar) ? localized("Meeting") : next.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(verbatim: CalendarPane.countdown(to: next, from: calendar.now))
                        .font(.system(size: 12))
                        .foregroundStyle(Look.text2)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                if next.link != nil {
                    Button(localized("Join")) { calendar.join(next) }
                        .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        } else {
            EmptyTile(symbol: "calendar", text: localized("No meetings ahead"), action: open)
        }
    }
}

// MARK: - Weather

struct WeatherTile: View {
    @ObservedObject var weather: WeatherStore
    let tall: Bool
    let vm: NotchViewModel
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        if config.weatherCity.isEmpty {
            EmptyTile(symbol: "cloud.sun", text: localized("Choose a city for the weather")) {
                SettingsWindow.shared.show(vm: vm, page: .home)
            }
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 11) {
                    Image(systemName: WeatherStore.symbol(weather.code))
                        .font(.system(size: 19, weight: .medium))
                        .symbolRenderingMode(.multicolor)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: headline)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(verbatim: detail)
                            .font(.system(size: 12))
                            .foregroundStyle(Look.text2)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                if tall { days }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var headline: String {
        guard let now = weather.temperature else { return config.weatherCity }
        return config.weatherCity + ", " + WeatherStore.degrees(now)
    }

    private var detail: String {
        guard weather.temperature != nil else { return localized("Loading") }
        guard let today = weather.days.first else { return WeatherStore.title(weather.code) }
        return WeatherStore.title(weather.code) + ", "
            + WeatherStore.degrees(today.low) + "…" + WeatherStore.degrees(today.high)
    }

    private var days: some View {
        HStack(spacing: 0) {
            ForEach(weather.days.dropFirst().prefix(5)) { day in
                VStack(spacing: 4) {
                    Text(verbatim: Self.weekday.string(from: day.date).sentenceCased)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Look.text2)
                    Image(systemName: WeatherStore.symbol(day.code))
                        .font(.system(size: 12))
                        .symbolRenderingMode(.multicolor)
                        .frame(height: 14)
                    Text(verbatim: WeatherStore.degrees(day.high))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private static let weekday: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter
    }()
}

// MARK: - Actions and apps

struct ActionsTile: View {
    @ObservedObject var actions: QuickActions
    @ObservedObject var sound: SoundControl
    let vm: NotchViewModel

    var body: some View {
        HStack(spacing: 8) {
            button("cup.and.saucer.fill", on: actions.isAwake, help: localized("Keep the Mac Awake")) {
                actions.toggleAwake()
            }
            button("speaker.slash.fill", on: sound.isMuted, help: localized("Mute")) {
                sound.setMuted(!sound.isMuted)
            }
            button("viewfinder", on: false, help: localized("Screenshot")) {
                vm.fold()
                // Once the panel is out of the picture.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    actions.screenshot()
                }
            }
            button("lock.fill", on: false, help: localized("Lock the Screen")) { actions.lockScreen() }
        }
        .padding(.horizontal, 11)
        .frame(maxHeight: .infinity)
    }

    private func button(
        _ symbol: String, on: Bool, help: String, action: @escaping () -> Void
    ) -> some View {
        ActionButton(symbol: symbol, on: on, action: action).help(help)
    }
}

private struct ActionButton: View {
    let symbol: String
    let on: Bool
    let action: () -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? Look.ink : Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? accent : Look.control)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The user's apps, as their own icons.
struct AppsTile: View {
    @ObservedObject private var config = ConfigStore.shared
    var side: CGFloat = 38

    var body: some View {
        HStack(spacing: 0) {
            ForEach(QuickApps.urls, id: \.path) { url in
                Button { QuickApps.open(url) } label: {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .frame(width: side, height: side)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(QuickApps.name(url))
                .contextMenu {
                    Button(localized("Remove")) { QuickApps.remove(url) }
                }
                .frame(maxWidth: .infinity)
            }
            Button { QuickApps.add() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Look.text2)
                    .frame(width: 30, height: side)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(localized("Add an App"))
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Power

struct PowerTile: View {
    @ObservedObject var power: PowerStore
    let open: () -> Void

    var body: some View {
        let now = max(Date(), power.now)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: symbol(at: now))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint(at: now))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: headline(at: now))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(verbatim: localized("Queue") + " " + ConfigStore.shared.powerQueue)
                        .font(.system(size: 12))
                        .foregroundStyle(Look.text2)
                }
                .lineLimit(1)
            }
            if let today = power.day(offset: 0) {
                DayBar(outages: today.outages, date: today.date, now: now)
                    .frame(height: 16)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }

    private func symbol(at now: Date) -> String {
        if case .off = power.phase(at: now) { return "bolt.slash.fill" }
        return "bolt.fill"
    }

    private func tint(at now: Date) -> Color {
        switch power.phase(at: now) {
        case .off: Look.bad
        case .on: Look.good
        case .unknown: Look.text2
        }
    }

    private func headline(at now: Date) -> String {
        switch power.phase(at: now) {
        case .off(let outage): localized("No power until %@", PowerStore.clock.string(from: outage.end))
        case .on(let next?): localized("Power is on until %@", PowerStore.clock.string(from: next.start))
        case .on(nil): localized("No cuts ahead")
        case .unknown: localized("No schedule yet")
        }
    }
}

/// A day from midnight to midnight, the cuts marked on it.
private struct DayBar: View {
    let outages: [PowerStore.Outage]
    let date: Date
    let now: Date

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Look.good.opacity(0.3))
                ForEach(outages) { outage in
                    let from = fraction(outage.start), to = fraction(outage.end)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Look.bad)
                        .frame(width: max(2, proxy.size.width * (to - from)))
                        .offset(x: proxy.size.width * from)
                }
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .offset(x: proxy.size.width * fraction(now))
            }
            .clipShape(Capsule())
        }
    }

    private func fraction(_ time: Date) -> CGFloat {
        CGFloat(min(max(time.timeIntervalSince(date) / 86_400, 0), 1))
    }
}

// MARK: - Load

struct LoadTile: View {
    let tile: HomeTile
    @ObservedObject var monitor: SystemMonitor

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tile.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Look.text2)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(verbatim: tile.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Look.text2)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(verbatim: value.map { "\(Int(($0 * 100).rounded())) %" } ?? "—")
                        .font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                Meter(value: value ?? 0, color: color)
            }
        }
        .padding(.horizontal, 13)
        .frame(maxHeight: .infinity)
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
    }

    private var value: Double? {
        switch tile {
        case .cpu: monitor.cpu
        case .memory: monitor.memoryTotal > 0 ? Double(monitor.memoryUsed) / Double(monitor.memoryTotal) : nil
        default: monitor.battery.map { Double($0.percent) / 100 }
        }
    }

    private var color: Color? {
        guard let value else { return nil }
        if tile == .battery {
            if monitor.battery?.onPower == true { return Look.good }
            return value <= 0.2 ? Look.bad : nil
        }
        return value > 0.85 ? Look.bad : nil
    }
}

// MARK: - Countdown, tasks, note, quote

struct CountdownTile: View {
    @ObservedObject var countdowns: CountdownStore
    let open: () -> Void

    var body: some View {
        if let item = countdowns.pinnedItem ?? countdowns.items.first {
            HStack(spacing: 11) {
                CountdownBadge(item: item, side: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Look.text2)
                    TimelineView(.animation(minimumInterval: 1, paused: item.isPaused)) { context in
                        Text(verbatim: Countdown.text(item.remaining(at: context.date)))
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        } else {
            EmptyTile(symbol: "hourglass", text: localized("Add a countdown"), action: open)
        }
    }
}

struct TasksTile: View {
    @ObservedObject var tasks: TaskStore
    let open: () -> Void

    var body: some View {
        let list = tasks.items.filter { !$0.later && !$0.done }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(localized("Today"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Look.text2)
                Spacer()
                Text(verbatim: "\(list.count)")
                    .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            if list.isEmpty {
                Text(localized("Nothing left for today"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
            }
            ForEach(list.prefix(3)) { item in
                Button { tasks.toggle(item.id) } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .strokeBorder(Color(hex: item.color) ?? .white, lineWidth: 2)
                            .frame(width: 14, height: 14)
                        Text(verbatim: item.title)
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
    }
}

struct NoteTile: View {
    @ObservedObject var notes: NoteStore
    @ObservedObject var privacy: PrivacyMode
    let open: () -> Void

    var body: some View {
        if let note = notes.ordered.first(where: { !$0.isDone && !$0.text.isEmpty }) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "note.text")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Look.text2)
                Text(verbatim: privacy.covers(.notes) ? "•••" : note.text)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(13)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        } else {
            EmptyTile(symbol: "note.text", text: localized("Write a note"), action: open)
        }
    }
}

struct FinanceTile: View {
    @ObservedObject var finance: FinanceStore
    let tall: Bool
    let open: () -> Void
    @ObservedObject private var config = ConfigStore.shared

    private var asset: FinanceStore.Asset? {
        finance.assets.first { $0.symbol == config.financePin } ?? finance.assets.first
    }

    var body: some View {
        if let asset {
            let quote = finance.quotes[asset.symbol]
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: asset.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Look.text2)
                        Text(verbatim: quote.map(FinanceStore.price) ?? "—")
                            .font(.system(size: 15, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    if let quote {
                        Text(verbatim: FinanceStore.change(quote))
                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(quote.change >= 0 ? Look.good : Look.bad)
                    }
                }
                if tall, let quote, quote.line.count > 1 {
                    LineChart(values: quote.line, color: quote.change >= 0 ? Look.good : Look.bad)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, tall ? 13 : 0)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        } else {
            EmptyTile(symbol: "chart.line.uptrend.xyaxis", text: localized("Choose what to follow"), action: open)
        }
    }
}
