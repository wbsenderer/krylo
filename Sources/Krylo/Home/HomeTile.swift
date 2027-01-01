import SwiftUI

/// What can stand on the home page. Kept by raw value in `config.json`.
enum HomeTile: String, CaseIterable, Identifiable {
    case music, focus, volume, brightness, meeting, weather, actions, apps
    case power, cpu, memory, battery, countdown, tasks, note, finance, mirror

    var id: String { rawValue }

    static let defaultOrder = [
        "music", "focus", "volume", "brightness", "meeting", "weather", "actions", "apps",
    ]

    /// Columns out of twelve and rows, smallest useful size first choice.
    struct Span: Equatable, Sendable {
        let columns: Int
        let rows: Int
    }

    var spans: [Span] {
        switch self {
        case .music: [Span(columns: 5, rows: 2), Span(columns: 4, rows: 2), Span(columns: 6, rows: 2)]
        case .focus: [Span(columns: 5, rows: 2), Span(columns: 4, rows: 1)]
        case .volume, .brightness: [Span(columns: 1, rows: 2)]
        case .meeting: [Span(columns: 4, rows: 1), Span(columns: 6, rows: 1)]
        case .weather: [Span(columns: 4, rows: 1), Span(columns: 4, rows: 2)]
        case .actions: [Span(columns: 4, rows: 1), Span(columns: 6, rows: 1)]
        case .apps: [Span(columns: 12, rows: 1), Span(columns: 8, rows: 1)]
        case .power: [Span(columns: 6, rows: 2), Span(columns: 4, rows: 2)]
        case .cpu, .memory, .battery: [Span(columns: 3, rows: 1)]
        case .countdown: [Span(columns: 4, rows: 1)]
        case .tasks, .note: [Span(columns: 4, rows: 2), Span(columns: 6, rows: 2)]
        case .finance: [Span(columns: 4, rows: 1), Span(columns: 4, rows: 2)]
        case .mirror: [Span(columns: 3, rows: 2)]
        }
    }

    var title: String {
        switch self {
        case .music: localized("Music")
        case .focus: localized("Focus and Break")
        case .volume: localized("Volume")
        case .brightness: localized("Brightness")
        case .meeting: localized("Next Meeting")
        case .weather: localized("Weather")
        case .actions: localized("Quick Actions")
        case .apps: localized("Apps")
        case .power: localized("Power")
        case .cpu: localized("Processor")
        case .memory: localized("Memory")
        case .battery: localized("Battery")
        case .countdown: localized("Countdown")
        case .tasks: localized("Tasks")
        case .note: localized("Note")
        case .finance: localized("Quote")
        case .mirror: localized("Mirror")
        }
    }

    var symbol: String {
        switch self {
        case .music: "music.note"
        case .focus: "timer"
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .meeting: "calendar"
        case .weather: "cloud.sun.fill"
        case .actions: "bolt.circle.fill"
        case .apps: "square.grid.2x2.fill"
        case .power: "bolt.fill"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.75percent"
        case .countdown: "hourglass"
        case .tasks: "checklist"
        case .note: "note.text"
        case .finance: "chart.line.uptrend.xyaxis"
        case .mirror: "web.camera"
        }
    }
}

/// Places tiles on a twelve-column grid, each in the first gap it fits —
/// pure arithmetic, so the panel's height can be known before drawing.
enum HomeGrid {
    static let columns = 12
    static let rowHeight: CGFloat = 58
    static let gap: CGFloat = 9

    struct Cell: Equatable {
        let column: Int
        let row: Int
        let span: HomeTile.Span
    }

    static func pack(_ spans: [HomeTile.Span]) -> (cells: [Cell], rows: Int) {
        var taken: [[Bool]] = []
        var cells: [Cell] = []
        for span in spans {
            let width = min(max(span.columns, 1), columns)
            var row = 0
            var placed: Cell?
            while placed == nil {
                while taken.count < row + span.rows {
                    taken.append([Bool](repeating: false, count: columns))
                }
                for column in 0...(columns - width) {
                    var free = true
                    for r in row..<(row + span.rows) {
                        for c in column..<(column + width) where taken[r][c] { free = false }
                    }
                    if free {
                        placed = Cell(column: column, row: row, span: HomeTile.Span(columns: width, rows: span.rows))
                        break
                    }
                }
                row += 1
            }
            guard let cell = placed else { continue }
            for r in cell.row..<(cell.row + cell.span.rows) {
                for c in cell.column..<(cell.column + cell.span.columns) { taken[r][c] = true }
            }
            cells.append(cell)
        }
        let rows = cells.map { $0.row + $0.span.rows }.max() ?? 0
        return (cells, rows)
    }

    static func height(rows: Int) -> CGFloat {
        rows == 0 ? rowHeight : CGFloat(rows) * rowHeight + CGFloat(rows - 1) * gap
    }
}

/// Draws subviews where `HomeGrid` puts them.
struct HomeGridLayout: Layout {
    let spans: [HomeTile.Span]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 800, height: HomeGrid.height(rows: HomeGrid.pack(spans).rows))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cells = HomeGrid.pack(spans).cells
        let gap = HomeGrid.gap
        let column = (bounds.width - gap * CGFloat(HomeGrid.columns - 1)) / CGFloat(HomeGrid.columns)
        for (index, subview) in subviews.enumerated() where index < cells.count {
            let cell = cells[index]
            let size = CGSize(
                width: column * CGFloat(cell.span.columns) + gap * CGFloat(cell.span.columns - 1),
                height: HomeGrid.rowHeight * CGFloat(cell.span.rows) + gap * CGFloat(cell.span.rows - 1)
            )
            let origin = CGPoint(
                x: bounds.minX + CGFloat(cell.column) * (column + gap),
                y: bounds.minY + CGFloat(cell.row) * (HomeGrid.rowHeight + gap)
            )
            subview.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(size))
        }
    }
}
