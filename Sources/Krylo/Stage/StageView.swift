import SwiftUI

struct StageView: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore
    let close: () -> Void
    @ObservedObject private var config = ConfigStore.shared

    @State private var accent = Look.defaultAccent
    @State private var colors: [Color] = PanelBackgroundStyle.artworkFallback
    /// The controls hide while the pointer rests.
    @State private var controlsUntil = Date().addingTimeInterval(4)
    @State private var controlsShown = true

    private var style: StageController.Style {
        StageController.Style(rawValue: config.stageStyle) ?? .poster
    }

    var body: some View {
        ZStack {
            backdrop
            words
                .padding(.horizontal, 60)
            VStack {
                top
                Spacer()
                bottom
            }
            .padding(36)
        }
        .background(Color.black)
        .ignoresSafeArea()
        .environment(\.krAccent, accent)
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
        .animation(.easeInOut(duration: 0.35), value: controlsShown)
        .onAppear { readCover(media.artwork) }
        .onChange(of: media.artwork) { _, image in readCover(image) }
    }

    private func readCover(_ image: NSImage?) {
        guard let image else { return }
        withAnimation(.easeInOut(duration: 1)) {
            if let color = ArtworkPalette.accent(from: image) { accent = color }
            if let picked = ArtworkPalette.colors(from: image) { colors = picked }
        }
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: colors + [.black], startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.9)
            if config.stageGlow {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !media.isPlaying)) { context in
                    StageLights(time: context.date.timeIntervalSinceReferenceDate, colors: [accent] + colors)
                }
            }
            Color.black.opacity(0.25)
        }
    }

    // MARK: - Words

    @ViewBuilder
    private var words: some View {
        if lyrics.status == .ready {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !media.isPlaying)) { context in
                let position = media.livePosition(at: context.date)
                switch style {
                case .poster: PosterWords(lyrics: lyrics, position: position)
                case .deep: DeepWords(lyrics: lyrics, position: position)
                case .drum: DrumWords(lyrics: lyrics, position: position)
                case .line: LineWords(lyrics: lyrics, position: position)
                }
            }
        } else {
            VStack(spacing: 26) {
                CoverArt(image: media.artwork, side: 320, radius: 28)
                    .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
                Text(verbatim: media.track?.title ?? localized("Nothing is playing"))
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(.white)
                Text(verbatim: wordsNote)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.7))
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

    // MARK: - Edges

    private var top: some View {
        HStack(alignment: .top) {
            if config.stageClock {
                TimelineView(.everyMinute) { context in
                    Text(context.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                        .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
            Spacer()
            if controlsShown {
                HStack(spacing: 8) {
                    Segments(
                        StageController.Style.allCases, title: { $0.title }, selection: style
                    ) { config.stageStyle = $0.rawValue }
                    toggle("clock", config.stageClock, localized("Clock")) { config.stageClock.toggle() }
                    toggle("sparkles", config.stageGlow, localized("Lights")) { config.stageGlow.toggle() }
                    Button(action: close) { Image(systemName: "xmark") }
                        .buttonStyle(PillButtonStyle(height: 34, round: true))
                        .help(localized("Close"))
                }
                .transition(.opacity)
            }
        }
    }

    private func toggle(_ symbol: String, _ on: Bool, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(PillButtonStyle(prominent: on, height: 34, round: true))
            .help(help)
    }

    private var bottom: some View {
        HStack(alignment: .bottom, spacing: 18) {
            if lyrics.status == .ready {
                CoverArt(image: media.artwork, side: 76, radius: 14)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: media.track?.title ?? "")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                    Text(verbatim: media.track?.artist ?? "")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.75))
                }
                .lineLimit(1)
                .padding(.bottom, 12)
            }
            Spacer()
            if controlsShown {
                HStack(spacing: 8) {
                    if lyrics.status == .ready {
                        Button { lyrics.shift(by: -0.5) } label: { Image(systemName: "minus") }
                            .buttonStyle(PillButtonStyle(height: 34, round: true))
                            .help(localized("Words later"))
                        Text(verbatim: shiftText)
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.85))
                            .frame(width: 52)
                        Button { lyrics.shift(by: 0.5) } label: { Image(systemName: "plus") }
                            .buttonStyle(PillButtonStyle(height: 34, round: true))
                            .help(localized("Words sooner"))
                            .padding(.trailing, 10)
                    }
                    Button { media.previous() } label: { Image(systemName: "backward.end.fill") }
                        .buttonStyle(PillButtonStyle(height: 40, round: true))
                        .disabled(!media.canSkip)
                    Button { media.togglePlayPause() } label: {
                        Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 46, round: true))
                    Button { media.next() } label: { Image(systemName: "forward.end.fill") }
                        .buttonStyle(PillButtonStyle(height: 40, round: true))
                        .disabled(!media.canSkip)
                }
                .transition(.opacity)
            }
        }
    }

    private var shiftText: String {
        let sign = lyrics.offset > 0 ? "+" : (lyrics.offset < 0 ? "−" : "")
        return sign + String(format: "%.1f", abs(lyrics.offset)) + " " + localized("s")
    }
}

/// Slow coloured lights drifting behind the words.
private struct StageLights: View {
    let time: TimeInterval
    let colors: [Color]

    var body: some View {
        // Gradients rather than blurred circles: a blur this wide, redrawn
        // thirty times a second over a whole screen, is real work for the GPU.
        GeometryReader { proxy in
            ForEach(Array(colors.prefix(4).enumerated()), id: \.offset) { index, color in
                let seed = Double(index) * 1.9
                let beat = 0.5 + 0.5 * sin(time * 4.2 + seed)
                let side = proxy.size.width * CGFloat(0.72 + 0.08 * beat)
                RadialGradient(
                    colors: [color.opacity(0.42 + 0.16 * beat), color.opacity(0)],
                    center: .center, startRadius: 0, endRadius: side / 2
                )
                .frame(width: side, height: side)
                .position(
                    x: proxy.size.width * CGFloat(0.5 + 0.42 * sin(time * 0.21 + seed)),
                    y: proxy.size.height * CGFloat(0.5 + 0.38 * cos(time * 0.17 + seed * 1.4))
                )
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Styles

/// One line, as large as it fits, its words lighting up as they are sung.
private struct PosterWords: View {
    let lyrics: LyricsStore
    let position: TimeInterval

    var body: some View {
        let now = lyrics.word(at: position)
        let text = now.map { lyrics.lines[$0.line].text } ?? ""
        ZStack {
            KaraokeLine(text: text, sung: now?.word ?? -1, size: 120, weight: .black)
                .textCase(.uppercase)
                .minimumScaleFactor(0.3)
                .id(now?.line ?? -1)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
        .frame(maxWidth: .infinity, maxHeight: 560)
        .animation(.easeOut(duration: 0.28), value: now?.line)
    }
}

/// Lines stacked into the distance, the sung one in front.
private struct DeepWords: View {
    let lyrics: LyricsStore
    let position: TimeInterval

    var body: some View {
        let now = lyrics.word(at: position)
        let current = now?.line ?? -1
        ZStack {
            ForEach(lyrics.lines.filter { $0.id >= current - 1 && $0.id <= current + 4 }) { line in
                let depth = Double(line.id - current)
                KaraokeLine(text: line.text, sung: depth == 0 ? (now?.word ?? -1) : -1, size: 76, weight: .heavy)
                    .minimumScaleFactor(0.5)
                    .scaleEffect(depth < 0 ? 1.5 : pow(0.72, depth))
                    .opacity(depth < 0 ? 0 : pow(0.55, depth))
                    .blur(radius: depth < 0 ? 12 : depth * 1.6)
                    .offset(y: depth < 0 ? 260 : -depth * 96 + 60)
                    .zIndex(-depth)
            }
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: current)
    }
}

/// Lines on a turning drum.
private struct DrumWords: View {
    let lyrics: LyricsStore
    let position: TimeInterval

    var body: some View {
        let now = lyrics.word(at: position)
        let current = now?.line ?? -1
        ZStack {
            ForEach(lyrics.lines.filter { abs($0.id - current) <= 4 }) { line in
                let step = Double(line.id - current)
                let angle = step * 22
                let radians = angle * .pi / 180
                KaraokeLine(text: line.text, sung: step == 0 ? (now?.word ?? -1) : -1, size: 58, weight: .bold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .rotation3DEffect(.degrees(-angle), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                    .offset(y: sin(radians) * 330)
                    .opacity(step == 0 ? 1 : max(0, cos(radians)) * 0.45)
            }
        }
        .frame(height: 700)
        .animation(.spring(response: 0.55, dampingFraction: 0.8), value: current)
    }
}

/// The song as one endless line, the word being sung in the middle.
private struct LineWords: View {
    let lyrics: LyricsStore
    let position: TimeInterval

    var body: some View {
        let now = lyrics.word(at: position)
        let current = now?.line ?? -1
        VStack(spacing: 34) {
            line(current - 1, sung: -1, size: 34, opacity: 0.35)
            line(current, sung: now?.word ?? -1, size: 66, opacity: 1)
            line(current + 1, sung: -1, size: 34, opacity: 0.55)
        }
        .animation(.easeInOut(duration: 0.4), value: current)
    }

    @ViewBuilder
    private func line(_ index: Int, sung: Int, size: CGFloat, opacity: Double) -> some View {
        let text = lyrics.lines.indices.contains(index) ? lyrics.lines[index].text : " "
        KaraokeLine(text: text, sung: sung, size: size, weight: .heavy)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .opacity(opacity)
            .id(index)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .offset(y: 50)),
                removal: .opacity.combined(with: .offset(y: -50))
            ))
    }
}

/// One text with the words up to `sung` lit — text, not a row of labels, so
/// it wraps and scales as a sentence.
private struct KaraokeLine: View {
    let text: String
    let sung: Int
    let size: CGFloat
    let weight: Font.Weight
    @Environment(\.krAccent) private var accent

    var body: some View {
        Text(painted)
            .font(.system(size: size, weight: weight))
            .multilineTextAlignment(.center)
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }

    private var painted: AttributedString {
        let words = LyricsStore.words(text)
        guard !words.isEmpty else {
            var rest = AttributedString("♪")
            rest.swiftUI.foregroundColor = Color.white.opacity(0.6)
            return rest
        }
        var line = AttributedString()
        for (index, word) in words.enumerated() {
            var piece = AttributedString(index == words.count - 1 ? word : word + " ")
            piece.swiftUI.foregroundColor = index == sung ? accent : Color.white.opacity(sung >= 0 && index > sung ? 0.55 : 1)
            line.append(piece)
        }
        return line
    }
}
