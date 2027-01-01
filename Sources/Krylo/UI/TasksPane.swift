import SwiftUI

struct TasksPane: View {
    @ObservedObject var tasks: TaskStore
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Segments(
                    TaskStore.Filter.allCases, title: { $0.title }, selection: tasks.filter
                ) { tasks.filter = $0 }
                Spacer(minLength: 0)
                if tasks.filter == .done, !tasks.visible.isEmpty {
                    Button(localized("Clear")) { tasks.clearDone() }
                        .buttonStyle(PillButtonStyle(height: 28))
                } else {
                    Text(localized("Left: %d", tasks.left))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Look.text2)
                }
            }
            if tasks.visible.isEmpty {
                Text(verbatim: emptyText)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Look.text2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 7) {
                        ForEach(tasks.visible) { item in
                            TaskRow(item: item, tasks: tasks)
                        }
                    }
                }
            }
            if tasks.filter != .done {
                HStack(spacing: 8) {
                    Button { tasks.nextColor() } label: {
                        Circle()
                            .fill(Color(hex: tasks.color) ?? .white)
                            .frame(width: 16, height: 16)
                            .padding(8)
                            .background(Circle().fill(Look.control))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(localized("Color"))
                    KrField(placeholder: localized("New task, a time if there is one: 18:00"), text: $draft, autofocus: true, onSubmit: add)
                    Button(localized("Add"), action: add)
                        .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Theme.contentAnimation, value: tasks.items)
    }

    private func add() {
        tasks.add(draft)
        draft = ""
    }

    private var emptyText: String {
        switch tasks.filter {
        case .today: localized("Nothing left for today")
        case .week: localized("Nothing planned for the week")
        case .done: localized("Nothing finished yet")
        }
    }
}

private struct TaskRow: View {
    let item: TaskItem
    let tasks: TaskStore

    var body: some View {
        let color = Color(hex: item.color) ?? .white
        HStack(spacing: 10) {
            Button { tasks.toggle(item.id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(color)
                    Text(verbatim: item.title)
                        .font(.system(size: 13.5))
                        .foregroundStyle(item.done ? Look.text2 : .white)
                        .strikethrough(item.done, color: Look.text2)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let time = item.time {
                Text(verbatim: time)
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(Look.text2)
            }
                Button { tasks.remove(item.id) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Look.text2)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(localized("Remove"))
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .tile(15)
    }
}
