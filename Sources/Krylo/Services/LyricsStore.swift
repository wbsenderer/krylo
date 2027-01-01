import Foundation

/// Time-synced lyrics of whatever plays, from LRCLIB — an open database that
/// needs no key. Asked once per track, and only when something wants to show
/// them: the Music tab or the stage.
@MainActor
final class LyricsStore: ObservableObject {
    struct Line: Identifiable, Equatable, Sendable {
        let id: Int
        let time: TimeInterval
        let text: String
    }

    enum Status: Equatable {
        case idle, loading, ready, missing, failed
    }

    @Published private(set) var lines: [Line] = []
    @Published private(set) var status: Status = .idle
    /// Shifted by hand when the text runs ahead or behind; per track.
    @Published private(set) var offset: TimeInterval = 0

    private var key = ""
    private var task: Task<Void, Never>?
    private var cache: [String: [Line]] = [:]

    func load(title: String, artist: String, album: String, duration: TimeInterval, key: String) {
        guard !title.isEmpty else { return }
        if key == self.key, status != .failed { return }
        self.key = key
        offset = 0
        task?.cancel()
        if let known = cache[key] {
            lines = known
            status = known.isEmpty ? .missing : .ready
            return
        }
        lines = []
        status = .loading
        task = Task { [weak self] in
            do {
                let found = try await Self.fetch(title: title, artist: artist, album: album, duration: duration)
                guard !Task.isCancelled, let self, self.key == key else { return }
                self.cache[key] = found
                self.lines = found
                self.status = found.isEmpty ? .missing : .ready
            } catch {
                guard !Task.isCancelled, let self, self.key == key else { return }
                self.status = .failed
            }
        }
    }

    func clear() {
        task?.cancel()
        key = ""
        lines = []
        status = .idle
        offset = 0
    }

    func shift(by seconds: TimeInterval) {
        offset = min(max(offset + seconds, -10), 10)
    }

    /// The line being sung at `position`, nil before the first.
    func index(at position: TimeInterval) -> Int? {
        let time = position + offset
        var found: Int?
        for line in lines {
            if line.time > time { break }
            found = line.id
        }
        return found
    }

    /// Words of a line and the one being sung. LRCLIB times whole lines, so
    /// the words share the line's time by their length.
    func word(at position: TimeInterval) -> (line: Int, word: Int)? {
        guard let index = index(at: position), index < lines.count else { return nil }
        let line = lines[index]
        let words = Self.words(line.text)
        guard !words.isEmpty else { return (index, 0) }
        let end = index + 1 < lines.count ? lines[index + 1].time : line.time + 4
        // A long gap after a line is a pause in the song, not a slow line.
        let length = min(max(end - line.time, 0.4), Double(words.count) * 0.55 + 0.6)
        let weights = words.map { Double($0.count) + 1.5 }
        let total = weights.reduce(0, +)
        let passed = min(max((position + offset - line.time) / length, 0), 0.999) * total
        var sum = 0.0
        for (i, weight) in weights.enumerated() {
            sum += weight
            if passed < sum { return (index, i) }
        }
        return (index, words.count - 1)
    }

    nonisolated static func words(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == " " || $0 == "\u{00A0}" }).map(String.init)
    }

    // MARK: - Network

    private struct Record: Decodable, Sendable {
        let duration: Double?
        let syncedLyrics: String?
    }

    nonisolated private static func fetch(
        title: String, artist: String, album: String, duration: TimeInterval
    ) async throws -> [Line] {
        if !artist.isEmpty {
            var items = [
                URLQueryItem(name: "track_name", value: title),
                URLQueryItem(name: "artist_name", value: artist),
            ]
            if duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
            if let data = try await request("get", items),
               let record = try? JSONDecoder().decode(Record.self, from: data),
               let synced = record.syncedLyrics {
                let lines = parse(synced)
                if !lines.isEmpty { return lines }
            }
        }
        // Not under that exact name and length: search, nearest length wins.
        let clean = cleaned(title)
        var items = [URLQueryItem(name: "track_name", value: clean)]
        if !artist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        } else {
            items = [URLQueryItem(name: "q", value: clean)]
        }
        guard let data = try await request("search", items),
              let records = try? JSONDecoder().decode([Record].self, from: data)
        else { return [] }
        let best = records
            .filter { !($0.syncedLyrics ?? "").isEmpty }
            .min { abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration) }
        guard let best, let synced = best.syncedLyrics else { return [] }
        // A live take twice as long would run away from the song at once.
        if duration > 0, let length = best.duration, abs(length - duration) > 12 { return [] }
        return parse(synced)
    }

    /// nil for "no such track".
    nonisolated private static func request(_ path: String, _ items: [URLQueryItem]) async throws -> Data? {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")
        components?.queryItems = items
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Krylo (https://github.com/wbsenderer/krylo)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { return nil }
        guard code == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// "Song (feat. X) - Remastered 2011" → "Song".
    nonisolated static func cleaned(_ title: String) -> String {
        var text = title
        for mark in [" (feat", " [feat", " (ft", " - Remaster", " - Live", " (Official", " [Official"] {
            if let range = text.range(of: mark, options: .caseInsensitive) {
                text = String(text[..<range.lowerBound])
            }
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// "[01:23.45] words" per line; several stamps may share one text.
    nonisolated static func parse(_ source: String) -> [Line] {
        var found: [(TimeInterval, String)] = []
        for raw in source.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var stamps: [TimeInterval] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let inside = rest[rest.index(after: rest.startIndex)..<close]
                let parts = inside.split(separator: ":")
                guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) else { break }
                stamps.append(m * 60 + s)
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for stamp in stamps { found.append((stamp, text)) }
        }
        found.sort { $0.0 < $1.0 }
        return found.enumerated().map { Line(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }
}
