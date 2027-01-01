import AppKit
import IOKit.pwr_mgt

/// The four buttons on the home page: keep awake, mute, screenshot, lock.
@MainActor
final class QuickActions: ObservableObject {
    @Published private(set) var isAwake = false
    /// Says what just happened, for a moment.
    @Published private(set) var note: String?

    private var assertion: IOPMAssertionID = 0
    private var clearing: Task<Void, Never>?

    /// Holds the display on until pressed again or the app quits — macOS
    /// drops the assertion together with the process that made it.
    func toggleAwake() {
        if isAwake {
            IOPMAssertionRelease(assertion)
            assertion = 0
            isAwake = false
            say(localized("The Mac can sleep again"))
            return
        }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Krylo: keep awake" as CFString,
            &id
        )
        guard result == kIOReturnSuccess else { return }
        assertion = id
        isAwake = true
        say(localized("The Mac stays awake"))
    }

    /// An area picked by hand, to the clipboard. The same tool ⌘⇧⌃4 runs.
    func screenshot() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-c"]
        try? task.run()
    }

    /// The same lock ⌃⌘Q does. Private, looked up at run time; without it the
    /// display is put to sleep, which locks a Mac that asks for a password.
    func lockScreen() {
        typealias Lock = @convention(c) () -> Int32
        if let library = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
           let symbol = dlsym(library, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: Lock.self)()
            return
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = ["displaysleepnow"]
        try? task.run()
    }

    func say(_ text: String) {
        note = text
        clearing?.cancel()
        clearing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if Task.isCancelled { return }
            self?.note = nil
        }
    }
}

/// Apps pinned to the home page and the Tools tab.
@MainActor
enum QuickApps {
    static let limit = 12

    /// What is pinned before anything is chosen: whatever of these is here.
    private static let usual = [
        "com.apple.Safari", "com.google.Chrome", "com.apple.mail", "ru.keepcoder.Telegram",
        "com.apple.Notes", "com.spotify.client", "com.apple.Music", "com.apple.Terminal",
        "com.apple.iCal", "com.apple.finder",
    ]

    static var urls: [URL] {
        let chosen = ConfigStore.shared.quickApps
        if !chosen.isEmpty {
            return chosen.map(URL.init(fileURLWithPath:))
                .filter { FileManager.default.fileExists(atPath: $0.path) }
        }
        return usual.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    }

    static func name(_ url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func open(_ url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func remove(_ url: URL) {
        ConfigStore.shared.quickApps = urls.map(\.path).filter { $0 != url.path }
    }

    static func add() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        var paths = urls.map(\.path)
        for url in panel.urls where !paths.contains(url.path) { paths.append(url.path) }
        ConfigStore.shared.quickApps = Array(paths.prefix(limit))
    }
}
