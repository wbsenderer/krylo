import Foundation

/// Short commands from the Tools tab. Each runs in its own login shell in the
/// home folder, or wherever the last `cd` went, and can be stopped.
@MainActor
final class ShellStore: ObservableObject {
    struct Preset: Identifiable {
        let title: String
        let command: String
        var id: String { command }
    }

    static var presets: [Preset] {
        [
            Preset(title: localized("Disk Space"), command: "df -h /"),
            Preset(title: localized("Check Internet"), command: "ping -c 4 google.com"),
            Preset(title: localized("My IP"), command: "curl -s https://api.ipify.org; echo"),
            Preset(title: localized("Uptime"), command: "uptime"),
        ]
    }

    @Published private(set) var output = ""
    @Published private(set) var isRunning = false
    @Published private(set) var folder = FileManager.default.homeDirectoryForCurrentUser
    private(set) var history: [String] = []

    private var process: Process?
    private static let limit = 20_000

    func run(_ text: String) {
        let command = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty, !isRunning else { return }
        history.append(command)
        if command == "clear" {
            output = ""
            return
        }
        append("$ \(command)\n")
        if command == "cd" || command.hasPrefix("cd ") , !command.contains("&&"), !command.contains(";") {
            move(to: String(command.dropFirst(2)).trimmingCharacters(in: .whitespaces))
            return
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/zsh")
        task.arguments = ["-lc", command]
        task.currentDirectoryURL = folder
        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "dumb"
        environment["LC_ALL"] = "en_US.UTF-8"
        task.environment = environment
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        // Anything that asks a question gets "end of input" instead of a wait
        // nobody can answer.
        task.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { @Sendable [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let piece = String(decoding: data, as: UTF8.self)
            Task { @MainActor in self?.append(piece) }
        }
        task.terminationHandler = { @Sendable [weak self] finished in
            let status = finished.terminationStatus
            Task { @MainActor in
                // The last of the output is still on its way through the pipe.
                try? await Task.sleep(for: .milliseconds(80))
                self?.finished(status)
            }
        }
        do {
            try task.run()
            process = task
            isRunning = true
        } catch {
            append(error.localizedDescription + "\n")
        }
    }

    func stop() {
        process?.terminate()
    }

    func clear() { output = "" }

    private func finished(_ status: Int32) {
        process = nil
        isRunning = false
        if status != 0 { append(localized("Finished with code %d", Int(status)) + "\n") }
        if !output.hasSuffix("\n") { append("\n") }
    }

    private func move(to path: String) {
        let clean = path.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        let target: URL
        if clean.isEmpty || clean == "~" {
            target = FileManager.default.homeDirectoryForCurrentUser
        } else if clean.hasPrefix("/") || clean.hasPrefix("~") {
            target = URL(fileURLWithPath: (clean as NSString).expandingTildeInPath)
        } else {
            target = folder.appendingPathComponent(clean).standardizedFileURL
        }
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder), isFolder.boolValue {
            folder = target
            append(target.path + "\n")
        } else {
            append(localized("No such folder") + "\n")
        }
    }

    private func append(_ text: String) {
        output += text
        if output.count > Self.limit { output = String(output.suffix(Self.limit)) }
    }
}
