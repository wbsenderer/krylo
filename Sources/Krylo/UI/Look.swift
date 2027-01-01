import AppKit
import SwiftUI

/// The look shared by everything drawn since the redesign: one accent colour,
/// dark tiles, round buttons. Views read the accent from the environment, so
/// changing it in Settings recolours the open panel on the spot.
private struct AccentKey: EnvironmentKey {
    static let defaultValue = Look.defaultAccent
}

private struct TileOpacityKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

extension EnvironmentValues {
    var krAccent: Color {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }

    var tileOpacity: Double {
        get { self[TileOpacityKey.self] }
        set { self[TileOpacityKey.self] = newValue }
    }
}

enum Look {
    static let defaultAccent = Color(red: 1, green: 0.722, blue: 0.302)
    /// Text and icons on top of the accent.
    static let ink = Color(red: 0.1, green: 0.08, blue: 0.05)
    static let tile = Color(red: 0.094, green: 0.094, blue: 0.11)
    static let control = Color(red: 0.19, green: 0.19, blue: 0.215)
    static let text2 = Color(white: 0.7)
    /// The settings window: groups on its background, chips on the groups.
    static let group = Color(red: 0.165, green: 0.17, blue: 0.19)
    static let chip = Color(red: 0.235, green: 0.24, blue: 0.265)
    static let good = Color(red: 0.4, green: 0.84, blue: 0.61)
    static let bad = Color(red: 1, green: 0.54, blue: 0.47)
    static let mint = Color(red: 0.5, green: 0.84, blue: 0.76)
    static let sky = Color(red: 0.61, green: 0.77, blue: 1)

    static let palette = [
        "#FFB84D", "#7FD6C2", "#FF8A73", "#F2D94E",
        "#9CC4FF", "#C9A6FF", "#FF9EC2", "#A5DB6B",
    ]
}

extension Color {
    /// "#RRGGBB"; nil for anything else.
    init?(hex: String) {
        let text = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    /// "#RRGGBB" in sRGB.
    var hexString: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#FFFFFF" }
        return String(
            format: "#%02X%02X%02X",
            Int((c.redComponent * 255).rounded()),
            Int((c.greenComponent * 255).rounded()),
            Int((c.blueComponent * 255).rounded())
        )
    }
}

/// The dark plate everything sits on. Its opacity is a setting: over a photo
/// the plates let some of it through.
private struct TileBackground: ViewModifier {
    @Environment(\.tileOpacity) private var opacity
    let radius: CGFloat
    let selected: Bool

    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill((selected ? Look.control : Look.tile).opacity(opacity))
        )
    }
}

extension View {
    func tile(_ radius: CGFloat = 16, selected: Bool = false) -> some View {
        modifier(TileBackground(radius: radius, selected: selected))
    }
}

/// A capsule with a word and/or an icon. `prominent` takes the accent.
struct PillButtonStyle: ButtonStyle {
    @Environment(\.krAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    var prominent = false
    var height: CGFloat = 30
    /// A circle for a lone icon.
    var round = false
    /// Lighter where it stands on something lighter than the panel.
    var plain = Look.control

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: height > 30 ? 13.5 : 12.5, weight: .semibold))
            .foregroundStyle(prominent ? Look.ink : Color.white)
            .lineLimit(1)
            .padding(.horizontal, round ? 0 : height * 0.42)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .background(Capsule().fill(prominent ? accent : plain))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One of several words in a row; the chosen one is tinted.
struct Segments<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String
        var symbol: String?
        var id: Value { value }
    }

    let options: [Option]
    /// nil lights none.
    let selection: Value?
    var fill = false
    let pick: (Value) -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let on = option.value == selection
                Button { pick(option.value) } label: {
                    HStack(spacing: 5) {
                        if let symbol = option.symbol {
                            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                        }
                        Text(verbatim: option.title).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(on ? accent : Look.text2)
                    .padding(.horizontal, fill ? 4 : 11)
                    .frame(height: 28)
                    .frame(maxWidth: fill ? .infinity : nil)
                    .background(Capsule().fill(on ? accent.opacity(0.2) : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .tile(17)
    }
}

extension Segments {
    init(
        _ values: [Value],
        title: (Value) -> String,
        symbol: (Value) -> String? = { _ in nil },
        selection: Value?,
        fill: Bool = false,
        pick: @escaping (Value) -> Void
    ) {
        self.init(
            options: values.map { Option(value: $0, title: title($0), symbol: symbol($0)) },
            selection: selection,
            fill: fill,
            pick: pick
        )
    }
}

/// A thin progress bar in the accent, or any colour given.
struct Meter: View {
    let value: Double
    var color: Color?
    var height: CGFloat = 5
    @Environment(\.krAccent) private var accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.16))
                Capsule()
                    .fill(color ?? accent)
                    .frame(width: proxy.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

/// A text field that reads on the dark panel.
struct KrField: View {
    let placeholder: String
    @Binding var text: String
    var mono = false
    /// Takes the caret as soon as it appears.
    var autofocus = false
    var fill = Look.control
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, prompt: Text(verbatim: placeholder).foregroundStyle(Color.white.opacity(0.45)))
            .textFieldStyle(.plain)
            .font(mono ? .system(size: 13, design: .monospaced) : .system(size: 13.5))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(height: 32)
            .background(Capsule().fill(fill))
            .focused($focused)
            .onSubmit(onSubmit)
            .onAppear {
                guard autofocus else { return }
                // After the panel has become key, which it does on the same
                // pass this view appears in.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    focused = true
                }
            }
    }
}

/// A line of points scaled to its frame.
struct LineChart: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let span = max(high - low, 0.000_001)
            let step = proxy.size.width / CGFloat(max(values.count - 1, 1))
            Path { path in
                for (index, value) in values.enumerated() {
                    let point = CGPoint(
                        x: CGFloat(index) * step,
                        y: proxy.size.height * (1 - CGFloat((value - low) / span))
                    )
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
    }
}
