import AppKit
import SwiftUI

/// The Claude chats of every browser profile that has Krylo's extension:
/// which are at work, and which have answered.
///
/// The extension reads the marks Claude's own sidebar puts on its chats and
/// sends the titles with them, nothing of what is written inside. Chrome
/// starts a small relay (`Sources/KryloClaudeRelay`) that carries this to
/// Krylo's socket.
@MainActor
final class ClaudeChats: ObservableObject {
    @Published private(set) var list: [ClaudeChat] = []
    @Published private(set) var profiles: [ChatBoard.Profile] = []
    @Published private(set) var problem: String?
    /// Of the one profile watched for it.
    @Published private(set) var limits: ClaudeLimits?

    var isOn: Bool { ConfigStore.shared.claudeChats }
    var working: Int { list.count { $0.state == .working } }
    /// Waiting for a person: answered since Krylo looks, or asking.
    var waiting: Int { list.count { $0.state != .working && $0.fresh } }

    /// Chats that have just answered or asked, those of about a second at once.
    var onNews: (([ChatBoard.News]) -> Void)?
    /// A limit has come down to its last tenth.
    var onLow: ((ClaudeLimits, ClaudeLimits.Kind) -> Void)?

    private var board = ChatBoard()
    private var socket: ClaudeSocket?
    /// Which connection speaks for which profile, and from which browser.
    private var lines: [Int: (profile: String, browser: pid_t)] = [:]
    private var settling: Task<Void, Never>?
    private var gathering: Task<Void, Never>?
    private var fresh: [ChatBoard.News] = []

    // MARK: - Lifecycle

    func start() {
        guard isOn, socket == nil else { return }
        if limits == nil, let data = UserDefaults.standard.data(forKey: Self.savedLimits),
           let saved = try? JSONDecoder().decode(ClaudeLimits.self, from: data),
           saved.profile == ConfigStore.shared.claudeLimits {
            limits = saved
        }
        problem = ClaudeExtension.install()
        let greeting: [String: Any] = ["type": "hello", "extension": ClaudeExtension.version]
        let socket = ClaudeSocket(
            greeting: (try? JSONSerialization.data(withJSONObject: greeting)) ?? Data(),
            heard: { [weak self] line, browser, data in
                guard let report = try? JSONDecoder().decode(ChatReport.self, from: data) else { return }
                Task { @MainActor in self?.take(report, line: line, browser: browser) }
            },
            left: { [weak self] line in
                Task { @MainActor in self?.hungUp(line) }
            }
        )
        socket.open()
        self.socket = socket
    }

    func stop() {
        socket?.shut()
        socket = nil
        settling?.cancel()
        gathering?.cancel()
        fresh = []
        lines = [:]
        board.clear()
        publish()
    }

    func connect() {
        ConfigStore.shared.claudeChats = true
        start()
    }

    func disconnect() {
        ConfigStore.shared.claudeChats = false
        ConfigStore.shared.claudeMet = false
        stop()
        ClaudeExtension.uninstall()
    }

    // MARK: - Reports

    func take(_ report: ChatReport, line: Int, browser: pid_t) {
        guard socket != nil else { return }
        if report.off == true {
            board.remove(report.profile.id)
            publish()
            return
        }
        let isNew = lines[line] == nil
        lines[line] = (report.profile.id, browser)
        if isNew { ask(line) }
        if let limits = report.limits, report.profile.id == ConfigStore.shared.claudeLimits {
            take(ClaudeLimits(limits, profile: report.profile.id))
        }
        remember(report.profile.id)
        if !ConfigStore.shared.claudeMet { ConfigStore.shared.claudeMet = true }
        tell(board.take(report, at: Date()))
        publish()
    }

    // MARK: - Limits

    private static let savedLimits = "claude.limits"

    private func take(_ fresh: ClaudeLimits) {
        guard fresh != limits else { return }
        let low = ClaudeLimits.ranLow(from: limits, to: fresh)
        limits = fresh
        UserDefaults.standard.set(try? JSONEncoder().encode(fresh), forKey: Self.savedLimits)
        if let low { onLow?(fresh, low) }
    }

    /// nil watches nobody. The extension of a profile that is not watched
    /// never opens Usage.
    func watchLimits(of profile: String?) {
        ConfigStore.shared.claudeLimits = profile ?? ""
        if limits?.profile != profile { limits = nil }
        for line in lines.keys { ask(line) }
    }

    private func ask(_ line: Int) {
        guard let profile = lines[line]?.profile else { return }
        send(["type": "limits", "on": profile == ConfigStore.shared.claudeLimits], to: line)
    }

    private func send(_ message: [String: Any], to line: Int) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        socket?.send(data, to: line)
    }

    func openUsage() {
        bring(ConfigStore.shared.claudeLimits, to: "/settings/usage", id: "")
    }

    private func hungUp(_ line: Int) {
        guard let profile = lines.removeValue(forKey: line)?.profile else { return }
        // The new connection of a restarted extension may be here already.
        guard !lines.values.contains(where: { $0.profile == profile }) else { return }
        board.lost(profile, at: Date())
        publish()
    }

    private func publish() {
        if list != board.list { list = board.list }
        if profiles != board.profiles { profiles = board.profiles }
        settling?.cancel()
        guard let due = board.due else { return }
        settling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(due.timeIntervalSinceNow, 0) + 0.02))
            guard !Task.isCancelled, let self else { return }
            tell(board.settle(at: Date()))
            publish()
        }
    }

    private func tell(_ news: [ChatBoard.News]) {
        guard !news.isEmpty else { return }
        fresh += news
        guard gathering == nil else { return }
        gathering = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard let self else { return }
            gathering = nil
            let news = fresh
            fresh = []
            if !Task.isCancelled, !news.isEmpty { onNews?(news) }
        }
    }

    // MARK: - Opening

    /// Brings up the window of the right profile with this chat in it.
    func open(_ chat: ClaudeChat) {
        board.read(chat)
        publish()
        bring(chat.profile, to: chat.path, id: chat.id)
    }

    private func bring(_ profile: String, to path: String, id: String) {
        guard let (line, entry) = lines.first(where: { $0.value.profile == profile }) else { return }
        send(["type": "open", "id": id, "path": path], to: line)
        // The extension puts the window first among its own; the browser
        // itself is brought forward from here.
        guard let app = NSRunningApplication(processIdentifier: entry.browser), let url = app.bundleURL else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            NSWorkspace.shared.openApplication(at: url, configuration: .init(), completionHandler: nil)
        }
    }

    // MARK: - Words

    func event(for news: [ChatBoard.News]) -> NotchEvent {
        let asks = news.contains { $0.chat.state == .asks }
        let planets = news.prefix(3).map { color(of: $0.chat.profile) }
        if news.count == 1, let one = news.first {
            var words = [asks ? localized("is waiting for you") : Self.answered(in: one.chat.took)]
            if profiles.count > 1 { words.append(one.profile) }
            return NotchEvent(
                symbol: asks ? "questionmark" : "checkmark", tint: Look.sky, title: one.chat.title,
                detail: words.joined(separator: ", "), tab: .agent, planets: planets
            )
        }
        return NotchEvent(
            symbol: asks ? "questionmark" : "checkmark", tint: Look.sky,
            title: asks
                ? localized("Chats waiting for you: %d", news.count)
                : localized("Chats answered: %d", news.count),
            detail: news.map(\.chat.title).joined(separator: ", "), tab: .agent, planets: planets
        )
    }

    static func title(left: Int) -> String {
        ConfigStore.shared.limitsAsUsed
            ? localized("Claude: %d%% used", 100 - left)
            : localized("Claude: %d%% left", left)
    }

    static func event(for limits: ClaudeLimits, _ kind: ClaudeLimits.Kind) -> NotchEvent {
        let left = (kind == .week ? limits.week : limits.session) ?? 0
        var words = kind == .week ? localized("for the week") : localized("for five hours")
        if kind == .session, let ends = limits.sessionEnds {
            words += ", " + localized("until %@", ends.formatted(ClaudeLimits.clock))
        }
        return NotchEvent(
            symbol: "gauge.with.dots.needle.0percent", tint: Look.bad, title: title(left: left),
            detail: words, tab: .agent, left: left
        )
    }

    private static func answered(in seconds: TimeInterval?) -> String {
        guard let seconds else { return localized("answered") }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return localized("answered in under a minute") }
        return localized(
            "answered in %@", minutes < 60 ? localized("%d min", minutes) : localized("%d h", minutes / 60)
        )
    }

    // MARK: - Colours

    private static let order = "claude.profiles"
    private static let colors = ["#FFB84D", "#9CC4FF", "#7FD6C2", "#C9A6FF", "#FF9EC2"]
        .map { Color(hex: $0) ?? .white }

    /// A profile keeps the colour it was given when it first appeared.
    func color(of profile: String) -> Color {
        let known = UserDefaults.standard.stringArray(forKey: Self.order) ?? []
        return Self.colors[(known.firstIndex(of: profile) ?? 0) % Self.colors.count]
    }

    private func remember(_ profile: String) {
        let known = UserDefaults.standard.stringArray(forKey: Self.order) ?? []
        if !known.contains(profile) { UserDefaults.standard.set(known + [profile], forKey: Self.order) }
    }

    /// A ring for every profile, a planet for every chat of it at work.
    var rings: [OrbitRing] {
        profiles.map { profile in
            OrbitRing(
                color: color(of: profile.id),
                planets: list.count { $0.profile == profile.id && $0.state == .working }
            )
        }
    }
}

/// Krylo's extension on disk, and the note that tells browsers which program
/// it may talk to.
enum ClaudeExtension {
    private static let host = "com.prspkn.krylo"
    /// Fixed by the key in the manifest.
    private static let id = "pmakgplhdfdncmmoaofbaclgggfifmhp"

    /// Where browsers keep such notes, for those that are installed.
    private static let browsers = [
        "Google/Chrome", "Google/Chrome Beta", "Google/Chrome Canary", "Chromium", "Arc/User Data",
        "BraveSoftware/Brave-Browser", "Microsoft Edge", "Vivaldi", "com.operasoftware.Opera", "Comet",
    ]

    /// A copy outside the app: browsers remember the folder, and the app is
    /// replaced with every update.
    static let folder = Support.folder.appendingPathComponent("Chrome Extension", isDirectory: true)
    private static let original = Bundle.main.resourceURL?.appendingPathComponent("Extension", isDirectory: true)
    private static let relay = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/krylo-claude")

    static let version = original.flatMap(version(in:)) ?? ""

    private static func version(in folder: URL) -> String? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return manifest["version"] as? String
    }

    private static var notes: [URL] {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return browsers.map { support.appendingPathComponent($0, isDirectory: true) }
            .filter { fm.fileExists(atPath: $0.path) }
            .map { $0.appendingPathComponent("NativeMessagingHosts/\(host).json") }
    }

    /// nil when all went well.
    static func install() -> String? {
        let fm = FileManager.default
        guard let original, fm.fileExists(atPath: relay.path) else {
            return localized("This build has no browser extension in it")
        }
        do {
            if version(in: folder) != version {
                // File by file: the browser holds on to this very folder.
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                for file in try fm.contentsOfDirectory(atPath: original.path) {
                    let target = folder.appendingPathComponent(file)
                    try? fm.removeItem(at: target)
                    try fm.copyItem(at: original.appendingPathComponent(file), to: target)
                }
            }
            let note: [String: Any] = [
                "name": host, "description": "Krylo", "path": relay.path, "type": "stdio",
                "allowed_origins": ["chrome-extension://\(id)/"],
            ]
            let data = try JSONSerialization.data(
                withJSONObject: note, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
            let files = notes
            if files.isEmpty { return localized("No Chrome or a browser like it was found") }
            for file in files where (try? Data(contentsOf: file)) != data {
                try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// The folder stays: a browser whose extension vanished complains.
    static func uninstall() {
        for file in notes { try? FileManager.default.removeItem(at: file) }
    }

    /// The page where extensions are added. Chrome takes its own addresses
    /// only from itself, sometimes; the address is copied in case it does not.
    @MainActor
    static func openBrowserPage() {
        let address = "chrome://extensions"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome"),
              let url = URL(string: address) else { return }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    @MainActor
    static func showFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }
}
