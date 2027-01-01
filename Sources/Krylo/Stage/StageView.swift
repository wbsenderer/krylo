import SwiftUI

/// The song on the whole screen: a drawn scene in the colours of the cover,
/// and the words over it in one of four ways.
struct StageView: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore
    @ObservedObject var sound: SoundControl
    let close: () -> Void
    @ObservedObject private var config = ConfigStore.shared

    @State private var palette = StagePalette.standard
    /// The controls hide while the pointer rests.
    @State private var controlsUntil = Date().addingTimeInterval(4)
    @State private var controlsShown = true

    private var style: StageController.Style {
        StageController.Style(rawValue: config.stageStyle) ?? .poster
    }

    /// The line style is ink on paper; the rest are posters.
    private var isPaper: Bool { style == .line }
    private var ink: Color { isPaper ? Color(red: 0.137, green: 0.106, blue: 0.102) : Color(red: 1, green: 0.945, blue: 0.87) }

    var body: some View {
        ZStack {
            if isPaper {
                Color(red: 0.945, green: 0.933, blue: 0.91)
            } else {
                StageScene(
                    palette: palette, seed: abs((media.track?.title ?? "").hashValue) % 3,
                    bpm: config.glowSpeed, glows: config.stageGlow, isPlaying: media.isPlaying
                )
            }
            words
                .padding(.horizontal, 70)
                .padding(.top, 110)
                .padding(.bottom, 120)
            VStack(spacing: 0) {
                if config.stageClock {
                    TimelineView(.everyMinute) { context in
                        Text(verbatim: NotchDates.time.string(from: context.date))
                            .font(.system(size: 54, weight: .bold).monospacedDigit())
                            .tracking(-1.5)
                    }
                    .padding(.top, 52)
                }
                Spacer()
                if controlsShown {
                    controls.transition(.opacity.combined(with: .offset(y: 20)))
                }
            }
        }
        .foregroundStyle(ink)
        .overlay(alignment: .topTrailing) {
            if controlsShown {
                Button(action: close) {
                    HStack(spacing: 7) {
                        Image(systemName: "xmark")
                        Text(verbatim: "Esc")
                    }
                }
                .buttonStyle(StageButton())
                .padding(.top, 46)
                .padding(.trailing, 22)
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .onContinuousHover { _ in
            controlsUntil = Date().addingTimeInterval(3)
            if !controlsShown { controlsShown = true }
        }
        .task(id: controlsUntil) {
            try? await Task.sleep(for: .seconds(max(0, controlsUntil.timeIntervalSinceNow)))
            if Task.isCancelled { return }
            controlsShown = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        .animation(.easeInOut(duration: 0.3), value: controlsShown)
        .onAppear { palette = StagePalette(cover: media.artwork) }
        .onChange(of: media.artwork) { _, image in
            withAnimation(.easeInOut(duration: 1)) { palette = StagePalette(cover: image) }
        }
    }

    // MARK: - Words

    @ViewBuilder
    private var words: some View {
        if lyrics.status == .ready {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !media.isPlaying)) { context in
                let now = lyrics.word(at: media.livePosition(at: context.date))
                let title = media.track?.title ?? ""
                switch style {
                case .poster: PosterWords(lines: lyrics.lines, title: title, line: now?.line, word: now?.word, lit: palette.light)
                case .deep: DeepWords(lines: lyrics.lines, title: title, line: now?.line, word: now?.word, lit: palette.light)
                case .drum: DrumWords(lines: lyrics.lines, line: now?.line, lit: palette.light)
                case .line: LineWords(lines: lyrics.lines, title: title, line: now?.line, word: now?.word, mark: palette.main)
                }
            }
        } else {
            VStack(spacing: 24) {
                CoverArt(image: media.artwork, side: 300, radius: 26)
                    .shadow(color: .black.opacity(0.4), radius: 36, y: 18)
                Text(verbatim: media.track?.title ?? localized("Nothing is playing"))
                    .font(.system(size: 50, weight: .heavy))
                Text(verbatim: wordsNote)
                    .font(.system(size: 19, weight: .medium))
                    .opacity(0.7)
            }
            .multilineTextAlignment(.center)
        }
    }

    private var wordsNote: String {
        switch lyrics.status {
        case .loading: localized("Looking for the words")
        case .missing: localized("No lyrics for this track")
        case .failed: localized("Lyrics could not be loaded")
        default: media.track?.artist ?? ""
        }
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 9) {
            CoverArt(image: media.artwork, side: 42, radius: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: media.track?.title ?? "").font(.system(size: 14, weight: .bold))
                Text(verbatim: media.track?.artist ?? "").font(.system(size: 12.5)).opacity(0.75)
            }
            .lineLimit(1)
            .frame(width: 130, alignment: .leading)
            Button { media.previous() } label: { Image(systemName: "backward.end.fill") }
                .buttonStyle(StageButton(round: true))
                .disabled(!media.canSkip)
            Button { media.togglePlayPause() } label: {
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(StageButton(round: true, on: true))
            Button { media.next() } label: { Image(systemName: "forward.end.fill") }
                .buttonStyle(StageButton(round: true))
                .disabled(!media.canSkip)
            ForEach(StageController.Style.allCases) { item in
                Button(item.title) { config.stageStyle = item.rawValue }
                    .buttonStyle(StageButton(on: item == style))
            }
            Button { lyrics.shift(by: -0.5) } label: { Image(systemName: "minus") }
                .buttonStyle(StageButton(round: true))
                .help(localized("Words later"))
            Text(verbatim: shiftText)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .frame(width: 46)
            Button { lyrics.shift(by: 0.5) } label: { Image(systemName: "plus") }
                .buttonStyle(StageButton(round: true))
                .help(localized("Words sooner"))
            toggle(sound.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", !sound.isMuted, localized("Sound")) {
                sound.setMuted(!sound.isMuted)
            }
            toggle("clock", config.stageClock, localized("Clock")) { config.stageClock.toggle() }
            toggle("sparkles", config.stageGlow, localized("Lights")) { config.stageGlow.toggle() }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(Capsule().fill(Color.black.opacity(0.62)))
        .padding(.bottom, 26)
    }

    private func toggle(_ symbol: String, _ on: Bool, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(StageButton(round: true, on: on))
            .help(help)
    }

    private var shiftText: String {
        let sign = lyrics.offset > 0 ? "+" : (lyrics.offset < 0 ? "−" : "")
        return sign + String(format: "%.1f", abs(lyrics.offset)) + " " + localized("s")
    }
}

/// White on black glass; lit it turns over.
private struct StageButton: ButtonStyle {
    var round = false
    var on = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(on ? Color.black : .white)
            .lineLimit(1)
            .padding(.horizontal, round ? 0 : 14)
            .frame(minWidth: 40, minHeight: 40, maxHeight: 40)
            .background(Capsule().fill(on ? Color.white : Color(white: 0.28).opacity(0.85)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Scene

/// Four flat colours from the cover: the ground, a brighter one on it, a dark
/// one for the land, and a light one for the word being sung.
struct StagePalette: Equatable {
    var ground: Color
    var main: Color
    var soft: Color
    var dark: Color
    var light: Color

    static let standard = StagePalette(hue: 0.035)

    @MainActor
    init(cover: NSImage?) {
        let hue = cover.flatMap { ArtworkPalette.accent(from: $0) }
            .flatMap { NSColor($0).usingColorSpace(.sRGB) }
            .map { Double($0.hueComponent) }
        self.init(hue: hue ?? 0.035)
    }

    private init(hue: Double) {
        func turn(_ by: Double) -> Double { (hue + by + 1).truncatingRemainder(dividingBy: 1) }
        ground = Color(hue: hue, saturation: 0.84, brightness: 0.72)
        main = Color(hue: turn(0.008), saturation: 0.8, brightness: 0.89)
        soft = Color(hue: turn(0.04), saturation: 0.6, brightness: 0.96)
        dark = Color(hue: turn(-0.1), saturation: 0.46, brightness: 0.22)
        light = Color(hue: turn(0.085), saturation: 0.45, brightness: 1)
    }
}

private struct StageScene: View {
    let palette: StagePalette
    /// Which of the three drawings; the same song always gets the same one.
    let seed: Int
    let bpm: Double
    let glows: Bool
    let isPlaying: Bool
    @State private var beat = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                palette.ground
                drawing(size)
            }
            // A breath on every other beat.
            .scaleEffect(beat ? 1.035 : 1.06)
            .overlay {
                if glows {
                    edges.opacity(beat ? 0.8 : 0.3)
                }
            }
        }
        .onAppear { pulse() }
        .onChange(of: isPlaying) { _, _ in pulse() }
        .onChange(of: bpm) { _, _ in pulse() }
    }

    private func pulse() {
        guard isPlaying else {
            withAnimation(.easeOut(duration: 0.4)) { beat = false }
            return
        }
        beat = false
        withAnimation(.easeOut(duration: 60 / max(bpm, 30)).repeatForever(autoreverses: true)) { beat = true }
    }

    @ViewBuilder
    private func drawing(_ size: CGSize) -> some View {
        switch seed {
        case 0:
            disc(palette.main, 0.535, CGPoint(x: 0.7, y: 0.32), size)
            disc(palette.soft, 0.35, CGPoint(x: 0.7, y: 0.32), size)
            Land(kind: .hills).fill(palette.dark)
        case 1:
            disc(palette.main, 0.49, CGPoint(x: 0.5, y: 0.56), size)
            Land(kind: .sea).fill(palette.dark)
            Land(kind: .path).fill(palette.main.opacity(0.6))
        default:
            Land(kind: .bolt).fill(palette.main.opacity(0.75))
            disc(palette.main, 0.21, CGPoint(x: 0.16, y: 0.25), size)
            disc(palette.dark, 0.3, CGPoint(x: 0.86, y: 0.75), size)
        }
    }

    /// Sized by the height, so a wide screen does not turn it into a wall.
    private func disc(_ color: Color, _ part: CGFloat, _ at: CGPoint, _ size: CGSize) -> some View {
        Circle()
            .fill(color)
            .frame(width: size.height * part * 1.25, height: size.height * part * 1.25)
            .position(x: size.width * at.x, y: size.height * at.y)
    }

    private var edges: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: palette.main, location: 0), .init(color: palette.main.opacity(0), location: 0.14),
                    .init(color: palette.main.opacity(0), location: 0.86), .init(color: palette.main, location: 1),
                ],
                startPoint: .leading, endPoint: .trailing
            )
            LinearGradient(
                stops: [
                    .init(color: palette.main, location: 0), .init(color: palette.main.opacity(0), location: 0.16),
                    .init(color: palette.main.opacity(0), location: 0.84), .init(color: palette.main, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }

    private struct Land: Shape {
        enum Kind { case hills, sea, path, bolt }
        let kind: Kind

        func path(in rect: CGRect) -> Path {
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
            }
            var path = Path()
            switch kind {
            case .hills:
                path.move(to: at(0, 0.66))
                path.addCurve(to: at(1, 0.56), control1: at(0.25, 0.51), control2: at(0.5, 0.75))
                path.addLine(to: at(1, 1))
                path.addLine(to: at(0, 1))
            case .sea:
                path.addRect(CGRect(x: rect.minX, y: rect.minY + rect.height * 0.56, width: rect.width, height: rect.height * 0.44))
            case .path:
                path.move(to: at(0.489, 0.56))
                path.addLine(to: at(0.511, 0.56))
                path.addLine(to: at(0.57, 1))
                path.addLine(to: at(0.43, 1))
            case .bolt:
                path.move(to: at(0.585, 0.02))
                path.addLine(to: at(0.323, 0.56))
                path.addLine(to: at(0.507, 0.56))
                path.addLine(to: at(0.454, 1))
                path.addLine(to: at(0.777, 0.37))
                path.addLine(to: at(0.585, 0.37))
            }
            path.closeSubpath()
            return path
        }
    }
}

// MARK: - Words in four ways

/// The line as a poster: its longest word fills the width, the rest stand
/// around it, and each comes alive as it is sung.
private struct PosterWords: View {
    let lines: [LyricsStore.Line]
    let title: String
    let line: Int?
    let word: Int?
    let lit: Color

    var body: some View {
        GeometryReader { proxy in
            let text = line.map { lines[$0].text } ?? title
            let words = LyricsStore.words(text.isEmpty ? "♪" : text)
            let longest = words.map(\.count).max() ?? 1
            FlowLayout(spacing: proxy.size.width * 0.016, lineSpacing: -proxy.size.width * 0.012, centered: true) {
                ForEach(Array(words.enumerated()), id: \.offset) { index, item in
                    let big = item.count == longest || item.count > 6
                    let part = big ? min(0.17, 0.84 / CGFloat(max(5, item.count))) : 0.078
                    let sung = line == nil || index <= (word ?? -1)
                    let now = line != nil && index == word
                    Text(verbatim: item)
                        .font(.system(size: min(proxy.size.width * part, big ? 250 : 120), weight: .heavy))
                        .tracking(-2)
                        .foregroundStyle(now ? AnyShapeStyle(lit) : AnyShapeStyle(.foreground))
                        .opacity(sung ? 1 : 0.2)
                        .scaleEffect(now ? 1.08 : (sung ? 1 : 0.86))
                        .rotationEffect(.degrees(sung ? 0 : -2))
                        .animation(.spring(response: 0.26, dampingFraction: 0.55), value: sung)
                        .animation(.spring(response: 0.26, dampingFraction: 0.55), value: now)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .id(line)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.18), value: line)
    }
}

/// One word at a time, flying out of the depth and past the viewer.
private struct DeepWords: View {
    let lines: [LyricsStore.Line]
    let title: String
    let line: Int?
    let word: Int?
    let lit: Color

    var body: some View {
        GeometryReader { proxy in
            let words = LyricsStore.words(line.map { lines[$0].text } ?? title)
            let index = min(max(word ?? 0, 0), max(words.count - 1, 0))
            let text = words.isEmpty ? "♪" : words[index]
            let key = (line ?? -1) * 1000 + index
            ZStack {
                Text(verbatim: text)
                    .font(.system(size: min(proxy.size.width * min(0.2, 1.1 / CGFloat(max(4, text.count))), 260), weight: .heavy))
                    .tracking(-4)
                    .foregroundStyle(index % 3 == 2 ? AnyShapeStyle(lit) : AnyShapeStyle(.foreground))
                    .lineLimit(1)
                    .fixedSize()
                    .id(key)
                    .transition(.asymmetric(
                        insertion: .modifier(
                            active: Flight(scale: 0.12, angle: index % 2 == 0 ? -40 : 40, opacity: 0),
                            identity: Flight(scale: 1, angle: 0, opacity: 1)
                        ),
                        removal: .modifier(
                            active: Flight(scale: 2.6, angle: 0, opacity: 0),
                            identity: Flight(scale: 1, angle: 0, opacity: 1)
                        )
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.5), value: key)
        }
    }

    private struct Flight: ViewModifier {
        let scale: CGFloat
        let angle: Double
        let opacity: Double

        func body(content: Content) -> some View {
            content
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(scale)
                .opacity(opacity)
        }
    }
}

/// Lines on a turning drum, the sung one facing.
private struct DrumWords: View {
    let lines: [LyricsStore.Line]
    let line: Int?
    let lit: Color

    var body: some View {
        GeometryReader { proxy in
            let current = line ?? 0
            let radius = proxy.size.height * 0.52
            ZStack {
                ForEach(lines.filter { abs($0.id - current) <= 3 }) { item in
                    let angle = Double(item.id - current) * 26
                    let now = item.id == line
                    Text(verbatim: item.text.isEmpty ? "♪" : item.text)
                        .font(.system(size: min(proxy.size.width * 0.056, 82), weight: .heavy))
                        .tracking(-2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(now ? AnyShapeStyle(lit) : AnyShapeStyle(.foreground))
                        .opacity(now ? 1 : 0.28)
                        .scaleEffect(y: max(0.05, cos(angle * .pi / 180)))
                        .rotation3DEffect(.degrees(-angle * 0.6), axis: (x: 1, y: 0, z: 0), perspective: 0.7)
                        .offset(y: sin(angle * .pi / 180) * radius)
                        .opacity(abs(angle) > 80 ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.6, dampingFraction: 0.75), value: current)
        }
    }
}

/// Ink on paper, the word being sung under a marker.
private struct LineWords: View {
    let lines: [LyricsStore.Line]
    let title: String
    let line: Int?
    let word: Int?
    let mark: Color

    var body: some View {
        GeometryReader { proxy in
            let text = line.map { lines[$0].text } ?? title
            let words = LyricsStore.words(text.isEmpty ? "♪" : text)
            let size = min(proxy.size.width * 0.056, 78)
            let next = line.map { $0 + 1 } ?? 0
            VStack(spacing: 20) {
                Spacer(minLength: 0)
                FlowLayout(spacing: size * 0.06, lineSpacing: size * 0.1, centered: true) {
                    ForEach(Array(words.enumerated()), id: \.offset) { index, item in
                        let now = line != nil && index == word
                        Text(verbatim: item)
                            .font(.system(size: size, weight: .heavy))
                            .tracking(-1.5)
                            .foregroundStyle(now ? AnyShapeStyle(Color.white) : AnyShapeStyle(.foreground))
                            .padding(.horizontal, size * 0.14)
                            .background(
                                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                                    .fill(now ? mark : Color.clear)
                            )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: lines.indices.contains(next) ? lines[next].text : " ")
                    .font(.system(size: 23, weight: .medium))
                    .opacity(0.6)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
