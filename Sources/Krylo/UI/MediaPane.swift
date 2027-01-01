import SwiftUI

/// Where it plays, the track, the transport and the words, the sung line lit.
/// A press on a line goes to it.
struct MediaPane: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore
    @ObservedObject var sound: SoundControl
    let openStage: () -> Void
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    @State private var scrubHover = false
    /// Set while dragging, so the bar follows the finger instead of the clock.
    @State private var scrubbing: Double?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Segments(
                    Source.available, title: { $0.title }, selection: Source.named(media.sourceName), fill: true
                ) { $0.open() }
                Button(action: openStage) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text(localized("Stage"))
                    }
                }
                .buttonStyle(StageButtonStyle())
                .help(localized("Lyrics on the whole screen"))
            }
            if let track = media.track {
                HStack(spacing: 15) {
                    artwork(for: track)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(subtitle(for: track))
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Look.text2)
                            }
                            .lineLimit(1)
                            Spacer(minLength: 6)
                            LiveEqualizer(isPlaying: media.isPlaying, color: accent)
                                .frame(width: 22)
                                .padding(.top, 5)
                        }
                        Spacer(minLength: 4)
                        scrubber
                    }
                }
                .frame(height: 90)
                .padding(14)
                .tile(18)
                // Title and artist arrive together, so the whole tile can
                // cross-fade as one unit when the track changes.
                .animation(Theme.artworkAnimation, value: track.key)
                controls
                if config.showLyrics {
                    LyricsStrip(media: media, lyrics: lyrics)
                        .frame(maxHeight: .infinity)
                }
            } else {
                emptyState
                    .tile(18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The three places music usually comes from. The lit one is where it
    /// comes from now; pressing another opens it.
    private enum Source: Hashable {
        case spotify, music, browser

        @MainActor
        static var available: [Source] {
            PlayerApp.spotify.isInstalled ? [.spotify, .music, .browser] : [.music, .browser]
        }

        static func named(_ name: String?) -> Source? {
            switch name {
            case nil: nil
            case "Spotify": .spotify
            case "Music", "Apple Music", "Музыка", "Музика": .music
            default: .browser
            }
        }

        var title: String {
            switch self {
            case .spotify: "Spotify"
            case .music: "Apple Music"
            case .browser: localized("Browser")
            }
        }

        @MainActor
        func open() {
            let workspace = NSWorkspace.shared
            let app: URL? = switch self {
            case .spotify: workspace.urlForApplication(withBundleIdentifier: PlayerApp.spotify.bundleID)
            case .music: workspace.urlForApplication(withBundleIdentifier: PlayerApp.music.bundleID)
            case .browser: URL(string: "https://music.youtube.com").flatMap { workspace.urlForApplication(toOpen: $0) }
            }
            if let app { workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) }
        }
    }

    /// The system often repeats the title as the album name; showing
    /// "Artist — Title" twice reads like a bug.
    private func subtitle(for track: MediaController.Track) -> String {
        var parts = [track.artist]
        if !track.album.isEmpty, track.album != track.title { parts.append(track.album) }
        return parts.filter { !$0.isEmpty }.joined(separator: " — ")
    }

    // MARK: - Artwork

    /// Covers arrive at whatever size the source publishes, so squareness is
    /// a question about proportion, not about exact pixels: a 300x301 cover is
    /// square to everyone looking at it.
    private func isSquare(_ image: NSImage) -> Bool {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return true }
        return abs(size.width / size.height - 1) < 0.02
    }

    private func artwork(for track: MediaController.Track) -> some View {
        ZStack {
            if let image = media.artwork {
                // A square cover fills the box, as it always has. Anything of
                // another shape is fitted into it instead: `.fill` crops by the
                // shorter side, and a 16:9 thumbnail — what a video in a
                // browser tab publishes — loses 44 % of its width that way,
                // 22 % off each edge. On a video frame those edges are what
                // says which video it is: a face, a caption, an object (#33).
                Theme.surface
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: isSquare(image) ? .fill : .fit)
                    .transition(.opacity)
            } else if media.artworkIsPending {
                SkeletonBox(cornerRadius: 16)
            } else {
                // Every source has been asked and none had a cover. The
                // shimmer would go on claiming one is coming, so it steps
                // aside for a plain mark that says the opposite (#78).
                Theme.surface
                Image(systemName: "music.note")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.tertiary)
                    .transition(.opacity)
                    .accessibilityLabel(Text(localized("No artwork")))
            }
        }
        .frame(width: 90, height: 90)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        // The same shape again, this time for the pointer. `clipShape` hides
        // overflow but does not stop it being touched, and that overhang once
        // reached the tab rail on the left, where four icons stopped answering
        // the pointer (#22). Fitting non-square covers takes the overflow away
        // at its source; this stays as the guard it always was.
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 12, y: 5)
        .animation(Theme.artworkAnimation, value: media.artwork)
        .animation(Theme.artworkAnimation, value: media.artworkIsPending)
    }

    // MARK: - Scrubber

    private var progress: Double {
        if let scrubbing { return scrubbing }
        guard media.duration > 0 else { return 0 }
        return min(max(media.position / media.duration, 0), 1)
    }

    private var scrubber: some View {
        VStack(spacing: 2) {
            GeometryReader { geo in
                let width = geo.size.width
                let filled = width * progress
                let height: CGFloat = scrubHover ? 7 : 5

                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surface).frame(height: height)
                    // Deliberately unanimated: a seek has to land under the
                    // cursor at once. Smoothness comes from the tick rate
                    // instead, which keeps each step well under a pixel.
                    Capsule()
                        .fill(accent)
                        .frame(width: filled, height: height)
                    if scrubHover {
                        Circle()
                            .fill(accent)
                            .frame(width: 13, height: 13)
                            .offset(x: min(max(filled - 6.5, 0), width - 13))
                            .shadow(color: .black.opacity(0.4), radius: 3)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { scrubHover = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard width > 0 else { return }
                            scrubbing = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { value in
                            guard width > 0 else { return }
                            let target = min(max(value.location.x / width, 0), 1)
                            // Seek first: clearing `scrubbing` beforehand would
                            // drop the bar back to the old position for a frame
                            // before the new one lands.
                            media.seek(to: media.duration * target)
                            scrubbing = nil
                        }
                )
                .animation(Theme.contentAnimation, value: scrubHover)
            }
            .frame(height: 16)
            HStack {
                Text(formatTime(progress * media.duration))
                Spacer()
                Text(verbatim: "−" + formatTime(max(0, media.duration * (1 - progress))))
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(Look.text2)
        }
    }

    // MARK: - Transport

    /// Skipping is dimmed, not hidden, when the player does not offer it — a
    /// video in a browser tab has nothing to skip to, so the command would
    /// leave and nothing would happen. Dim says "not here"; a button that
    /// looks live and does nothing says "broken". The system's own Now Playing
    /// widget dims the same two arrows on the same session.
    private var controls: some View {
        HStack(spacing: 8) {
            Button { config.showLyrics.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "text.quote")
                    Text(localized("Words"))
                }
            }
            .buttonStyle(PillButtonStyle(prominent: config.showLyrics, height: 34))
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { media.previous() } label: { Image(systemName: "backward.end.fill") }
                .buttonStyle(PillButtonStyle(height: 34, round: true))
                .disabled(!media.canSkip)
            Button { media.togglePlayPause() } label: {
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(PillButtonStyle(prominent: true, height: 34, round: true))
            Button { media.next() } label: { Image(systemName: "forward.end.fill") }
                .buttonStyle(PillButtonStyle(height: 34, round: true))
                .disabled(!media.canSkip)
            Button { sound.setMuted(!sound.isMuted) } label: {
                HStack(spacing: 6) {
                    Image(systemName: sound.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    Text(localized("Sound"))
                }
            }
            .buttonStyle(PillButtonStyle(prominent: !sound.isMuted, height: 34))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .animation(.easeInOut(duration: 0.15), value: media.canSkip)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "music.note.list")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.secondary)
            // Status, not instruction: an empty pane on its own would not say
            // whether nothing is playing or nothing could be read.
            Text("Nothing is playing")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Three or so lines of the song, the sung one in the middle.
private struct LyricsStrip: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore

    var body: some View {
        Group {
            switch lyrics.status {
            case .ready:
                lines
            case .loading:
                note(localized("Looking for the words"))
            case .missing:
                note(localized("No lyrics for this track"))
            case .failed:
                note(localized("Lyrics could not be loaded"))
            case .idle:
                note("")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(Look.text2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var lines: some View {
        // `position` ticks four times a second, which is what moves this.
        let current = lyrics.index(at: media.position)
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 9) {
                    Color.clear.frame(height: 40)
                    ForEach(lyrics.lines) { line in
                        let isNow = line.id == current
                        Button { media.seek(to: max(0, line.time - lyrics.offset)) } label: {
                            Text(verbatim: line.text.isEmpty ? "♪" : line.text)
                                .font(.system(size: isNow ? 18 : 15, weight: isNow ? .bold : .medium))
                                .foregroundStyle(isNow ? Color.white : Color.white.opacity(0.45))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(line.id)
                    }
                    Color.clear.frame(height: 40)
                }
                .padding(.horizontal, 18)
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.25),
                        .init(color: .black, location: 0.75), .init(color: .clear, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .onAppear { proxy.scrollTo(current ?? 0, anchor: .center) }
            .onChange(of: current) { _, line in
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(line ?? 0, anchor: .center) }
            }
        }
    }
}

/// The one button in warm colours: it opens the one thing here that is a show.
struct StageButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color(red: 0.165, green: 0.06, blue: 0.02))
            .padding(.horizontal, 15)
            .frame(height: 34)
            .background(
                Capsule().fill(LinearGradient(
                    colors: [
                        Color(red: 0.85, green: 0.28, blue: 0.23), Color(red: 0.91, green: 0.54, blue: 0.18),
                        Color(red: 0.95, green: 0.75, blue: 0.29),
                    ],
                    startPoint: .leading, endPoint: .trailing
                ))
            )
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
