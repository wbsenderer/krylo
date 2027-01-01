import Foundation

struct Countdown: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var symbol: String
    var color: String
    var created = Date()
    /// When it runs out; while paused, `left` holds instead.
    var due: Date
    var left: TimeInterval?

    var isPaused: Bool { left != nil }

    func remaining(at now: Date = Date()) -> TimeInterval {
        max(0, left ?? due.timeIntervalSince(now))
    }

    /// 0…1 from the moment it was added.
    func progress(at now: Date = Date()) -> Double {
        let total = due.timeIntervalSince(created)
        guard total > 0 else { return 1 }
        return min(max(1 - remaining(at: now) / total, 0), 1)
    }

    /// "12 д 4:59:52", "1:02:03".
    static func text(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        let days = whole / 86_400
        let rest = TimerStore.clock(TimeInterval(whole % 86_400), countdown: true)
        return days > 0 ? localized("%d d", days) + " " + rest : rest
    }
}

/// Days and hours until something: a trip, a deadline. In `countdowns.json`.
@MainActor
final class CountdownStore: ObservableObject {
    @Published private(set) var items: [Countdown] = []
    /// The one the folded notch shows.
    @Published private(set) var pinned: Countdown.ID?

    static let symbols = [
        "star.fill", "heart.fill", "birthday.cake.fill", "airplane", "flag.fill", "gift.fill",
        "graduationcap.fill", "briefcase.fill", "cup.and.saucer.fill", "bolt.fill", "book.fill", "car.fill",
    ]

    private static let file = Support.file("countdowns.json")
    private static let pinKey = "countdown.pinned"
    private let saves = DebouncedWrite()

    init() {
        if let data = try? Data(contentsOf: Self.file),
           let stored = try? JSONDecoder().decode([Countdown].self, from: data) {
            items = stored
        }
        pinned = UserDefaults.standard.string(forKey: Self.pinKey).flatMap(UUID.init(uuidString:))
    }

    var pinnedItem: Countdown? { items.first { $0.id == pinned } }

    func add(title: String, symbol: String, color: String, due: Date) {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = Countdown(title: text.isEmpty ? localized("Countdown") : text, symbol: symbol, color: color, due: due)
        items.append(item)
        items.sort { $0.remaining() < $1.remaining() }
        save()
    }

    func togglePause(_ id: Countdown.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if let left = items[index].left {
            let total = items[index].due.timeIntervalSince(items[index].created)
            items[index].due = Date().addingTimeInterval(left)
            items[index].created = items[index].due.addingTimeInterval(-total)
            items[index].left = nil
        } else {
            items[index].left = items[index].remaining()
        }
        save()
    }

    func togglePin(_ id: Countdown.ID) {
        pinned = pinned == id ? nil : id
        UserDefaults.standard.set(pinned?.uuidString, forKey: Self.pinKey)
    }

    func remove(_ id: Countdown.ID) {
        items.removeAll { $0.id == id }
        if pinned == id { togglePin(id) }
        save()
    }

    private func save() {
        saves.schedule { [weak self] in self?.persist() }
    }

    func flush() { saves.flush() }

    private func persist() {
        try? JSONEncoder().encode(items).write(to: Self.file, options: .atomic)
    }
}
