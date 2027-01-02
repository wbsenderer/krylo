#if TOUR
import AppKit
import SwiftUI

/// The second half of the tour: real mouse and key events, and whether the
/// app did what was asked. Coordinates are points from the top centre of the
/// screen, read off the screenshots.
@MainActor
struct TourHands {
    let vm: NotchViewModel
    let folder: String
    let state: () -> PanelState?
    let open: () -> Void
    let keep: (Bool) -> Void

    private var panel: NotchPanel? { NSApp.windows.compactMap { $0 as? NotchPanel }.first }

    func pressFirstChat() async { await click(-60, 104 + drop) }

    func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        print("TRY \(passed ? "ok  " : "FAIL") \(name) \(detail)")
        fflush(stdout)
    }

    private static var count = 1000
    private static func number() -> Int { count += 1; return count }

    private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, _ window: NSWindow) {
        let point = NSPoint(x: window.frame.width / 2 + x, y: window.frame.height - y)
        guard let event = NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: TourHands.number(), clickCount: 1, pressure: 1
        ) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    func click(_ x: CGFloat, _ y: CGFloat) async {
        guard let panel else { return }
        mouse(.leftMouseDown, x, y, panel)
        await Tour.pause(0.06)
        mouse(.leftMouseUp, x, y, panel)
        await Tour.pause(0.5)
    }

    /// Through the window server, as a hand does it: the pointer really
    /// travels, so hovering is part of the test.
    private func press(_ x: CGFloat, _ y: CGFloat) async { await hover(x, y, press: true) }

    private func hover(_ x: CGFloat, _ y: CGFloat, press: Bool = false) async {
        guard let screen = NSScreen.screens.first else { return }
        let at = CGPoint(x: screen.frame.width / 2 + x, y: y)
        let from = CGPoint(x: NSEvent.mouseLocation.x, y: screen.frame.height - NSEvent.mouseLocation.y)
        func post(_ kind: CGEventType, _ point: CGPoint) async {
            CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
            await Tour.pause(0.025)
        }
        for step in 1...14 {
            let t = CGFloat(step) / 14
            await post(.mouseMoved, CGPoint(x: from.x + (at.x - from.x) * t, y: from.y + (at.y - from.y) * t))
        }
        guard press else { return }
        // A hand does not press the very moment it arrives.
        await Tour.pause(0.15)
        await post(.leftMouseDown, at)
        await Tour.pause(0.03)
        await post(.leftMouseUp, at)
    }

    private func drag(from: CGPoint, to: CGPoint) async {
        guard let panel else { return }
        mouse(.leftMouseDown, from.x, from.y, panel)
        for step in 1...8 {
            await Tour.pause(0.03)
            let t = CGFloat(step) / 8
            mouse(.leftMouseDragged, from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, panel)
        }
        mouse(.leftMouseUp, to.x, to.y, panel)
        await Tour.pause(0.5)
    }

    /// Straight to the window: an app that never becomes active has no key
    /// window to route the keys to.
    private func type(_ text: String, in window: NSWindow?) async {
        guard let window else { return }
        for character in text {
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                let code: UInt16 = character == "\r" ? 36 : (character == "\u{7F}" ? 51 : 0)
                if let event = NSEvent.keyEvent(
                    with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: String(character),
                    charactersIgnoringModifiers: String(character), isARepeat: false, keyCode: code
                ) { window.sendEvent(event) }
            }
            await Tour.pause(0.05)
        }
        await Tour.pause(0.4)
    }

    /// Where a dock icon stands: the row is centred, every icon 35 points, the
    /// named one wider, so the count is from the side the name is not on.
    private func dock(_ tab: NotchViewModel.Tab) -> CGPoint {
        guard let state = state() else { return .zero }
        let tabs = vm.dockTabs
        let index = tabs.firstIndex(of: tab) ?? 0, current = tabs.firstIndex(of: vm.tab) ?? 0
        let y = state.openBodySize.height + NotchGeometry.dockGap + NotchGeometry.dockHeight / 2
        let name = (vm.tab.title as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)]).width
        let wide = name + 6 + 16 + 26
        let total = CGFloat(tabs.count - 1) * 35 + wide + 10
        var x = -total / 2 + 5
        for i in 0..<index { x += i == current ? wide + 1 : 35 }
        return CGPoint(x: x + (index == current ? wide / 2 : 17), y: y)
    }

    /// The converters, the script under the wheel, the calendar of a countdown.
    private func tryRound() async {
        let config = ConfigStore.shared
        check("convert", vm.currencies.convert("100", from: "eur", to: "uah") != nil,
              vm.currencies.convert("100", from: "eur", to: "uah") ?? "no rates")
        vm.tab = .currency
        finance(hide: true)
        await Tour.pause(1.5)
        await Tour.shoot("50-finance-no-metals", folder)
        check("finance: metals are off", !vm.finance.visible.contains { $0.kind == "metal" })
        finance(hide: false)
        // The gear beside Add.
        await click(209, 43 + drop)
        await Tour.pause(0.6)
        await Tour.shoot("51-finance-settings", folder)

        vm.tab = .teleprompter
        await Tour.pause(1)
        vm.teleprompter.rewind()
        await hover(0, 150 + drop)
        func wheel() async {
            for _ in 0..<5 {
                CGEvent(
                    scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -12, wheel2: 0, wheel3: 0
                )?.post(tap: .cghidEventTap)
                await Tour.pause(0.03)
            }
            await Tour.pause(0.2)
        }
        await wheel()
        let still = vm.teleprompter.offset
        check("script: scrolls at rest", still > 5, "\(still)")
        vm.teleprompter.start()
        await wheel()
        let pushed = vm.teleprompter.offset
        await Tour.pause(1)
        check("script: scrolls while running and goes on", pushed > still + 5 && vm.teleprompter.offset > pushed,
              "\(still) \(pushed) \(vm.teleprompter.offset)")
        vm.teleprompter.rewind()

        vm.tab = .countdown
        await Tour.pause(1)
        await click(169, 240 + drop)
        await Tour.pause(0.5)
        await Tour.shoot("52-countdown-length", folder)
        await click(186, 110 + drop)
        await Tour.pause(0.8)
        check("countdown: calendar", vm.isPickingDate)
        await Tour.shoot("53-countdown-date", folder)
        vm.tab = .tools
        UserDefaults.standard.set("load", forKey: "tools.page")
        await Tour.pause(12)
        await Tour.shoot("54-load", folder)
        // Out of the way: a pointer left on the panel keeps it open.
        await hover(-600, 700)
    }

    private func finance(hide: Bool) { vm.finance.setHidden(.metal, hide) }

    /// Whether the picture ends up agreeing with the layout after a switch.
    private func settle() async {
        for (name, from, to, twice) in [
            ("once", NotchViewModel.Tab.activity, NotchViewModel.Tab.home, false),
            ("twice", .activity, .home, true),
            ("media", .activity, .media, false),
            ("back", .typewriter, .countdown, false),
        ] {
            vm.tab = from
            await Tour.pause(1.5)
            vm.tab = to
            if twice { vm.tab = to }
            await Tour.pause(1.2)
            await Tour.shoot("84-\(name)-1", folder)
            await Tour.pause(2)
            await Tour.shoot("84-\(name)-2", folder)
        }
    }

    /// One button on every tab, pressed where the screenshots show it.
    private func buttons() async {
        func on(_ tab: NotchViewModel.Tab, _ x: CGFloat, _ y: CGFloat, _ name: String, _ value: () -> String) async {
            vm.tab = tab
            await Tour.pause(1)
            let before = value()
            await click(x, y)
            check("\(tab.rawValue): \(name)", value() != before, "\(before) -> \(value())")
            await Tour.shoot("85-\(tab.rawValue)", folder)
        }
        let config = ConfigStore.shared
        await on(.media, -173, 216 + drop, "lyrics off") { "\(config.showLyrics)" }
        await on(.media, -173, 216 + drop, "lyrics on") { "\(config.showLyrics)" }
        await on(.tasks, -258, 94 + drop, "tick") { "\(vm.tasks.items.filter(\.done).count)" }
        await on(.countdown, 180, 53 + drop, "pin") { "\(vm.countdowns.pinnedItem?.title ?? "none")" }
        await on(.currency, 325, 95 + drop, "pin") { config.financePin }
        await on(.clipboard, -212, 89 + drop, "pin") { "\(vm.clipboard.items.filter(\.pinned).count)" }
        await on(.typewriter, -320, 44 + drop, "paper") { "\(config.paper)" }
        await on(.tools, -160, 44 + drop, "timer page") { UserDefaults.standard.string(forKey: "tools.page") ?? "none" }
        await on(.activity, 208, 99 + drop, "first line down") { NotchActivity.order.map { "\($0)" }.joined(separator: " ") }
        vm.tab = .home
        await on(.home, corner(3).x, corner(3).y, "privacy eye") { "\(vm.privacy.coversAll)" }
        await on(.clipboard, 0, 0, "covered, for the picture") { UUID().uuidString }
        vm.privacy.setCoveringAll(false)
        vm.tab = .home
        await on(.home, corner(4).x, corner(4).y, "arrange tiles") { "\(vm.isEditingHome)" }
        vm.isEditingHome = false

        // The same corner on a narrow tab: pin, settings, fold.
        vm.tab = .media
        await Tour.pause(1)
        await click(corner(1).x, corner(1).y)
        check("corner: unpinned", state()?.isKept == false)
        await click(corner(1).x, corner(1).y)
        keep(true)
        if state()?.isOpen != true { open() }
        await Tour.pause(0.8)
        await Tour.shoot("87-corner", folder)
        await click(corner(2).x, corner(2).y)
        check("corner: settings", vm.isShowingSettings)
        SettingsWindow.shared.toggle(vm: vm)
        await Tour.pause(0.8)
        await click(corner(0).x, corner(0).y)
        await Tour.pause(0.6)
        check("corner: fold", state()?.isOpen == false)
        keep(true)
        if state()?.isOpen != true { open() }
        await Tour.pause(0.8)

        await tryRound()
        await tryChats()
        vm.agent.install()
        vm.tab = .agent
        Tour.ask(
            #"{"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls"},"cwd":"/x/krylo"}"#,
            "PermissionRequest"
        )
        await Tour.pause(2)
        let asked = vm.agent.request != nil
        await click(225, 237 + drop)
        check("agent: Allow", asked && vm.agent.request == nil, "asked \(asked)")
        vm.agent.uninstall()

        // Settings: the first card on two pages, there and back.
        SettingsWindow.shared.show(vm: vm, page: .home)
        await Tour.pause(1.5)
        if let window = NSApp.windows.first(where: { $0.title == localized("Krylo Settings") && $0.isVisible }) {
            let middle = window.frame.width / 2
            func card(_ x: CGFloat, _ y: CGFloat) async {
                mouse(.leftMouseDown, x - middle, y, window)
                await Tour.pause(0.06)
                mouse(.leftMouseUp, x - middle, y, window)
                await Tour.pause(0.6)
            }
            let tiles = vm.isOnHome(.music)
            await card(312, 99)
            check("settings: tile off", vm.isOnHome(.music) != tiles)
            await card(312, 99)
            check("settings: tile on", vm.isOnHome(.music) == tiles)
            for kind in [Standby.dateTime, .custom, .week] {
                ConfigStore.shared.standby = kind.rawValue
                SettingsWindow.shared.show(vm: vm, page: .notch)
                await Tour.pause(1.2)
                await Tour.shoot("86-standby-\(kind.rawValue)", folder)
            }
            ConfigStore.shared.standby = "clock"
            vm.weather.forget()
            SettingsWindow.shared.show(vm: vm, page: .weather)
            await Tour.pause(1)
            await Tour.shoot("86-no-city", folder)
            check("weather: city removed", ConfigStore.shared.weatherCity.isEmpty && vm.weather.temperature == nil)
            SettingsWindow.shared.show(vm: vm, page: .tabs)
            await Tour.pause(1)
            keep(true)
            let second = vm.tabOrder[1]
            await card(500, 99)
            check("settings: tab off", !vm.isVisible(second), second.rawValue)
            await card(500, 99)
            check("settings: tab on", vm.isVisible(second), second.rawValue)
            SettingsWindow.shared.show(vm: vm, page: .notch)
            await Tour.pause(1)
            let standby = ConfigStore.shared.standby
            await card(312, 99)
            check("settings: standby card", ConfigStore.shared.standby != standby, ConfigStore.shared.standby)
            ConfigStore.shared.standby = standby
        } else {
            check("settings window", false)
        }
        SettingsWindow.shared.toggle(vm: vm)
        await Tour.pause(0.6)
    }

    /// A button in the top right corner, counted from the right.
    private func corner(_ index: Int) -> CGPoint {
        guard let state = state() else { return .zero }
        return CGPoint(
            x: state.openBodySize.width / 2 - 14 - 2 - 13 - CGFloat(index) * 27, y: state.geometry.headerHeight / 2
        )
    }

    /// The script's heights are from before the header grew to fit buttons.
    var drop: CGFloat {
        guard let geometry = state()?.geometry else { return 0 }
        return geometry.headerHeight - geometry.notchSize.height
    }

    func run() async {
        // Folding and opening.
        keep(false)
        await Tour.pause(1.5)
        if state()?.isOpen == true { open() }
        await Tour.pause(1.2)
        check("folds when the pointer is away", state()?.isOpen == false)
        // Read at once: the real pointer is elsewhere, and a moment later the
        // panel folds because of it.
        if let panel { mouse(.leftMouseDown, 0, 6, panel) }
        await Tour.pause(0.1)
        check("a press on the folded notch opens it", state()?.isOpen == true)
        if let panel { mouse(.leftMouseUp, 0, 6, panel) }
        keep(true)
        await Tour.pause(0.3)
        if state()?.isOpen != true { open() }

        // Home.
        vm.tab = .home
        await Tour.pause(1)
        let running = vm.timers.isRunning
        await click(-32, 112 + drop)
        check("focus: play", vm.timers.isRunning != running)
        await click(-32, 112 + drop)
        let before = vm.timers.duration
        await drag(from: CGPoint(x: 180, y: 104 + drop), to: CGPoint(x: 135, y: 104 + drop))
        check("focus: ruler", vm.timers.duration != before, "\(before / 60) -> \(vm.timers.duration / 60)")
        await click(101, 63 + drop)
        check("focus: break", vm.timers.phase == .rest, vm.timers.phase.rawValue)
        await click(177, 190 + drop)
        check("keep awake", vm.actions.isAwake)
        await Tour.shoot("80-home-pressed", folder)
        await click(177, 190 + drop)
        check("keep awake off", !vm.actions.isAwake)
        let volume = vm.sound.volume
        await drag(from: CGPoint(x: 304, y: 130 + drop), to: CGPoint(x: 304, y: 70 + drop))
        check("volume drag", vm.sound.volume != volume, "\(volume) -> \(vm.sound.volume)")

        // The dock, every icon.
        for tab in vm.dockTabs where tab != vm.tab {
            let point = dock(tab)
            if let panel, let view = panel.contentView {
                let at = NSPoint(x: panel.frame.width / 2 + point.x, y: panel.frame.height - point.y)
                let hit = view.hitTest(at).map { String(describing: Swift.type(of: $0)).prefix(40) } ?? "nothing"
                let body = state()?.openBodySize ?? .zero
                print("TRY     \(tab.rawValue) at \(Int(point.x)),\(Int(point.y)) hit \(hit) body \(Int(body.width))x\(Int(body.height)) playing \(vm.media.isPlaying) timer \(vm.timers.isRunning)")
            }
            await click(point.x, point.y)
            let first = vm.tab
            if first != tab {
                await click(point.x, point.y)
                print("TRY     again: \(vm.tab.rawValue)")
                await Tour.shoot("90-dock-\(tab.rawValue)", folder)
            }
            check("dock: \(tab.rawValue)", first == tab, "got \(first.rawValue)")
            vm.tab = tab
            await Tour.pause(0.9)
        }

        // An icon carried to another place.
        vm.tab = .home
        await Tour.pause(1)
        await Tour.pause(0.8)
        let order = vm.dockTabs
        let grip = dock(order[3]), goal = dock(order[6])
        await drag(from: grip, to: CGPoint(x: goal.x + 4, y: goal.y))
        check("dock: carried", vm.dockTabs.firstIndex(of: order[3]) == 6 && vm.tab == .home,
              vm.dockTabs.map(\.rawValue).joined(separator: " "))
        await Tour.shoot("83-carried", folder)
        vm.resetTabOrder()
        await Tour.pause(0.6)

        // Resting on an icon is not choosing it, and a panel that shrinks from
        // under the pointer stays.
        vm.tab = .typewriter
        await Tour.pause(1)
        let resting = dock(.notes)
        await hover(resting.x, resting.y)
        await Tour.pause(0.4)
        keep(false)
        await Tour.pause(0.8)
        check("dock: hovering does not choose", vm.tab == .typewriter && state()?.isOpen == true, vm.tab.rawValue)
        await press(dock(.shelf).x, dock(.shelf).y)
        await Tour.pause(1.5)
        check("shrinking does not fold", vm.tab == .shelf && state()?.isOpen == true,
              "\(vm.tab.rawValue) open \(state()?.isOpen ?? false)")
        await Tour.shoot("83-shrunk", folder)
        await hover(dock(.shelf).x, dock(.shelf).y)
        await hover(0, 900)
        await Tour.pause(1)
        check("leaving folds", state()?.isOpen == false)
        keep(true)
        if state()?.isOpen != true { open() }

        // And with the real pointer.
        vm.tab = .home
        await Tour.pause(1)
        var missed: [String] = []
        for tab in [NotchViewModel.Tab.media, .tasks, .countdown, .shelf, .notes, .tools] {
            let point = dock(tab)
            await press(point.x, point.y)
            await Tour.pause(1.1)
            if vm.tab != tab { missed.append("\(tab.rawValue) got \(vm.tab.rawValue)") }
        }
        check("dock: with the pointer", missed.isEmpty, missed.joined(separator: ", "))
        if let screen = NSScreen.screens.first {
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                    mouseCursorPosition: CGPoint(x: 10, y: screen.frame.height - 10), mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
        await Tour.pause(0.5)
        await settle()
        await buttons()

        // The settings page about the folded notch folds it.
        keep(true)
        if state()?.isOpen != true { open() }
        await Tour.pause(1)

        // Typing.
        var point = dock(.tasks)
        func keys(_ when: String) {
            print("TRY     keys \(when): tab \(vm.tab.rawValue) wants \(state()?.wantsKeyboard ?? false) accepts \(panel?.acceptsKeyboard ?? false) key \(panel?.isKeyWindow ?? false) open \(state()?.isOpen ?? false) app active \(NSApp.isActive) key window \(NSApp.keyWindow.map { String(describing: Swift.type(of: $0)) } ?? "none")")
        }
        keys("before")
        await click(point.x, point.y)
        keys("after the click")
        await Tour.pause(0.6)
        keys("later")
        check("tasks: panel holds the keyboard", panel?.isKeyWindow == true, "\(panel?.firstResponder.map { String(describing: Swift.type(of: $0)) } ?? "none")")
        let count = vm.tasks.items.count
        await type("Проверка\r", in: panel)
        check("tasks: type and Return", vm.tasks.items.count == count + 1, vm.tasks.items.first?.title ?? "")
        await type("Вторая\r", in: panel)
        check("tasks: the field keeps the caret", vm.tasks.items.count == count + 2)
        point = dock(.typewriter)
        await click(point.x, point.y)
        await Tour.pause(0.8)
        vm.typewriter.newSheet()
        await Tour.pause(0.4)
        print("TRY      typewriter responder", panel?.firstResponder.map { String(describing: Swift.type(of: $0)) } ?? "none")
        await type("Привет, мир\rстрока\u{7F}", in: panel)
        check("typewriter: typing", vm.typewriter.text == "Привет, мир\nстрок", vm.typewriter.text.debugDescription)
        await Tour.shoot("81-typed", folder)
        vm.showTypewriterFullScreen()
        await Tour.pause(1.2)
        let full = NSApp.windows.first { $0 is FullScreenWindow && $0.isVisible }
        await type("!", in: full)
        check("typewriter full screen: typing", vm.typewriter.text.hasSuffix("!"), vm.typewriter.text.debugDescription)
        if let full { await escape(full) }
        check("typewriter full screen: Esc", !(full?.isVisible ?? true))

        // Files over the notch.
        await files()
        await video()
        await rest()
    }

    private func escape(_ window: NSWindow) async {
        if let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ) { NSApp.postEvent(event, atStart: false) }
        await Tour.pause(0.8)
    }

    private func files() async {
        guard let root = panel?.contentView as? NotchRootView, let state = state() else { return }
        let file = URL(fileURLWithPath: "\(folder)/10-home.png")
        keep(false)
        await Tour.pause(1)
        for zone in 0...2 {
            vm.shelf.clear()
            root.onDragEntered?()
            await Tour.pause(0.5)
            let width = state.openBodySize.width
            let x = root.bounds.width / 2 - width / 2 + width * (CGFloat(zone) + 0.5) / 3
            root.onDragMoved?(NSPoint(x: x, y: root.bounds.height - 100))
            await Tour.pause(0.4)
            check("drag: target \(zone)", state.dropZone == zone, "\(String(describing: state.dropZone))")
            await Tour.shoot("82-drop-\(zone)", folder)
            if zone == 1 {
                root.onDragExited?()
                await Tour.pause(1.2)
                check("drag away folds", !state.isActive)
                continue
            }
            _ = root.onDrop?([file])
            await Tour.pause(0.3)
            if zone == 0 {
                check("drop: kept", vm.shelf.items.count == 1)
            } else {
                check("drop: asks the format", vm.tray.step == .formats(file))
                vm.tray.convert(file, to: .jpg)
                await Tour.pause(2)
                check("drop: converted onto the shelf", vm.shelf.items.contains { $0.url.pathExtension == "jpg" })
            }
            await Tour.pause(1.2)
        }
    }

    private func video() async {
        let movie = URL(fileURLWithPath: "\(folder)/movie.mov")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-V", "2", movie.path]
        try? task.run()
        while task.isRunning { await Tour.pause(0.2) }
        guard FileManager.default.fileExists(atPath: movie.path) else {
            check("video recorded", false)
            return
        }
        for format in Converter.formats(for: movie) {
            do {
                let result = try await Converter.convert(movie, to: format)
                check("video -> \(format.rawValue)", true, result.lastPathComponent)
            } catch {
                check("video -> \(format.rawValue)", false, "\(error)")
            }
        }
        try? FileManager.default.removeItem(at: movie)
    }

    /// What it costs folded, with nothing going on.
    private func rest() async {
        keep(false)
        vm.media.pretend(playing: false)
        if state()?.isOpen == true { open() }
        await Tour.pause(5)
        func cpuTime() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
                + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        }
        print("TRY rest: open \(state()?.isOpen == true), tab \(vm.tab), pointer \(NSEvent.mouseLocation)")
        var windows: [Double] = []
        for _ in 0..<4 {
            let start = cpuTime()
            await Tour.pause(10)
            windows.append((cpuTime() - start) / 10 * 100)
        }
        let used = windows.min() ?? 0
        check("folded and idle", used < 1, windows.map { String(format: "%.2f", $0) }.joined(separator: " ") + " % CPU")
        // The cut that is hours away, warned about now: whether the sample
        // schedule has one in the next minutes depends on the clock.
        let minutes = ConfigStore.shared.powerWarnMinutes
        ConfigStore.shared.powerWarnMinutes = 720
        await Tour.pause(3)
        await Tour.shoot("90-power-warning", folder)
        let began = cpuTime()
        await Tour.pause(10)
        let warning = (cpuTime() - began) / 10 * 100
        check("folded with a warning", warning < 1, String(format: "%.2f %% CPU", warning))
        ConfigStore.shared.powerWarnMinutes = minutes
        // Who is awake, when somebody is.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
        task.arguments = ["\(ProcessInfo.processInfo.processIdentifier)", "6", "-mayDie", "-file", "/tmp/krylo-rest.txt"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        while task.isRunning { await Tour.pause(0.2) }
        let report = (try? String(contentsOfFile: "/tmp/krylo-rest.txt", encoding: .utf8)) ?? ""
        for line in report.split(separator: "\n") where line.contains("Krylo") && !line.contains("/") {
            print("TRY who \(line.prefix(170))")
        }
    }
}
#endif
