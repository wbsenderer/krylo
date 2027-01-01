import SwiftUI

/// Everything that is opened now and then rather than glanced at: the load,
/// the timer, a command line, apps, the mirror, the screen tools.
struct ToolsPane: View {
    let vm: NotchViewModel

    enum Page: String, CaseIterable, Hashable {
        case load, timer, terminal, apps, mirror, screen

        var title: String {
            switch self {
            case .load: localized("Load")
            case .timer: localized("Timer")
            case .terminal: localized("Terminal")
            case .apps: localized("Apps")
            case .screen: localized("Screen")
            case .mirror: localized("Mirror")
            }
        }

        var symbol: String {
            switch self {
            case .load: "cpu"
            case .timer: "timer"
            case .terminal: "terminal"
            case .apps: "square.grid.2x2"
            case .screen: "viewfinder"
            case .mirror: "web.camera"
            }
        }
    }

    @AppStorage("tools.page") private var raw = Page.load.rawValue

    private var page: Page { Page(rawValue: raw) ?? .load }

    var body: some View {
        VStack(spacing: 11) {
            Segments(
                Page.allCases, title: { $0.title }, symbol: { $0.symbol }, selection: page, fill: true
            ) { raw = $0.rawValue }
            Group {
                switch page {
                case .load: LoadPane(monitor: vm.system)
                case .timer: TimerTiles(timers: vm.timers)
                case .terminal: TerminalPane(shell: vm.shell)
                case .apps: AppsGrid()
                case .screen: UtilitiesPane(lock: vm.keyboardLock, tools: vm.tools)
                case .mirror:
                    MirrorView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tile()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// One command at a time and its answer. Not a terminal emulator: anything
/// that draws on the screen or asks a question belongs in the real one.
struct TerminalPane: View {
    @ObservedObject var shell: ShellStore
    @State private var command = ""
    /// Steps back through what was run, by the up arrow.
    @State private var back = 0

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: true) {
                    Text(verbatim: shell.output.isEmpty ? localized("The answer shows up here") : shell.output)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(shell.output.isEmpty ? Look.text2 : Color.white)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(12)
                    Color.clear.frame(height: 1).id("end")
                }
                .onChange(of: shell.output) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
                .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            }
            .frame(maxHeight: .infinity)
            .tile()
            HStack(spacing: 7) {
                ForEach(ShellStore.presets) { preset in
                    Button(preset.title) { shell.run(preset.command) }
                        .buttonStyle(PillButtonStyle(height: 27))
                        .disabled(shell.isRunning)
                        .help(preset.command)
                }
                Spacer(minLength: 0)
                Text(verbatim: shell.folder.lastPathComponent)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Look.text2)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .help(shell.folder.path)
                Button(localized("Clear")) { shell.clear() }
                    .buttonStyle(PillButtonStyle(height: 27))
            }
            HStack(spacing: 8) {
                KrField(
                    placeholder: localized("Command, for example: ls ~/Downloads"), text: $command,
                    mono: true, autofocus: true, onSubmit: run
                )
                .onKeyPress(.upArrow) {
                    recall(back + 1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    recall(back - 1)
                    return .handled
                }
                if shell.isRunning {
                    Button(localized("Stop")) { shell.stop() }
                        .buttonStyle(PillButtonStyle(height: 32))
                } else {
                    Button(localized("Run"), action: run)
                        .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                }
            }
        }
    }

    private func run() {
        shell.run(command)
        command = ""
        back = 0
    }

    private func recall(_ step: Int) {
        let list = shell.history
        back = min(max(step, 0), list.count)
        command = back == 0 ? "" : list[list.count - back]
    }
}

/// The pinned apps, larger and with their names.
private struct AppsGrid: View {
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 10) {
            ForEach(QuickApps.urls, id: \.path) { url in
                Button { QuickApps.open(url) } label: {
                    VStack(spacing: 5) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable()
                            .frame(width: 46, height: 46)
                        Text(verbatim: QuickApps.name(url))
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .tile(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { Button(localized("Remove")) { QuickApps.remove(url) } }
            }
            if QuickApps.urls.count < QuickApps.limit {
                Button { QuickApps.add() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 46, height: 46)
                        Text(localized("Add")).font(.system(size: 12))
                    }
                    .foregroundStyle(Look.text2)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .tile(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Four bars and who is behind them.
private struct LoadPane: View {
    @ObservedObject var monitor: SystemMonitor
    @State private var disk: Double?

    var body: some View {
        VStack(spacing: 9) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 2), spacing: 9) {
                meter(localized("Processor"), monitor.cpu)
                meter(
                    localized("Memory"),
                    monitor.memoryTotal > 0 ? Double(monitor.memoryUsed) / Double(monitor.memoryTotal) : nil
                )
                meter(localized("Disk"), disk)
                meter(
                    localized("Battery"), monitor.battery.map { Double($0.percent) / 100 },
                    note: monitor.battery.map(SystemPane.batteryNote)
                )
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(localized("Heaviest right now"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(verbatim: "↓ " + SystemPane.speed(monitor.download) + "   ↑ " + SystemPane.speed(monitor.upload))
                        .help(localized("Network"))
                }
                ForEach(monitor.topProcesses.prefix(4)) { process in
                    HStack {
                        Text(verbatim: process.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(verbatim: String(format: "%.0f%%", process.cpu))
                            .foregroundStyle(process.cpu >= 80 ? Look.bad : Look.text2)
                    }
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 13).monospacedDigit())
            .foregroundStyle(Look.text2)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .tile(18)
        }
        .onAppear {
            monitor.start()
            disk = SystemMonitor.readDisk().map { 1 - Double($0.free) / Double(max($0.total, 1)) }
        }
        .onDisappear { monitor.stop() }
    }

    private func meter(_ name: String, _ value: Double?, note: String? = nil) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(verbatim: name).font(.system(size: 13)).foregroundStyle(Look.text2)
                if let note {
                    Text(verbatim: note).font(.system(size: 12)).foregroundStyle(Look.text2).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(verbatim: value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }
            Meter(value: value ?? 0, height: 4)
        }
        .padding(.horizontal, 14)
        .frame(height: 58)
        .tile(18)
    }
}

/// The countdown and the stopwatch side by side.
private struct TimerTiles: View {
    @ObservedObject var timers: TimerStore
    @Environment(\.krAccent) private var accent

    /// The countdown's tile counts for focus unless a break is on.
    private var resting: Bool { timers.phase == .rest }

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 9) {
                Text(verbatim: resting ? TimerStore.Phase.rest.title : TimerStore.Phase.focus.title)
                    .font(.system(size: 13.5)).foregroundStyle(Look.text2)
                TimelineView(.animation(minimumInterval: 0.25, paused: !timers.isCountdownRunning)) { context in
                    big(TimerStore.clock(timers.remaining(at: context.date), countdown: true))
                }
                Slider(
                    value: Binding(
                        get: { min(timers.duration / 60, 90) },
                        set: { value in
                            countdown()
                            timers.setMinutes(value.rounded())
                        }
                    ),
                    in: 1...90
                )
                .controlSize(.small)
                HStack(spacing: 6) {
                    ForEach([5, 15, 25, 50], id: \.self) { minutes in
                        Button("\(minutes)") {
                            countdown()
                            timers.setMinutes(Double(minutes))
                            timers.startCountdown()
                        }
                        .buttonStyle(PillButtonStyle(
                            prominent: Int(timers.duration) == minutes * 60, height: 29
                        ))
                        .help(localized("%d min", minutes))
                    }
                    Button {
                        countdown()
                        timers.toggle()
                    } label: {
                        Image(systemName: timers.isCountdownRunning ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 29, round: true))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tile(18)
            VStack(spacing: 9) {
                Text(localized("Stopwatch")).font(.system(size: 13.5)).foregroundStyle(Look.text2)
                TimelineView(.animation(minimumInterval: 0.06, paused: !timers.isStopwatchRunning)) { context in
                    big(TimerStore.clock(timers.elapsed(at: context.date), tenths: true))
                }
                Text(verbatim: timers.laps.prefix(3).map { TimerStore.clock($0, tenths: true) }.joined(separator: "   "))
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(Look.text2)
                    .frame(height: 18)
                HStack(spacing: 6) {
                    Button(timers.isStopwatchRunning ? localized("Pause") : localized("Start")) {
                        if timers.isStopwatchRunning { timers.pauseStopwatch() } else { timers.startStopwatch() }
                    }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 29))
                    Button(localized("Lap")) { timers.lap() }
                        .buttonStyle(PillButtonStyle(height: 29))
                        .disabled(!timers.isStopwatchRunning)
                    Button(localized("Reset")) { timers.resetStopwatch() }
                        .buttonStyle(PillButtonStyle(height: 29))
                        .disabled(!timers.hasStopwatchTime)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tile(18)
        }
        .onDisappear { timers.acknowledge() }
    }

    private func countdown() {
        if timers.phase == .stopwatch { timers.choose(.focus) }
    }

    private func big(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 43, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
    }
}
