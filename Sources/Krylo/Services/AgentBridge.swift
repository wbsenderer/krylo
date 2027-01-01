import AppKit

/// Claude Code in the notch: what it is doing, and its permission questions
/// with the answers one click away.
///
/// Claude Code runs "hooks" — commands of the user's choosing — at set moments
/// and hands them JSON. Krylo's hook drops that JSON into a folder this class
/// watches. For a permission question the hook waits for an answer file and
/// prints it, which answers the question; with no answer in a minute, or with
/// Krylo not running, it prints nothing and Claude Code asks in the terminal
/// as it always did.
///
/// Nothing is approved on its own. Only a press on the button writes "allow".
@MainActor
final class AgentBridge: ObservableObject {
    struct Request: Identifiable, Equatable {
        let id: String
        let tool: String
        let summary: String
        let project: String
        let at: Date
        /// Rules Claude Code itself proposes for "don't ask again".
        let hasSuggestions: Bool
    }

    struct Entry: Identifiable, Equatable {
        let id = UUID()
        let text: String
    }

    enum State { case idle, working, asking, finished }

    @Published private(set) var state: State = .idle
    @Published private(set) var request: Request?
    @Published private(set) var log: [Entry] = []
    @Published private(set) var project = ""
    @Published private(set) var isInstalled = false
    @Published private(set) var problem: String?

    /// Raised when a question arrives, so the panel can turn to it.
    var onRequest: (() -> Void)?

    private static let folder = Support.directory("agent")
    private static let inbox = Support.directory("agent/in")
    private static let outbox = Support.directory("agent/out")
    private static let script = folder.appendingPathComponent("krylo-hook.sh")
    private static let settings = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/settings.json")
    private static let events = ["PermissionRequest", "PreToolUse", "UserPromptSubmit", "Stop"]
    /// How long the hook waits for a press before handing the question back.
    private static let patience = 60

    private var source: DispatchSourceFileSystemObject?
    private var suggestions: [String: Any] = [:]
    private var queue: [Request] = []
    private var quiet: Task<Void, Never>?
    private var expiry: Task<Void, Never>?

    // MARK: - Lifecycle

    func start() {
        isInstalled = Self.hookIsInSettings()
        guard isInstalled, source == nil else { return }
        try? String(ProcessInfo.processInfo.processIdentifier)
            .write(to: Self.folder.appendingPathComponent("pid"), atomically: true, encoding: .utf8)
        // Questions from before the launch have nobody waiting any more.
        for file in Self.files(in: Self.inbox) { try? FileManager.default.removeItem(at: file) }
        let descriptor = open(Self.inbox.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readInbox() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
        try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent("pid"))
    }

    // MARK: - Inbox

    private static func files(in folder: URL) -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "json" }
    }

    private func readInbox() {
        for file in Self.files(in: Self.inbox).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let data = try? Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file)
            guard let data,
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            handle(object, id: file.deletingPathExtension().lastPathComponent)
        }
    }

    private func handle(_ object: [String: Any], id: String) {
        let event = object["hook_event_name"] as? String ?? ""
        let folder = (object["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        if !folder.isEmpty { project = folder }
        let tool = object["tool_name"] as? String ?? ""
        let input = object["tool_input"] as? [String: Any] ?? [:]
        switch event {
        case "PermissionRequest":
            let proposed = object["permission_suggestions"] as? [Any] ?? []
            if !proposed.isEmpty { suggestions[id] = proposed }
            let item = Request(
                id: id, tool: tool, summary: Self.summary(tool, input), project: folder,
                at: Date(), hasSuggestions: !proposed.isEmpty
            )
            if request == nil { ask(item) } else { queue.append(item) }
        case "PreToolUse":
            note(Self.step(tool, input))
            if state != .asking { state = .working }
            quietLater()
        case "UserPromptSubmit":
            log = []
            note(localized("Got a task"))
            if state != .asking { state = .working }
            quietLater()
        case "Stop":
            note(localized("Finished its turn"))
            if request == nil {
                state = .finished
                quietLater(after: 20)
            }
        default:
            break
        }
    }

    private func ask(_ item: Request) {
        request = item
        state = .asking
        quiet?.cancel()
        onRequest?()
        NSSound(named: NSSound.Name("Pop"))?.play()
        expiry?.cancel()
        expiry = Task { [weak self] in
            let left = Double(Self.patience) - Date().timeIntervalSince(item.at)
            try? await Task.sleep(for: .seconds(max(left, 0)))
            if Task.isCancelled { return }
            self?.advance()
        }
    }

    /// The question on screen is settled; the next one, if any, takes its place.
    private func advance() {
        expiry?.cancel()
        if let request { suggestions[request.id] = nil }
        request = nil
        while !queue.isEmpty {
            let next = queue.removeFirst()
            if Date().timeIntervalSince(next.at) < Double(Self.patience) - 3 {
                ask(next)
                return
            }
        }
        state = .working
        quietLater()
    }

    private func note(_ text: String) {
        guard log.last?.text != text else { return }
        log.append(Entry(text: text))
        if log.count > 6 { log.removeFirst(log.count - 6) }
    }

    /// A session that was closed never says so.
    private func quietLater(after seconds: Double = 180) {
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            self?.state = .idle
        }
    }

    // MARK: - Answers

    func allow(always: Bool = false) {
        guard let request else { return }
        var decision: [String: Any] = ["behavior": "allow"]
        if always, let rules = suggestions[request.id] { decision["updatedPermissions"] = rules }
        answer(request, decision)
        note(localized("Allowed: %@", request.summary))
        advance()
    }

    func deny() {
        guard let request else { return }
        answer(request, ["behavior": "deny", "message": "The user declined this from Krylo."])
        note(localized("Declined: %@", request.summary))
        advance()
    }

    /// Lets the hook go at once: Claude Code then asks in the terminal.
    func handBack() {
        guard let request else { return }
        write(Data(), for: request.id)
        advance()
    }

    private func answer(_ request: Request, _ decision: [String: Any]) {
        let body: [String: Any] = [
            "hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision] as [String: Any],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        write(data, for: request.id)
    }

    private func write(_ data: Data, for id: String) {
        try? data.write(to: Self.outbox.appendingPathComponent(id + ".json"), options: .atomic)
    }

    // MARK: - Words

    private static func summary(_ tool: String, _ input: [String: Any]) -> String {
        if let command = input["command"] as? String { return command }
        if let path = (input["file_path"] ?? input["path"]) as? String { return "\(tool) \(path)" }
        if let url = input["url"] as? String { return "\(tool) \(url)" }
        return tool
    }

    private static func step(_ tool: String, _ input: [String: Any]) -> String {
        let file = ((input["file_path"] ?? input["path"]) as? String)
            .map { URL(fileURLWithPath: $0).lastPathComponent }
        switch tool {
        case "Bash":
            let line = (input["command"] as? String ?? "").split(separator: "\n").first.map(String.init) ?? ""
            return localized("Runs %@", String(line.prefix(60)))
        case "Read": return localized("Reads %@", file ?? "")
        case "Edit", "MultiEdit", "Write", "NotebookEdit": return localized("Edits %@", file ?? "")
        case "Grep", "Glob": return localized("Searches the code")
        case "WebFetch", "WebSearch": return localized("Searches the web")
        default: return tool
        }
    }

    // MARK: - Installing the hook

    private static let scriptBody = """
    #!/bin/sh
    # Krylo's hook for Claude Code. Remove it in Krylo: AI tab, Disconnect.
    # Prints nothing unless a button was pressed in Krylo, and nothing means
    # "ask in the terminal as usual".
    DIR="$(cd "$(dirname "$0")" && pwd)"
    PID="$(cat "$DIR/pid" 2>/dev/null)"
    [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null || exit 0
    ID="$(date +%s)-$(uuidgen)"
    cat > "$DIR/$ID.tmp"
    mv "$DIR/$ID.tmp" "$DIR/in/$ID.json"
    [ "$1" = "PermissionRequest" ] || exit 0
    WAITED=0
    while [ "$WAITED" -lt 240 ]; do
        if [ -f "$DIR/out/$ID.json" ]; then
            cat "$DIR/out/$ID.json"
            rm -f "$DIR/out/$ID.json"
            exit 0
        fi
        sleep 0.25
        WAITED=$((WAITED + 1))
    done
    exit 0
    """

    private static func readSettings() -> [String: Any]? {
        guard FileManager.default.fileExists(atPath: settings.path) else { return [:] }
        guard let data = try? Data(contentsOf: settings) else { return nil }
        if data.isEmpty { return [:] }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func hookIsInSettings() -> Bool {
        guard let text = try? String(contentsOf: settings, encoding: .utf8) else { return false }
        return text.contains("krylo-hook.sh")
    }

    /// Adds Krylo's entries next to whatever hooks are already there. The old
    /// file is kept beside it as `settings.json.krylo-backup`.
    func install() {
        problem = nil
        guard var root = Self.readSettings() else {
            problem = localized("~/.claude/settings.json cannot be read, so it was left alone")
            return
        }
        do {
            try Self.scriptBody.write(to: Self.script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Self.script.path)
            var hooks = Self.withoutKrylo(root["hooks"] as? [String: Any] ?? [:])
            for event in Self.events {
                var groups = hooks[event] as? [Any] ?? []
                let entry: [String: Any] = [
                    "type": "command",
                    "command": "'\(Self.script.path)' \(event)",
                    "timeout": event == "PermissionRequest" ? Self.patience + 15 : 10,
                ]
                groups.append(["hooks": [entry]] as [String: Any])
                hooks[event] = groups
            }
            root["hooks"] = hooks
            try Self.writeSettings(root)
            isInstalled = true
            start()
        } catch {
            problem = error.localizedDescription
        }
    }

    func uninstall() {
        problem = nil
        guard var root = Self.readSettings() else { return }
        let hooks = Self.withoutKrylo(root["hooks"] as? [String: Any] ?? [:])
        root["hooks"] = hooks.isEmpty ? nil : hooks
        do {
            try Self.writeSettings(root)
            stop()
            isInstalled = false
            state = .idle
            log = []
        } catch {
            problem = error.localizedDescription
        }
    }

    private static func withoutKrylo(_ hooks: [String: Any]) -> [String: Any] {
        var clean: [String: Any] = [:]
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else {
                clean[event] = value
                continue
            }
            let kept = groups.filter { group in
                let commands = group["hooks"] as? [[String: Any]] ?? []
                return !commands.contains { ($0["command"] as? String ?? "").contains("krylo-hook.sh") }
            }
            if !kept.isEmpty { clean[event] = kept }
        }
        return clean
    }

    private static func writeSettings(_ root: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: settings.path) {
            let backup = settings.appendingPathExtension("krylo-backup")
            if !fm.fileExists(atPath: backup.path) { try fm.copyItem(at: settings, to: backup) }
        }
        let data = try JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try data.write(to: settings, options: .atomic)
    }
}
