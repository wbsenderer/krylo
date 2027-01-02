#if TOUR
import AppKit

/// A browser profile for the tour: speaks Chrome's side of the conversation
/// to the real relay from the bundle, which carries it to the real socket.
@MainActor
final class TourProfile {
    private let task = Process()
    private let input = Pipe()
    private let output = Pipe()
    let id = UUID().uuidString
    let name: String

    init(_ name: String) {
        self.name = name
        task.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/krylo-claude")
        task.standardInput = input
        task.standardOutput = output
        do { try task.run() } catch { print("TRY FAIL relay: \(error)") }
    }

    func say(_ chats: [(id: String, title: String, state: String)], quiet: [String] = [], tabs: Int = 1,
             used: (session: Double, week: Double)? = nil) {
        var message: [String: Any] = [
            "type": "state", "version": "1.0.0", "profile": ["id": id, "name": name], "tabs": tabs,
            "chats": chats.map { ["id": $0.id, "path": "/chat/" + $0.id, "title": $0.title, "state": $0.state] },
            "quiet": quiet,
        ]
        if let used {
            let now = Date().timeIntervalSince1970
            message["limits"] = [
                "session": ["used": used.session, "ends": now + 11_640], "week": ["used": used.week, "day": 7], "at": now,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        input.fileHandleForWriting.write(withUnsafeBytes(of: UInt32(data.count)) { Data($0) } + data)
    }

    /// What Krylo has said since the last time; does not wait for more.
    func heard() -> String {
        let descriptor = output.fileHandleForReading.fileDescriptor
        _ = fcntl(descriptor, F_SETFL, O_NONBLOCK)
        var bytes = [UInt8](repeating: 0, count: 8192)
        let count = read(descriptor, &bytes, bytes.count)
        return String(decoding: bytes.prefix(max(count, 0)), as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
    }

    func leave() { try? input.fileHandleForWriting.close() }
    var isRunning: Bool { task.isRunning }
}

extension TourHands {
    /// Claude chats from the relay to the notch and back.
    func tryChats() async {
        let chats = vm.chats
        try? FileManager.default.createDirectory(
            at: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Google/Chrome"), withIntermediateDirectories: true
        )
        vm.tab = .agent
        await Tour.pause(1)
        await Tour.shoot("60-chats-offer", folder)
        chats.connect()
        await Tour.pause(1.5)
        check("chats: installed", chats.problem == nil, chats.problem ?? "")
        await Tour.shoot("61-chats-setup", folder)

        let home = TourProfile("maks"), work = TourProfile("Работа")
        home.say([("a1", "MacOS APP", "working"), ("a2", "Orebody", "working"), ("a3", "FORMA", "unread")])
        work.say([("b1", "Тексты для рассылки на январь", "working")])
        await Tour.pause(1.5)
        check("chats: both profiles", chats.profiles.count == 2, "\(chats.profiles.map(\.name))")
        check("chats: three at work", chats.working == 3 && chats.waiting == 0, "\(chats.list.map(\.title))")
        check("chats: greeted", home.heard().contains("hello"))
        await Tour.shoot("62-chats-list", folder)
        let three = [("a1", "MacOS APP", "working"), ("a2", "Orebody", "working"), ("a3", "FORMA", "unread")]
        // The gear, and the first profile in the list behind it.
        await click(268, 43 + drop)
        await Tour.pause(0.8)
        await Tour.shoot("62-limits-choose", folder)
        await click(0, 82 + drop)
        await Tour.pause(0.6)
        check("limits: chosen", ConfigStore.shared.claudeLimits == home.id, ConfigStore.shared.claudeLimits)
        check("limits: asked of the browser", home.heard().contains("limits"))
        await click(255, 275 + drop)
        await Tour.pause(0.8)
        await Tour.shoot("62-limits-waiting", folder)
        home.say(three, used: (38, 85))
        await Tour.pause(0.8)
        check("limits: taken", chats.limits?.week == 15 && chats.limits?.session == 62)
        await Tour.shoot("62-limits", folder)
        home.say(three, used: (38, 95))
        await Tour.pause(0.8)
        check("limits: running low is news", vm.events.current?.left == 5, vm.events.current?.title ?? "none")
        await Tour.shoot("62-limits-low", folder)
        vm.events.play(.limits)
        vm.tab = .activity
        await Tour.pause(0.8)
        await Tour.shoot("63-chats-activity", folder)

        // Claude's own switch: out of the folded notch, still in the list.
        ConfigStore.shared.activities = ["agent", "timer", "music", "countdown"]
        await Tour.pause(0.8)
        await click(253, 100 + drop)
        await Tour.pause(0.6)
        check("activity: switched off", !NotchActivity.agent.isAllowed)
        await Tour.shoot("63-activity-off", folder)
        keep(false)
        vm.fold()
        await Tour.pause(4)
        await Tour.shoot("64-claude-off-folded", folder)
        ConfigStore.shared.activitiesOff = []
        await Tour.pause(1)
        await Tour.shoot("64-chats-folded", folder)
        vm.events.play(.limits)
        await Tour.pause(0.8)
        await Tour.shoot("64-limit-toast", folder)
        vm.events.dismiss()
        home.say([("a1", "MacOS APP", "working")], quiet: ["a2", "a3"])
        await Tour.pause(3.6)
        check("chats: news", vm.events.current?.title == "Orebody", vm.events.current?.title ?? "none")
        await Tour.shoot("65-chats-answered", folder)
        vm.events.play(.chat)
        for frame in 1...4 {
            await Tour.pause(0.12)
            await Tour.shoot("65-flight-\(frame)", folder)
        }
        vm.events.show(chats.event(for: [.init(chat: chats.list[0], profile: "maks")]), for: 6)
        vm.tab = .home
        keep(true)
        if state()?.isOpen != true { open() }
        await Tour.pause(1.5)
        check("chats: opens on the news", vm.tab == .agent && state()?.isOpen == true, "\(vm.tab)")
        await Tour.shoot("66-chats-list-answered", folder)
        check("chats: answered on top", chats.list.first?.id == "a2")
        await pressFirstChat()
        await Tour.pause(0.6)
        check("chats: read", !chats.list.contains { $0.id == "a2" })
        check("chats: asks the browser", home.heard().contains("/chat/a2"))

        keep(false)
        vm.fold()
        vm.events.dismiss()
        await Tour.pause(1)
        home.say([], quiet: ["a1"])
        work.say([], quiet: ["b1"])
        await Tour.pause(3.6)
        check("chats: several at once", chats.waiting == 2, vm.events.current?.title ?? "none")
        await Tour.shoot("67-chats-several", folder)
        vm.events.dismiss()
        vm.media.pretend(playing: false)
        vm.countdowns.pinnedItem.map { vm.countdowns.togglePin($0.id) }
        await Tour.pause(4)
        await Tour.shoot("68-chats-waiting", folder)

        work.leave()
        await Tour.pause(0.8)
        check("chats: the relay leaves with the browser", !work.isRunning)
        keep(true)
        if state()?.isOpen != true { open() }
        vm.tab = .agent
        chats.disconnect()
        await Tour.pause(1)
        check("chats: disconnected", chats.list.isEmpty && !home.isRunning)
    }
}
#endif
