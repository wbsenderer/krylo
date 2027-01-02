import SwiftUI

/// The last minute of the processor and the network as two waves, and under
/// them what is full and who is to blame.
struct LoadPane: View {
    @ObservedObject var monitor: SystemMonitor
    @State private var disk: (free: Int64, total: Int64)?
    @Environment(\.krAccent) private var accent

    var body: some View {
        VStack(spacing: 8) {
            waves.frame(height: 128)
            HStack(spacing: 8) {
                fullness
                heaviest
            }
        }
        .onAppear {
            monitor.start()
            disk = SystemMonitor.readDisk()
        }
        .onDisappear { monitor.stop() }
    }

    // MARK: - Waves

    private var waves: some View {
        ZStack(alignment: .top) {
            VStack {
                Spacer(minLength: 0)
                ZStack(alignment: .bottom) {
                    // Traffic has no natural full scale; 100 KB a second keeps
                    // a quiet network from looking like a storm.
                    Wave(values: monitor.networkHistory, top: max(monitor.networkHistory.max() ?? 0, 100_000) * 1.15, color: Look.sky)
                        .opacity(0.55)
                    // A Mac at rest stays low, but not flat.
                    Wave(values: monitor.cpuHistory, top: max((monitor.cpuHistory.max() ?? 0) * 1.15, 0.35), color: accent)
                }
                .frame(height: 74)
            }
            HStack(alignment: .top, spacing: 14) {
                figure(percent(monitor.cpu), localized("Processor"), size: 24)
                Spacer(minLength: 0)
                if let battery = monitor.battery {
                    HStack(spacing: 5) {
                        Image(systemName: SystemPane.batterySymbol(battery))
                        Text(verbatim: "\(battery.percent)%")
                    }
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(battery.percent <= 20 && !battery.onPower ? Look.bad : Look.text2)
                    .help(localized("Battery") + ": " + SystemPane.batteryNote(battery))
                }
                VStack(alignment: .trailing, spacing: 1) {
                    Text(verbatim: "↓ " + SystemPane.speed(monitor.download))
                        .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(Look.sky)
                    Text(verbatim: "↑ " + SystemPane.speed(monitor.upload))
                        .font(.system(size: 12.5).monospacedDigit())
                        .foregroundStyle(Look.text2)
                }
                .help(localized("Network"))
            }
            .padding(.horizontal, 15)
            .padding(.top, 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .tile(18)
    }

    private func figure(_ value: String, _ name: String, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value)
                .font(.system(size: size, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
            Text(verbatim: name).font(.system(size: 12.5)).foregroundStyle(Look.text2)
        }
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    // MARK: - Under them

    private var fullness: some View {
        VStack(spacing: 13) {
            cells(
                localized("Memory"),
                monitor.memoryTotal > 0 ? Double(monitor.memoryUsed) / Double(monitor.memoryTotal) : 0,
                SystemPane.gigabytes(monitor.memoryUsed), accent
            )
            if let disk {
                cells(
                    localized("Disk"), 1 - Double(disk.free) / Double(max(disk.total, 1)),
                    localized("%@ free", SystemPane.gigabytes(UInt64(max(disk.free, 0)))), Look.mint
                )
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tile(18)
    }

    private func cells(_ name: String, _ share: Double, _ note: String, _ color: Color) -> some View {
        let count = 24
        let lit = Int((share * Double(count)).rounded())
        return VStack(spacing: 6) {
            HStack {
                Text(verbatim: name + " " + percent(share))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer(minLength: 4)
                Text(verbatim: note).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(index < lit ? (share > 0.92 ? Look.bad : color) : Color.white.opacity(0.1))
                }
            }
            .frame(height: 13)
        }
    }

    private var heaviest: some View {
        let rows = Array(monitor.topProcesses.prefix(4))
        let top = max(rows.map(\.cpu).max() ?? 1, 10)
        return VStack(alignment: .leading, spacing: 4) {
            Text(localized("Heaviest right now"))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
            ForEach(rows) { process in
                HStack(spacing: 10) {
                    Text(verbatim: process.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(width: 128, alignment: .leading)
                    GeometryReader { proxy in
                        Capsule()
                            .fill(process.cpu >= 80 ? Look.bad : accent.opacity(0.85))
                            .frame(width: max(5, proxy.size.width * process.cpu / top), height: 5)
                            .frame(maxHeight: .infinity)
                    }
                    Text(verbatim: String(format: "%.0f%%", process.cpu))
                        .foregroundStyle(.white)
                        .frame(width: 40, alignment: .trailing)
                }
                .frame(height: 16)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 12.5).monospacedDigit())
        .foregroundStyle(Look.text2)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tile(18)
    }
}

/// A soft line through the values, the newest at the right edge.
private struct Wave: View {
    let values: [Double]
    let top: Double
    let color: Color

    /// As many as the monitor keeps.
    private static let slots = 60

    var body: some View {
        GeometryReader { proxy in
            let line = path(in: proxy.size)
            ZStack {
                closed(line, proxy.size)
                    .fill(LinearGradient(colors: [color.opacity(0.42), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                line.stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func path(in size: CGSize) -> Path {
        // Before a minute has passed the line grows from the right edge.
        let all = values.suffix(Self.slots)
        let step = size.width / CGFloat(Self.slots - 1)
        let start = size.width - step * CGFloat(max(all.count - 1, 0))
        let points = all.enumerated().map { index, value in
            CGPoint(x: start + CGFloat(index) * step, y: size.height - 3 - (size.height - 8) * CGFloat(min(value / max(top, 0.000_1), 1)))
        }
        return Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for (from, to) in zip(points, points.dropFirst()) {
                let middle = (from.x + to.x) / 2
                path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
            }
        }
    }

    private func closed(_ line: Path, _ size: CGSize) -> Path {
        guard let start = line.currentPoint.map({ _ in line.boundingRect.minX }) else { return line }
        var area = line
        area.addLine(to: CGPoint(x: size.width, y: size.height))
        area.addLine(to: CGPoint(x: start, y: size.height))
        area.closeSubpath()
        return area
    }
}
