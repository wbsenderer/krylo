#if TOUR
import AppKit
import SwiftUI

/// Walks the panel through every tab and photographs the screen, for the
/// screenshots job in CI. Compiled only with `-D TOUR`: the app people run
/// has none of this.
@MainActor
enum Tour {
    static var folder: String? { ProcessInfo.processInfo.environment["KRYLO_TOUR"] }

    static func start(vm: NotchViewModel, open: @escaping () -> Void, state: @escaping () -> PanelState?, keep: @escaping (Bool) -> Void) {
        guard let folder else { return }
        reportAborts()
        Task { @MainActor in
            await run(vm: vm, folder: folder, open: open, keep: keep)
            await TourHands(vm: vm, folder: folder, state: state, open: open, keep: keep).run()
            print("TRY finished")
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }

    /// An abort deep inside a system framework says what was wrong but not who
    /// asked; the stack does.
    private nonisolated static func reportAborts() {
        signal(SIGABRT) { _ in
            print("TRY ABORT")
            for line in Thread.callStackSymbols { print("TRY  ", line) }
            fflush(stdout)
            signal(SIGABRT, SIG_DFL)
            raise(SIGABRT)
        }
    }

    static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    static func shoot(_ name: String, _ folder: String) async {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-t", "png", "\(folder)/\(name).png"]
        try? task.run()
        while task.isRunning { await pause(0.05) }
    }

    private static func run(
        vm: NotchViewModel, folder: String, open: () -> Void, keep: (Bool) -> Void
    ) async {
        await pause(2)
        backdrop()
        let config = ConfigStore.shared
        await seed(vm)
        await pause(6)
        await shoot("00-folded-music", folder)
        vm.media.pretend(playing: false)
        await pause(4)
        await shoot("01-folded-clock", folder)
        vm.events.show(NotchEvent(
            symbol: "headphones", tint: Look.sky, title: "AirPods Pro", detail: localized("Connected")
        ))
        await pause(1)
        await shoot("02-toast", folder)
        vm.media.pretend(playing: true)
        vm.events.dismiss()
        await pause(3)
        await shoot("03-music", folder)
        vm.events.play(.download)
        await pause(2)
        await shoot("04-download", folder)
        await pause(3)
        await shoot("05-downloaded", folder)
        vm.events.dismiss()

        open()
        keep(true)
        for (index, tab) in NotchViewModel.Tab.allCases.enumerated() where tab != .mail {
            vm.tab = tab
            await pause(tab == .currency || tab == .home || tab == .media ? 4 : 1.6)
            await shoot(String(format: "%02d-%@", index + 10, tab.rawValue), folder)
        }
        for page in ToolsPane.Page.allCases {
            UserDefaults.standard.set(page.rawValue, forKey: "tools.page")
            vm.tab = .tools
            if page == .terminal { vm.shell.run("uptime; df -h /") }
            await pause(2)
            await shoot("30-tools-\(page.rawValue)", folder)
        }
        await tryTray(vm, folder)
        await tryAgent(vm, folder)
        vm.tab = .home
        vm.isEditingHome = true
        await pause(1.5)
        await shoot("40-home-edit", folder)
        vm.isEditingHome = false
        config.homeTiles = HomeTile.allCases.map(\.rawValue)
        await pause(2)
        await shoot("41-home-all", folder)
        config.homeTiles = HomeTile.defaultOrder
        config.shape = "island"
        config.panelBackground = "aurora"
        config.tileOpacity = 0.7
        config.accent = Look.palette[1]
        await pause(1.5)
        await shoot("42-island", folder)
        config.shape = "notch"
        config.panelBackground = "black"
        config.tileOpacity = 1
        config.accent = Look.palette[0]
        for page in SettingsPane.Page.allCases {
            SettingsWindow.shared.show(vm: vm, page: page)
            await pause(1.3)
            await shoot("50-settings-\(page.rawValue)", folder)
        }
        SettingsWindow.shared.toggle(vm: vm)
        keep(false)
        for style in StageController.Style.allCases {
            config.stageStyle = style.rawValue
            if style == .poster { vm.stage.show() }
            vm.media.pretend(playing: true)
            if style == .poster {
                await pause(2.5)
                await shoot("60-stage-controls", folder)
            }
            await pause(2.5)
            await shoot("60-stage-\(style.rawValue)", folder)
        }
        vm.stage.hide()
        await pause(1)
        vm.showTypewriterFullScreen()
        await pause(2)
        await shoot("70-typewriter-full", folder)
        vm.typewriter.hideFullScreen()
    }

    /// Every conversion there is, and what came of it, to the log.
    private static func tryTray(_ vm: NotchViewModel, _ folder: String) async {
        vm.tab = .shelf
        let picture = URL(fileURLWithPath: "\(folder)/10-home.png")
        vm.tray.choose([picture])
        await pause(1.2)
        await shoot("35-tray-choose", folder)
        vm.tray.askFormat(picture)
        await pause(1.2)
        await shoot("36-tray-formats", folder)
        vm.tray.back()
        var sources = [picture]
        let sound = URL(fileURLWithPath: "/System/Library/Sounds/Glass.aiff")
        sources.append(sound)
        for source in sources {
            for format in Converter.formats(for: source) {
                do {
                    let result = try await Converter.convert(source, to: format)
                    let size = (try? FileManager.default.attributesOfItem(atPath: result.path)[.size]) as? Int ?? 0
                    print("TRY convert \(source.pathExtension) -> \(format.rawValue): \(size) bytes")
                    if format == .pdf, let text = try? await Converter.convert(result, to: .jpg) {
                        print("TRY convert pdf -> jpg: \(text.lastPathComponent)")
                    }
                } catch {
                    print("TRY convert \(source.pathExtension) -> \(format.rawValue): FAILED \(error)")
                }
            }
        }
        fflush(stdout)
    }

    /// The hook from end to end: install it, ask a question the way Claude
    /// Code does, press the button, read what the hook printed.
    private static func tryAgent(_ vm: NotchViewModel, _ folder: String) async {
        vm.agent.install()
        print("TRY agent installed: \(vm.agent.isInstalled) problem: \(vm.agent.problem ?? "none")")
        vm.tab = .agent
        ask(#"{"hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"/x/App.swift"},"cwd":"/x/krylo"}"#, "PreToolUse")
        await pause(1.5)
        await shoot("37-agent-working", folder)
        for press in ["allow", "deny"] {
            let answer = ask(
                #"{"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"git push origin main","description":"Push"},"cwd":"/x/krylo","permission_suggestions":[{"type":"addRules"}]}"#,
                "PermissionRequest"
            )
            await pause(2)
            if press == "allow" { await shoot("38-agent-asks", folder) }
            print("TRY agent request: \(vm.agent.request?.summary ?? "NONE")")
            if press == "allow" { vm.agent.allow() } else { vm.agent.deny() }
            await pause(1.5)
            let data = answer?.fileHandleForReading.availableData ?? Data()
            print("TRY agent \(press): \(String(decoding: data, as: UTF8.self))")
        }
        vm.agent.uninstall()
        print("TRY agent uninstalled: \(!vm.agent.isInstalled)")
        fflush(stdout)
    }

    @discardableResult
    static func ask(_ json: String, _ event: String) -> Pipe? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = [Support.folder.appendingPathComponent("agent/krylo-hook.sh").path, event]
        let input = Pipe(), output = Pipe()
        task.standardInput = input
        task.standardOutput = output
        guard (try? task.run()) != nil else { return nil }
        input.fileHandleForWriting.write(Data(json.utf8))
        try? input.fileHandleForWriting.close()
        return output
    }

    private static var wallpaper: NSWindow?

    /// The runner's desktop is plain black, on which a black panel has no
    /// edges to check.
    private static func backdrop() {
        guard let screen = NSScreen.main else { return }
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)))
        window.contentView = NSHostingView(rootView: LinearGradient(
            colors: [Color(hex: "#2F6F73") ?? .teal, Color(hex: "#C98F5E") ?? .orange],
            startPoint: .top, endPoint: .bottom
        ))
        window.orderFrontRegardless()
        wallpaper = window
    }

    private static func seed(_ vm: NotchViewModel) async {
        let config = ConfigStore.shared
        config.weatherCity = "Київ"
        config.weatherLatitude = 50.45
        config.weatherLongitude = 30.52
        NotchGeometry.drawsFullSizeNotch = true
        // Would ask for a permission nobody is there to give.
        vm.setVisible(.mail, false)
        vm.media.pretend(playing: true)
        for title in ["Дописать письмо клиентам", "Забрать посылку", "Отжаться 30 раз"] {
            vm.tasks.add(title)
            vm.tasks.nextColor()
        }
        vm.countdowns.add(
            title: "День рождения", symbol: "birthday.cake.fill", color: Look.palette[2],
            due: Date().addingTimeInterval(12 * 86_400 + 5000)
        )
        vm.countdowns.add(
            title: "Защита диплома", symbol: "graduationcap.fill", color: Look.palette[4],
            due: Date().addingTimeInterval(160 * 86_400)
        )
        vm.typewriter.typed("Сегодня тихий вечер.\nЗа окном снег, на столе лампа\nи новая строка")
        vm.power.pretend()
        vm.calendar.pretend()
        vm.teleprompter.script = "Привет! Сегодня покажу, как работает чёлка на моём Mac.\n\nЭтот текст стоит прямо под камерой, поэтому взгляд не уходит в сторону."
        for text in ["#103237", "cd ~/krylo && git pull", "#FFB84D", "https://github.com/wbsenderer/krylo", "Созвон перенесли на 18:15, ссылка та же"] {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            await pause(1.5)
        }
        vm.timers.startCountdown()
        vm.timers.pauseCountdown()
        let files = ["/System/Library/CoreServices/DefaultDesktop.heic", "/etc/hosts"]
        vm.shelf.add(files.map(URL.init(fileURLWithPath:)))
        vm.notes.add()
        if let id = vm.notes.selected {
            vm.notes.update(id, text: "Купить кофе\nПозвонить Джону\nПроверить отчёт", rtf: nil)
        }
    }
}
#endif
