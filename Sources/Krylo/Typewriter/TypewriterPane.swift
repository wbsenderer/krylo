import SwiftUI

/// Colours of a sheet and its ink.
struct Paper: Identifiable {
    let id: Int
    let sheet: Color
    let ink: Color
    let rule: Color

    static let all = [
        Paper(
            id: 0, sheet: Color(red: 0.955, green: 0.915, blue: 0.825),
            ink: Color(red: 0.15, green: 0.12, blue: 0.1), rule: Color(red: 0.72, green: 0.62, blue: 0.48)
        ),
        Paper(
            id: 1, sheet: Color(red: 0.97, green: 0.97, blue: 0.96),
            ink: Color(red: 0.09, green: 0.12, blue: 0.24), rule: Color(red: 0.6, green: 0.7, blue: 0.85)
        ),
        Paper(
            id: 2, sheet: Color(red: 0.13, green: 0.15, blue: 0.18),
            ink: Color(red: 0.93, green: 0.9, blue: 0.82), rule: Color(red: 0.3, green: 0.34, blue: 0.4)
        ),
    ]

    static func named(_ id: Int) -> Paper { all.first { $0.id == id } ?? all[0] }
}

struct TypewriterPane: View {
    @ObservedObject var store: TypewriterStore
    let notes: NoteStore
    let openFull: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            TypewriterSheet(store: store, size: 21)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            TypewriterControls(store: store, notes: notes) {
                Button(action: openFull) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(PillButtonStyle(height: 30, round: true))
                    .help(localized("Whole Screen"))
            }
        }
    }
}

/// The same sheet over the whole screen, larger.
struct TypewriterDesk: View {
    @ObservedObject var store: TypewriterStore
    let notes: NoteStore
    let close: () -> Void
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            TypewriterSheet(store: store, size: 34)
            TypewriterControls(store: store, notes: notes) {
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(PillButtonStyle(height: 30, round: true))
                    .help(localized("Close"))
            }
            .frame(width: 640)
            .padding(12)
            .background(Capsule().fill(Color.black.opacity(0.75)))
            .padding(.bottom, 30)
        }
        .ignoresSafeArea()
        .environment(\.krAccent, Color(hex: config.accent) ?? Look.defaultAccent)
    }
}

private struct TypewriterControls<Last: View>: View {
    @ObservedObject var store: TypewriterStore
    let notes: NoteStore
    @ViewBuilder let last: () -> Last
    @ObservedObject private var config = ConfigStore.shared
    @State private var said: String?

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Paper.all) { paper in
                Button { config.paper = paper.id } label: {
                    Circle()
                        .fill(paper.sheet)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().strokeBorder(config.paper == paper.id ? Color.white : .clear, lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(localized("Paper"))
            }
            toggle(config.typeSound ? "speaker.wave.2.fill" : "speaker.slash.fill", config.typeSound, localized("Sound")) {
                config.typeSound.toggle()
            }
            toggle("lamp.desk.fill", config.typeLamp, localized("Lamp")) { config.typeLamp.toggle() }
            Spacer(minLength: 6)
            if let said {
                Text(verbatim: said)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Look.text2)
                    .transition(.opacity)
            }
            Button(localized("New Sheet")) { store.newSheet() }
                .buttonStyle(PillButtonStyle(height: 30))
            Button(localized("Copy")) {
                store.copy()
                say(localized("Copied"))
            }
            .buttonStyle(PillButtonStyle(height: 30))
            Button(localized("To Notes")) {
                notes.add()
                if let id = notes.selected { notes.update(id, text: store.text, rtf: nil) }
                say(localized("Saved to Notes"))
            }
            .buttonStyle(PillButtonStyle(height: 30))
            last()
        }
        .animation(Theme.contentAnimation, value: said)
    }

    private func toggle(_ symbol: String, _ on: Bool, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(PillButtonStyle(prominent: on, height: 30, round: true))
            .help(help)
    }

    private func say(_ text: String) {
        said = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            if said == text { said = nil }
        }
    }
}

/// The paper itself. The strike point stays where it is and the sheet moves
/// left under it, one character at a time; Return slides it all the way back
/// and a line up — like the real carriage.
private struct TypewriterSheet: View {
    @ObservedObject var store: TypewriterStore
    let size: CGFloat
    @ObservedObject private var config = ConfigStore.shared
    @State private var hit = false

    /// Courier New is six tenths of its size wide, in Cyrillic too.
    private var advance: CGFloat { size * 0.6001 }
    private var lineHeight: CGFloat { size * 1.5 }
    private var margin: CGFloat { size * 2.2 }

    var body: some View {
        GeometryReader { proxy in
            let paper = Paper.named(config.paper)
            let lines = TypewriterStore.wrap(store.text)
            let row = lines.count - 1
            let column = lines.last?.count ?? 0
            let strike = CGPoint(x: proxy.size.width * 0.5, y: proxy.size.height * 0.62)
            let width = advance * CGFloat(TypewriterStore.columns + 1) + margin * 2
            ZStack(alignment: .topLeading) {
                desk(lit: config.typeLamp)
                sheet(lines, paper: paper, width: width)
                    .offset(
                        x: strike.x - margin - CGFloat(column) * advance,
                        y: strike.y - lineHeight * CGFloat(min(row, Self.shownLines - 1)) - lineHeight - margin
                    )
                    .animation(.easeOut(duration: 0.07), value: column)
                    .animation(.easeInOut(duration: 0.3), value: row)
                guide(paper: paper)
                    .position(x: strike.x + advance / 2, y: strike.y - lineHeight * 0.5)
                lamp(size: proxy.size)
                TypewriterInput(store: store)
            }
            // The sheet is larger than what shows of it, and without this it
            // would be centred by that size.
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
        .onChange(of: store.strikes) { _, _ in
            hit = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                hit = false
            }
        }
    }

    private static let shownLines = 14

    private func sheet(_ lines: [String], paper: Paper, width: CGFloat) -> some View {
        let first = max(0, lines.count - Self.shownLines)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(first..<lines.count, id: \.self) { index in
                Text(Self.typed(lines[index], row: index, ink: paper.ink, size: size))
                    .font(.custom("Courier New", size: size).weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: lineHeight, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, margin)
        .padding(.top, margin)
        .frame(width: width, height: lineHeight * CGFloat(Self.shownLines) + margin * 9, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 3)
                .fill(paper.sheet)
                .overlay(alignment: .leading) {
                    Rectangle().fill(paper.rule.opacity(0.5)).frame(width: 1).padding(.leading, margin * 0.7)
                }
                .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
        }
    }

    /// No two letters of a typewriter stand quite level or strike as hard.
    private static func typed(_ line: String, row: Int, ink: Color, size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for (column, character) in line.enumerated() {
            let noise = (row * 73 + column * 151) % 17
            var piece = AttributedString(String(character))
            piece.swiftUI.foregroundColor = ink.opacity(0.78 + Double(noise) / 17 * 0.22)
            piece.swiftUI.baselineOffset = (CGFloat(noise % 5) - 2) * size * 0.014
            result.append(piece)
        }
        return result
    }

    private func desk(lit: Bool) -> some View {
        LinearGradient(
            colors: lit
                ? [Color(red: 0.24, green: 0.17, blue: 0.11), Color(red: 0.11, green: 0.075, blue: 0.05)]
                : [Color(white: 0.11), Color(white: 0.06)],
            startPoint: .top, endPoint: .bottom
        )
    }

    /// The type guide: two metal ears around the place the next letter lands.
    private func guide(paper: Paper) -> some View {
        HStack(spacing: advance * 1.25) {
            ear
            ear
        }
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(paper.ink.opacity(hit ? 0.9 : 0.35))
                .frame(width: advance, height: 2)
                .offset(y: hit ? -2 : 3)
        }
        .animation(.easeOut(duration: 0.06), value: hit)
    }

    private var ear: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(LinearGradient(
                colors: [Color(white: 0.75), Color(white: 0.4)], startPoint: .leading, endPoint: .trailing
            ))
            .frame(width: size * 0.16, height: lineHeight * 0.92)
            .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }

    @ViewBuilder
    private func lamp(size area: CGSize) -> some View {
        if config.typeLamp {
            RadialGradient(
                colors: [Color(red: 1, green: 0.82, blue: 0.5).opacity(config.paper == 2 ? 0.2 : 0.13), .clear],
                center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: area.width * 0.55
            )
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
        }
    }
}

/// Takes the typing: a text view nobody sees, so every layout, dead key and
/// input method works as in any other field. The caret always stands at the
/// end — a typewriter cannot go back into a line.
private struct TypewriterInput: NSViewRepresentable {
    @ObservedObject var store: TypewriterStore

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    func makeNSView(context: Context) -> Field {
        let view = Field(frame: .zero)
        view.delegate = context.coordinator
        view.string = store.text
        view.isRichText = false
        view.drawsBackground = false
        view.textColor = .clear
        view.insertionPointColor = .clear
        view.selectedTextAttributes = [:]
        view.markedTextAttributes = [.foregroundColor: NSColor.clear]
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ view: Field, context: Context) {
        if view.string != store.text, !view.hasMarkedText() { view.string = store.text }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let store: TypewriterStore
        init(store: TypewriterStore) { self.store = store }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, !view.hasMarkedText() else { return }
            store.typed(view.string)
        }

        func textView(
            _ textView: NSTextView,
            willChangeSelectionFromCharacterRange old: NSRange,
            toCharacterRange new: NSRange
        ) -> NSRange {
            guard !textView.hasMarkedText() else { return new }
            return NSRange(location: (textView.string as NSString).length, length: 0)
        }
    }

    final class Field: NSTextView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The panel becomes key a moment after the tab appears.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(200))
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }

        override func resetCursorRects() {}
    }
}
