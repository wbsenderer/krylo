import SwiftUI

/// Colours of a sheet and its ink.
struct Paper: Identifiable {
    let id: Int
    let sheet: Color
    let ink: Color

    static let all = [
        Paper(id: 0, sheet: Color(red: 0.953, green: 0.914, blue: 0.835), ink: Color(red: 0.169, green: 0.137, blue: 0.125)),
        Paper(id: 1, sheet: Color(red: 0.788, green: 0.635, blue: 0.455), ink: Color(red: 0.169, green: 0.114, blue: 0.063)),
        Paper(id: 2, sheet: Color(red: 0.149, green: 0.153, blue: 0.169), ink: Color(red: 0.914, green: 0.894, blue: 0.847)),
    ]

    static func named(_ id: Int) -> Paper { all.first { $0.id == id } ?? all[0] }
}

struct TypewriterPane: View {
    @ObservedObject var store: TypewriterStore
    let notes: NoteStore
    let openFull: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            TypewriterControls(store: store, notes: notes) {
                Button(action: openFull) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("Whole Screen"))
            }
            TypewriterDeck(store: store, size: 17)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

/// The same machine over the whole screen, larger.
struct TypewriterDesk: View {
    @ObservedObject var store: TypewriterStore
    let notes: NoteStore
    let close: () -> Void
    @ObservedObject private var config = ConfigStore.shared

    var body: some View {
        ZStack(alignment: .top) {
            TypewriterDeck(store: store, size: 27)
            TypewriterControls(store: store, notes: notes) {
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("Close"))
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 30)
            .padding(.top, 52)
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
        HStack(spacing: 7) {
            ForEach(Paper.all) { paper in
                Button { config.paper = paper.id } label: {
                    Circle()
                        .fill(paper.sheet)
                        .overlay(Circle().strokeBorder(config.paper == paper.id ? Color.white : .clear, lineWidth: 3))
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(localized("Paper"))
            }
            Spacer(minLength: 6)
            Text(verbatim: said ?? localized("Characters: %d", store.text.count))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(Look.text2)
            Spacer(minLength: 6)
            button("doc.on.doc", localized("Copy")) {
                store.copy()
                say(localized("Copied"))
            }
            button("note.text.badge.plus", localized("To Notes")) {
                notes.add()
                if let id = notes.selected { notes.update(id, text: store.text, rtf: nil) }
                say(localized("Saved to Notes"))
            }
            button(config.typeSound ? "speaker.wave.2.fill" : "speaker.slash.fill", localized("Sound"), on: config.typeSound) {
                config.typeSound.toggle()
            }
            button("sun.max.fill", localized("Lamp"), on: config.typeLamp) { config.typeLamp.toggle() }
            button("trash", localized("New Sheet")) { store.newSheet() }
            last()
        }
    }

    private func button(
        _ symbol: String, _ help: String, on: Bool = false, _ action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(PillButtonStyle(prominent: on, height: 34, round: true))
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

/// The machine from the typist's chair: the sheet over the roller, the type
/// bar, a row of keys. The strike point stays where it is and the sheet moves
/// left under it, one character at a time; Return slides it all the way back
/// and a line up.
private struct TypewriterDeck: View {
    @ObservedObject var store: TypewriterStore
    let size: CGFloat
    @ObservedObject private var config = ConfigStore.shared
    @State private var hit = false

    /// PT Mono, which comes with macOS, is six tenths of its size wide.
    private var advance: CGFloat { size * 0.6 }
    private var lineHeight: CGFloat { size * 1.7 }
    private var margin: CGFloat { size * 2.4 }

    var body: some View {
        GeometryReader { proxy in
            let paper = Paper.named(config.paper)
            let lines = TypewriterStore.wrap(store.text)
            let row = lines.count - 1
            let column = lines.last?.count ?? 0
            let strike = CGPoint(x: proxy.size.width * 0.5, y: proxy.size.height * 0.64)
            let width = advance * CGFloat(TypewriterStore.columns + 1) + margin * 2
            ZStack(alignment: .topLeading) {
                Color(red: 0.165, green: 0.129, blue: 0.11)
                sheet(lines, paper: paper, width: width)
                    .offset(
                        x: strike.x - margin - CGFloat(column) * advance,
                        y: strike.y - lineHeight * CGFloat(min(row, Self.shownLines - 1) + 1) - margin * 2.4
                    )
                    .animation(.linear(duration: 0.07), value: column)
                    .animation(.easeInOut(duration: 0.32), value: row)
                lamp(area: proxy.size, at: strike)
                machine(below: proxy.size.height - strike.y - size * 0.2)
                    .frame(width: proxy.size.width)
                    .offset(y: strike.y + size * 0.2)
                hammer
                    .position(x: strike.x + advance / 2, y: strike.y + size * 0.12)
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
                try? await Task.sleep(for: .milliseconds(70))
                hit = false
            }
        }
    }

    private static let shownLines = 16

    private func sheet(_ lines: [String], paper: Paper, width: CGFloat) -> some View {
        let first = max(0, lines.count - Self.shownLines)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(first..<lines.count, id: \.self) { index in
                Text(Self.typed(lines[index], row: index, ink: paper.ink, size: size))
                    .font(.custom("PT Mono", size: size))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: lineHeight, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, margin)
        .padding(.top, margin * 2.4)
        .frame(width: width, height: lineHeight * CGFloat(Self.shownLines) + margin * 12, alignment: .topLeading)
        .background {
            Rectangle().fill(paper.sheet).shadow(color: .black.opacity(0.6), radius: 20)
        }
    }

    /// No two letters of a typewriter stand quite level or strike as hard.
    private static func typed(_ line: String, row: Int, ink: Color, size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for (column, character) in line.enumerated() {
            let noise = (row * 73 + column * 151) % 17
            var piece = AttributedString(String(character))
            piece.swiftUI.foregroundColor = ink.opacity(0.82 + Double(noise) / 17 * 0.18)
            piece.swiftUI.baselineOffset = (CGFloat(noise % 5) - 2) * size * 0.012
            result.append(piece)
        }
        return result
    }

    private func lamp(area: CGSize, at strike: CGPoint) -> some View {
        Group {
            if config.typeLamp {
                RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.85, blue: 0.6).opacity(0.16), location: 0),
                        .init(color: .clear, location: 0.5),
                        .init(color: .black.opacity(0.66), location: 1),
                    ],
                    center: UnitPoint(x: 0.5, y: strike.y / max(area.height, 1) - 0.06),
                    startRadius: 0, endRadius: area.width * 0.56
                )
            } else {
                Color.black.opacity(0.42)
            }
        }
        .allowsHitTesting(false)
    }

    /// The roller's edge, its shadow, and the keys under it.
    private func machine(below height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Color(red: 0.545, green: 0.553, blue: 0.565).frame(height: 4)
            LinearGradient(
                colors: [Color(white: 0.07), Color(white: 0.23), Color(white: 0.1)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: size * 1.5)
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.353, blue: 0.373), Color(red: 0.137, green: 0.282, blue: 0.302),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .overlay {
                HStack(spacing: size * 0.45) {
                    ForEach(Array(Self.letters.enumerated()), id: \.offset) { _, letter in
                        key(letter)
                    }
                }
            }
        }
        .frame(height: max(height, 0))
        .allowsHitTesting(false)
    }

    /// The row in the language of the interface; the key just struck goes down.
    private static let letters = Array(
        appLanguage.hasPrefix("en") ? "QWERTYUIOP" : (appLanguage.hasPrefix("uk") ? "ЙЦУКЕНГШЩЗХ" : "ЙЦУКЕНГШЩЗХ")
    )

    private func key(_ letter: Character) -> some View {
        let down = hit && store.text.last?.uppercased() == String(letter)
        return Text(verbatim: String(letter))
            .font(.system(size: size * 0.78, weight: .bold))
            .foregroundStyle(Color(red: 0.137, green: 0.282, blue: 0.302))
            .frame(width: size * 1.9, height: size * 1.9)
            .background(
                Circle()
                    .fill(Color(red: 0.953, green: 0.914, blue: 0.835))
                    .shadow(color: .black.opacity(0.4), radius: 0, y: down ? 0 : 3)
            )
            .offset(y: down ? 3 : 0)
    }

    private var hammer: some View {
        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
            .fill(Color(red: 0.616, green: 0.627, blue: 0.639))
            .frame(width: 11, height: size * 1.2)
            .scaleEffect(y: hit ? 1 : 0.3, anchor: .bottom)
            .animation(.easeOut(duration: 0.05), value: hit)
            .allowsHitTesting(false)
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
