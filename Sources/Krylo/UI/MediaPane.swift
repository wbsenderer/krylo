import SwiftUI

/// Cover, transport and — where there are any — the words, sung line lit and
/// centred. A press on a line goes to it.
struct MediaPane: View {
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore
    let openStage: () -> Void
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    @State private var scrubHover = false
    /// Set while dragging, so the bar follows the finger instead of the clock.
    @State private var scrubbing: Double?

    var body: some View {
        if let track = media.track {
            VStack(spacing: 12) {
                HStack(spacing: 18) {
                    artwork(for: track)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(subtitle(for: track))
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Look.text2)
                            }
                            .lineLimit(1)
                            Spacer(minLength: 6)
                            Button(action: openStage) {
                                HStack(spacing: 5) {
                                    Image(systemName: "sparkles.tv")
                                    Text(localized("Stage"))
                                }
                            }
                            .buttonStyle(PillButtonStyle(height: 28))
                            .help(localized("Lyrics on the whole screen"))
                        }
                        Spacer(minLength: 6)
                        controls
                        Spacer(minLength: 6)
                        scrubber
                    }
                }
                .frame(height: 148)
                if config.showLyrics {
                    LyricsStrip(media: media, lyrics: lyrics)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // Title and artist arrive together, so the whole column can cross-
            // fade as one unit when the track changes.
            .animation(Theme.artworkAnimation, value: track.key)
        } else {
            emptyState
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
                SkeletonBox(cornerRadius: 18)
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
        .frame(width: 148, height: 148)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        // The same shape again, this time for the pointer. `clipShape` hides
        // overflow but does not stop it being touched, and that overhang once
        // reached the tab rail on the left, where four icons stopped answering
        // the pointer (#22). Fitting non-square covers takes the overflow away
        // at its source; this stays as the guard it always was.
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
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
        HStack(spacing: 10) {
            Text(formatTime(progress * media.duration))
                .frame(width: 38, alignment: .leading)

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
                            .fill(.white)
                            .frame(width: 11, height: 11)
                            .offset(x: min(max(filled - 5.5, 0), width - 11))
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
            .frame(height: 14)

            Text(formatTime(media.duration))
                .frame(width: 38, alignment: .trailing)
        }
        .font(.system(size: 12, weight: .medium).monospacedDigit())
        .foregroundStyle(Look.text2)
    }

    // MARK: - Transport

    /// Skipping is dimmed, not hidden, when the player does not offer it — a
    /// video in a browser tab has nothing to skip to, so the command would
    /// leave and nothing would happen. Dim says "not here"; a button that
    /// looks live and does nothing says "broken". The system's own Now Playing
    /// widget dims the same two arrows on the same session.
    private var controls: some View {
        HStack(spacing: 16) {
            Button { media.previous() } label: { Image(systemName: "backward.fill") }
                .buttonStyle(NotchButtonStyle(size: 36))
                .disabled(!media.canSkip)
                .opacity(media.canSkip ? 1 : 0.35)
            Button { media.togglePlayPause() } label: {
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(PillButtonStyle(prominent: true, height: 42, round: true))
            Button { media.next() } label: { Image(systemName: "forward.fill") }
                .buttonStyle(NotchButtonStyle(size: 36))
                .disabled(!media.canSkip)
                .opacity(media.canSkip ? 1 : 0.35)
            Spacer(minLength: 0)
            Button { config.showLyrics.toggle() } label: {
                Image(systemName: "quote.bubble\(config.showLyrics ? ".fill" : "")")
                    .foregroundStyle(config.showLyrics ? accent : Look.text2)
            }
            .buttonStyle(NotchButtonStyle(size: 34))
            .help(localized("Lyrics"))
        }
        .frame(maxWidth: .infinity)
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
    @Environment(\.krAccent) private var accent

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
        .tile(18)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                                .foregroundStyle(isNow ? accent : Color.white.opacity(0.5))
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
