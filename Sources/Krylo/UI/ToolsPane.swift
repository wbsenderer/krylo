import SwiftUI

/// Everything that is opened now and then rather than glanced at: the load,
/// the timer, a command line, apps, the mirror, the screen tools.
struct ToolsPane: View {
    let vm: NotchViewModel

    enum Page: String, CaseIterable, Hashable {
        case load, timer, terminal, apps, screen, mirror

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
                case .load: SystemPane(monitor: vm.system)
                case .timer: TimerPane(timers: vm.timers)
                case .terminal: TerminalPane(shell: vm.shell)
                case .apps: AppsGrid()
                case .screen: UtilitiesPane(lock: vm.keyboardLock, tools: vm.tools)
                case .mirror:
                    MirrorView()
                        .frame(width: 330)
                        .frame(maxHeight: .infinity)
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
