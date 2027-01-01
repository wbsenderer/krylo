import SwiftUI

/// A day from midnight to midnight: lit while there is power, hatched where
/// it is off, dimmed up to now, with the day's meetings as dots.
struct DayScale: View {
    let outages: [PowerStore.Outage]
    let date: Date
    /// nil for a day that is not today.
    var now: Date?
    var meetings: [Date] = []
    var height: CGFloat = 20
    @Environment(\.krAccent) private var accent

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Rectangle().fill(accent)
                    ForEach(outages) { outage in
                        let from = fraction(outage.start), to = fraction(outage.end)
                        Hatching()
                            .frame(width: max(2, width * (to - from)))
                            .offset(x: width * from)
                    }
                    if let now {
                        Rectangle()
                            .fill(Look.tile.opacity(0.65))
                            .frame(width: width * fraction(now))
                    }
                    ForEach(meetings, id: \.self) { start in
                        Circle()
                            .fill(.white)
                            .overlay(Circle().strokeBorder(Look.tile, lineWidth: 2))
                            .frame(width: 9, height: 9)
                            .offset(x: width * fraction(start) - 4, y: height / 2 - 7)
                    }
                    if let now {
                        Rectangle().fill(.white).frame(width: 3).offset(x: width * fraction(now) - 1)
                    }
                }
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            HStack {
                ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                    Text(verbatim: "\(hour)")
                    if hour < 24 { Spacer(minLength: 0) }
                }
            }
            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
            .foregroundStyle(Look.text2)
        }
    }

    private func fraction(_ time: Date) -> CGFloat {
        CGFloat(min(max(time.timeIntervalSince(date) / 86_400, 0), 1))
    }
}

private struct Hatching: View {
    var body: some View {
        ZStack {
            Color(red: 0.169, green: 0.169, blue: 0.192)
            Stripes().stroke(Color(red: 0.263, green: 0.263, blue: 0.298), lineWidth: 3)
        }
        .clipped()
    }

    private struct Stripes: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            var x = rect.minX - rect.height
            while x < rect.maxX {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                x += 11
            }
            return path
        }
    }
}

/// Words that wrap, like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6
    var centered = false

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [(Int, CGSize)], size: CGSize)] {
        var rows: [(items: [(Int, CGSize)], size: CGSize)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if var last = rows.last, last.size.width + spacing + size.width <= width {
                last.items.append((index, size))
                last.size = CGSize(width: last.size.width + spacing + size.width, height: max(last.size.height, size.height))
                rows[rows.count - 1] = last
            } else {
                rows.append((items: [(index, size)], size: size))
            }
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(proposal.width ?? .infinity, subviews)
        let height = rows.reduce(0) { $0 + $1.size.height } + lineSpacing * CGFloat(max(rows.count - 1, 0))
        let widest = rows.map(\.size.width).max() ?? 0
        return CGSize(width: centered ? (proposal.width ?? widest) : widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX + (centered ? (bounds.width - row.size.width) / 2 : 0)
            for (index, size) in row.items {
                // On a common baseline: words of different sizes stand on a line.
                let top = centered ? y + row.size.height - size.height : y + (row.size.height - size.height) / 2
                subviews[index].place(at: CGPoint(x: x, y: top), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.size.height + lineSpacing
        }
    }
}
