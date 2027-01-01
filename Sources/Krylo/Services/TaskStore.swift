import Foundation

struct TaskItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var color: String
    /// On this week's list rather than today's.
    var later = false
    var done = false
    var created = Date()
    /// "18:00", taken out of what was typed.
    var time: String?
}

/// A short list of things to do, kept in `tasks.json`.
@MainActor
final class TaskStore: ObservableObject {
    enum Filter: String, CaseIterable {
        case today, week, done

        var title: String {
            switch self {
            case .today: localized("Today")
            case .week: localized("This Week")
            case .done: localized("Finished")
            }
        }
    }

    @Published private(set) var items: [TaskItem] = []
    @Published var filter: Filter = .today
    /// The colour the next task gets.
    @Published var color = Look.palette[0]

    private static let file = Support.file("tasks.json")
    private let saves = DebouncedWrite()

    init() {
        guard let data = try? Data(contentsOf: Self.file),
              let stored = try? JSONDecoder().decode([TaskItem].self, from: data) else { return }
        items = stored
    }

    var visible: [TaskItem] {
        switch filter {
        case .today: items.filter { !$0.later && !$0.done } + items.filter { !$0.later && $0.done }
        case .week: items.filter { $0.later && !$0.done }
        case .done: items.filter(\.done)
        }
    }

    var left: Int { items.filter { !$0.done }.count }

    func add(_ title: String) {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let (title, time) = Self.split(text)
        items.append(TaskItem(title: title, color: color, later: filter == .week, time: time))
        if filter == .done { filter = .today }
        save()
    }

    /// "Call John 18:30" → the task and its hour. Left alone when the hour is
    /// all there is.
    nonisolated static func split(_ text: String) -> (title: String, time: String?) {
        guard let range = text.range(of: #"(?<!\d)([01]?\d|2[0-3]):[0-5]\d(?!\d)"#, options: .regularExpression) else {
            return (text, nil)
        }
        let time = String(text[range])
        var rest = text
        rest.removeSubrange(range)
        let title = rest.split(separator: " ").joined(separator: " ")
        return title.isEmpty ? (text, nil) : (title, time)
    }

    func toggle(_ id: TaskItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].done.toggle()
        save()
    }

    func remove(_ id: TaskItem.ID) {
        items.removeAll { $0.id == id }
        save()
    }

    func clearDone() {
        items.removeAll(where: \.done)
        save()
    }

    func nextColor() {
        let index = Look.palette.firstIndex(of: color) ?? 0
        color = Look.palette[(index + 1) % Look.palette.count]
    }

    private func save() {
        saves.schedule { [weak self] in self?.persist() }
    }

    func flush() { saves.flush() }

    private func persist() {
        try? JSONEncoder().encode(items).write(to: Self.file, options: .atomic)
    }
}
