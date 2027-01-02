import SwiftUI

/// What the folded notch shows while something is going on: it widens a
/// little to each side — the way the Dynamic Island does on a phone — with the
/// cover and an equalizer while music plays, or the time while a timer or the
/// stopwatch runs.
///
/// Drawing only. The interactive area of the folded panel stays exactly the
/// notch (see `NotchScreenPanel.applyActiveRect`), so the wings never swallow
/// a click on a menu bar item that happens to sit next to the cutout — the
/// click goes straight through to it.
struct LiveActivityView: View {
    let vm: NotchViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var timers: TimerStore
    @ObservedObject var power: PowerStore
    @ObservedObject var events: NotchEvents
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    @ObservedObject var countdowns: CountdownStore
    @Environment(\.krAccent) private var tint
    @ObservedObject private var config = ConfigStore.shared
    let isOpen: Bool
    /// The folded notch this grows out of.
    let notchSize: CGSize

    /// What is on screen. Lags `wantsShow` on the way out, so the gap between
    /// two tracks — playback stops for a moment — does not fold the wings and
    /// open them again.
    @State private var shown = false
    /// Bright colour of the current cover, for the equalizer.
    @State private var accent: Color = .white
    /// A fresh hue per track, for the "random" glow.
    @State private var randomHue = Double.random(in: 0..<1)

    private var glowStyle: NotchGlow.Style {
        NotchGlow.Style(rawValue: config.notchGlow) ?? .cover
    }

    /// Only around music: a timer is information, the glow is mood.
    private var glows: Bool { shown && content == .music && glowStyle != .off }

    /// What the wings are about, most urgent first. A countdown that has just
    /// rung, a question waiting for an answer and a power cut about to start
    /// outrank everything: each is about the next few minutes. Then whatever
    /// is going on, in the order arranged on the Activity tab. A cut already
    /// under way is old news: it shows only when asked to, and only when
    /// nothing livelier is on. Last, the standby display.
    private enum Content: Equatable {
        case finished, agentAsks, powerWarning
        case countdown, stopwatch, agentWorks, music, waiting
        case powerOff, chatsAnswered, idle
    }

    private var content: Content? {
        if timers.finishedAt != nil { return .finished }
        if agent.request != nil { return .agentAsks }
        if powerWarning != nil { return .powerWarning }
        for activity in NotchActivity.order where activity.isAllowed {
            switch activity {
            case .agent where agent.state == .working || chats.working > 0: return .agentWorks
            case .timer where timers.isCountdownRunning: return .countdown
            case .timer where timers.isStopwatchRunning: return .stopwatch
            case .music where media.track != nil && media.isPlaying: return .music
            case .countdown where countdowns.pinnedItem != nil: return .waiting
            default: continue
            }
        }
        if powerOutage != nil { return .powerOff }
        if chats.waiting > 0, NotchActivity.agent.isAllowed { return .chatsAnswered }
        return Standby.current == .off ? nil : .idle
    }

    /// The cut starting within the warning time. `power.now` moves at the
    /// moment the warning should begin and again when the cut starts.
    private var powerWarning: PowerStore.Outage? {
        guard config.powerWarnInNotch else { return nil }
        return power.upcoming(within: config.powerWarnMinutes, at: max(Date(), power.now))
    }

    /// The cut under way, when the user wants it kept in sight.
    private var powerOutage: PowerStore.Outage? {
        guard config.powerShowWhileOff,
              case .off(let outage) = power.phase(at: max(Date(), power.now)) else { return nil }
        return outage
    }

    /// The penguin dances with the music, and on its own next to the clock —
    /// standing still it looked broken. About 30 frames a second of a tiny
    /// canvas: a fraction of a percent of CPU.
    private var dancing: Bool {
        shown && (content == .idle || (content == .music && media.isPlaying))
    }

    private var wantsShow: Bool {
        config.liveActivity && !isOpen && content != nil
    }

    /// A square as tall as the notch, plus a little air: room for a sign or a
    /// cover. A wing that holds words is as wide as they are. The two differ,
    /// and the plate leans to the wider one; the cutout stays where it is.
    private var wings: (left: CGFloat, right: CGFloat) {
        let square = notchSize.height + 6
        switch content {
        case .countdown, .finished:
            return (square, max(square, timers.remaining() >= 3600 ? 66 : 52))
        case .stopwatch:
            return (square, max(square, timers.elapsed() >= 3600 ? 66 : 52))
        case .powerWarning, .powerOff:
            // Room for a clock time on the right.
            return (square, max(square, 50))
        case .idle:
            let own = Standby.current.wings
            return (showsCompanionIdle ? square : own.left, own.right)
        case .waiting:
            return (square, max(square, 74))
        case .agentAsks, .agentWorks, .chatsAnswered, .music, nil:
            return (square, square)
        }
    }

    /// The penguin keeps watch beside the clock, for whoever chose it.
    private var showsCompanionIdle: Bool {
        NotchCompanion.current == .penguin && [.clock, .dateTime, .time].contains(Standby.current)
    }

    private var radius: CGFloat { Theme.collapsedTopRadius }

    var body: some View {
        ZStack(alignment: .top) {
            plate
            if !isOpen, let toast {
                Group {
                    if let left = toast.left {
                        LimitToast(event: toast, left: left, notchSize: notchSize)
                    } else if toast.planets.isEmpty {
                        NotchToast(event: toast, notchSize: notchSize)
                    } else {
                        ChatToast(event: toast, notchSize: notchSize).id(toast.title)
                    }
                }
                    .transition(.opacity.combined(with: .scale(scale: 0.86, anchor: .top)))
            }
        }
        .allowsHitTesting(false)
        .animation(Self.animation, value: toast?.title)
        .animation(Self.animation, value: isOpen)
    }

    /// Hangs under the folded notch for a few seconds — or, for a question
    /// from Claude Code, until it is answered.
    private var toast: NotchEvent? {
        if let request = agent.request {
            return NotchEvent(
                symbol: "sparkles", tint: tint, title: localized("Claude Code asks for permission"),
                detail: request.summary.replacingOccurrences(of: "\n", with: " ")
            )
        }
        return events.current
    }

    private var plate: some View {
        let wings = wings
        let width = notchSize.width + (shown ? wings.left + wings.right : 0)
        return ZStack {
            // Under the black plate, so only what spills past its edge shows.
            if glows {
                NotchGlow(
                    style: glowStyle,
                    accent: accent,
                    randomColor: Color(hue: randomHue, saturation: 0.85, brightness: 1),
                    topRadius: radius,
                    bottomRadius: Theme.collapsedBottomRadius + 3,
                    isPlaying: media.isPlaying,
                    bpm: config.glowSpeed,
                    intensity: config.glowIntensity
                )
                .transition(.opacity)
            }
            NotchShape(topRadius: radius, bottomRadius: Theme.collapsedBottomRadius + 3)
                .fill(Color.black)

            HStack(spacing: 0) {
                leftWing
                    .frame(width: wings.left, height: notchSize.height)
                Spacer(minLength: 0)
                rightWing
                    .frame(width: wings.right, height: notchSize.height)
            }
            .padding(.horizontal, radius)
            .opacity(shown ? 1 : 0)
        }
        .frame(width: width + 2 * radius, height: notchSize.height)
        .offset(x: shown ? (wings.right - wings.left) / 2 : 0)
        .opacity(shown ? 1 : 0)
        .allowsHitTesting(false)
        .animation(Self.animation, value: content)
        .animation(Self.animation, value: wings.left)
        .animation(Self.animation, value: wings.right)
        .onAppear { updateAccent(media.artwork) }
        .onChange(of: media.artwork) { _, image in updateAccent(image) }
        .onChange(of: media.track?.key) { _, _ in
            withAnimation(.easeInOut(duration: 0.8)) { randomHue = Double.random(in: 0..<1) }
        }
        .animation(.easeInOut(duration: 0.5), value: glows)
        .task(id: wantsShow) {
            if wantsShow {
                // A beat first: right after the panel closes, its own fold
                // would swallow the growth, and the wings would seem to have
                // simply been there.
                try? await Task.sleep(for: .milliseconds(350))
                if Task.isCancelled { return }
                withAnimation(Self.animation) { shown = true }
                return
            }
            // Opening the panel or switching the feature off takes the wings
            // away at once; music stopping waits a moment first.
            if !(isOpen || !config.liveActivity) {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
            }
            withAnimation(Self.animation) { shown = false }
        }
    }

    private static let animation = Animation.spring(response: 0.42, dampingFraction: 0.72)

    @ViewBuilder
    private var leftWing: some View {
        switch content {
        case .finished:
            FinishedBell()
        case .countdown:
            Image(systemName: timers.phase == .rest ? "cup.and.saucer.fill" : "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
        case .stopwatch:
            Image(systemName: "stopwatch")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.green)
        case .powerWarning:
            LayerPulse(symbol: "bolt.trianglebadge.exclamationmark.fill", color: .systemOrange)
                .frame(width: 22, height: 20)
        case .powerOff:
            Image(systemName: "bolt.slash.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.36, blue: 0.34))
        case .agentWorks where chats.working > 0:
            LayerOrbits(rings: chats.rings, small: true)
                .frame(width: 22, height: 22)
        case .agentAsks, .agentWorks:
            WingSymbol(name: "sparkles", color: tint)
        case .chatsAnswered:
            // Landed: one planet for each, up to three.
            HStack(spacing: -4) {
                ForEach(chats.list.filter { $0.state != .working && $0.fresh }.prefix(3)) { chat in
                    Circle()
                        .fill(chats.color(of: chat.profile))
                        .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
                        .frame(width: 12, height: 12)
                }
            }
        case .waiting:
            if let item = countdowns.pinnedItem {
                WingSymbol(name: item.symbol, color: Color(hex: item.color) ?? .white)
            }
        case .idle:
            if showsCompanionIdle {
                companion
            } else {
                StandbyWing(kind: .current, side: .left, vm: vm)
            }
        case .music, nil:
            companion
        }
    }

    /// The cover or the penguin.
    @ViewBuilder
    private var companion: some View {
        let side = max(12, notchSize.height - 10)
        switch NotchCompanion.current {
        case .penguin:
            DancingPenguin(isPlaying: dancing, bpm: config.glowSpeed)
                .frame(width: side + 2, height: side + 2)
        case .cover:
            artwork
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        switch content {
        case .finished:
            Text(verbatim: "0:00")
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.red)
        case .countdown:
            // Once a second is all a folded clock needs.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(verbatim: TimerStore.clock(timers.remaining(at: context.date), countdown: true))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        case .stopwatch:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(verbatim: TimerStore.clock(timers.elapsed(at: context.date)))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        case .agentAsks:
            WingSymbol(name: "questionmark.circle.fill", color: tint)
        case .agentWorks:
            if chats.working > 0 {
                WingText("\(chats.working)")
            } else {
                LiveEqualizer(isPlaying: shown, color: tint)
            }
        case .chatsAnswered:
            WingText("\(chats.waiting)")
        case .waiting:
            if let item = countdowns.pinnedItem {
                // Days do not need a tick every second.
                TimelineView(.periodic(
                    from: .now, by: item.isPaused || item.remaining() > 86_400 ? 60 : 1
                )) { context in
                    WingText(Self.short(item.remaining(at: context.date)))
                }
            }
        case .idle:
            StandbyWing(kind: .current, side: .right, vm: vm)
        case .powerWarning:
            // When it goes: the time, not a countdown — "at 18:00" is what
            // people plan around.
            powerTime(powerWarning?.start, color: .orange)
        case .powerOff:
            // When it comes back.
            powerTime(powerOutage?.end, color: Color(red: 0.36, green: 0.86, blue: 0.55))
        case .music, nil:
            LiveEqualizer(isPlaying: media.isPlaying && shown, color: accent)
        }
    }

    @ViewBuilder
    private func powerTime(_ date: Date?, color: Color) -> some View {
        if let date {
            Text(verbatim: PowerStore.clock.string(from: date))
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// "12 d", "4:59:12": days are enough while there are any.
    private static func short(_ seconds: TimeInterval) -> String {
        let days = Int(seconds) / 86_400
        return days > 0 ? localized("%d d", days) : TimerStore.clock(seconds, countdown: true)
    }

    private func updateAccent(_ image: NSImage?) {
        guard let image, let color = ArtworkPalette.accent(from: image) else { return }
        withAnimation(.easeInOut(duration: 0.5)) { accent = color }
    }

    @ViewBuilder
    private var artwork: some View {
        let side = max(12, notchSize.height - 12)
        Group {
            if let image = media.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Theme.surfaceHover
                    Image(systemName: "music.note")
                        .font(.system(size: side * 0.5, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

/// The notch grown wider and down: a mark and a number beside the cutout, the
/// news itself under it.
private struct NotchToast: View {
    let event: NotchEvent
    let notchSize: CGSize

    var body: some View {
        let width = max(notchSize.width + 176, 340)
        let wing = (width - notchSize.width) / 2
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: event.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(event.tint)
                    .frame(width: wing)
                Spacer(minLength: 0)
                Text(verbatim: event.short ? event.detail : "")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(width: wing)
            }
            .frame(height: notchSize.height)
            VStack(spacing: 1) {
                Text(verbatim: event.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                if !event.short {
                    Text(verbatim: event.detail)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(Look.text2)
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 18)
            .padding(.top, 2)
            if let progress = event.progress {
                Meter(value: progress, color: event.tint, height: 4)
                    .padding(.horizontal, 18)
                    .padding(.top, 7)
            }
            Color.clear.frame(height: 11)
        }
        .frame(width: width)
        .background(
            NotchShape(topRadius: Theme.collapsedTopRadius, bottomRadius: 22)
                .fill(Color.black)
                .padding(.horizontal, -Theme.collapsedTopRadius)
        )
    }
}

/// A limit is nearly used up.
private struct LimitToast: View {
    let event: NotchEvent
    let left: Int
    let notchSize: CGSize

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchSize.height)
            HStack(spacing: 13) {
                LimitOrbit(left: left, color: event.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: event.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(verbatim: event.detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Look.text2)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .frame(height: 50)
            Color.clear.frame(height: 9)
        }
        .frame(width: max(notchSize.width + 176, 340))
        .background(
            NotchShape(topRadius: Theme.collapsedTopRadius, bottomRadius: 22)
                .fill(Color.black)
                .padding(.horizontal, -Theme.collapsedTopRadius)
        )
    }
}

/// A chat has answered: its planet leaves the orbit, flies round the cutout and
/// lands beside its name.
private struct ChatToast: View {
    let event: NotchEvent
    let notchSize: CGSize
    @State private var flown = false
    @State private var told = false

    private struct Flight {
        var x: CGFloat = -8
        var y: CGFloat = -33
        var scale: CGFloat = 0.4
    }

    private static let size: CGFloat = 24

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchSize.height)
            HStack(spacing: 14) {
                planets
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: event.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(verbatim: event.detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Look.text2)
                }
                .lineLimit(1)
                .truncationMode(.tail)
                .opacity(told ? 1 : 0)
                .offset(y: told ? 0 : 6)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .frame(height: 42)
            Color.clear.frame(height: 9)
        }
        .frame(width: max(notchSize.width + 176, 340))
        .background(
            NotchShape(topRadius: Theme.collapsedTopRadius, bottomRadius: 22)
                .fill(Color.black)
                .padding(.horizontal, -Theme.collapsedTopRadius)
        )
        .onAppear {
            flown = true
            withAnimation(.easeOut(duration: 0.3).delay(0.95)) { told = true }
        }
    }

    private var planets: some View {
        HStack(spacing: -9) {
            ForEach(Array(event.planets.enumerated()), id: \.offset) { index, color in
                Circle()
                    .fill(color)
                    .overlay {
                        if index == event.planets.count - 1 {
                            Image(systemName: event.symbol)
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(Look.ink)
                                .opacity(told ? 1 : 0)
                        }
                    }
                    .overlay(Circle().strokeBorder(Color.black, lineWidth: event.planets.count > 1 ? 1.5 : 0))
                    .frame(width: Self.size, height: Self.size)
                    .keyframeAnimator(initialValue: Flight(), trigger: flown) { view, flight in
                        view.scaleEffect(flight.scale).offset(x: flight.x, y: flight.y)
                    } keyframes: { _ in
                        let late = Double(index) * 0.14
                        KeyframeTrack(\.x) {
                            LinearKeyframe(-8, duration: 0.02 + late)
                            CubicKeyframe(210, duration: 0.5)
                            CubicKeyframe(0, duration: 0.5)
                        }
                        KeyframeTrack(\.y) {
                            LinearKeyframe(-33, duration: 0.02 + late)
                            CubicKeyframe(-6, duration: 0.5)
                            SpringKeyframe(0, duration: 0.5)
                        }
                        KeyframeTrack(\.scale) {
                            LinearKeyframe(0.4, duration: 0.02 + late)
                            CubicKeyframe(0.75, duration: 0.5)
                            SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                        }
                    }
            }
        }
    }
}

/// Bars for the folded notch. Once a timeline, redrawn by the app thirty
/// times a second; now Core Animation keyframes, started when the bars reach
/// the screen, so the app sleeps while they move.
struct LiveEqualizer: View {
    let isPlaying: Bool
    let color: Color

    var body: some View {
        // Core Animation plays the bars; see `LayerAnimations.swift`.
        LayerEqualizer(isPlaying: isPlaying, color: color)
            .frame(height: 14)
    }
}

/// A bell that keeps nodding until the countdown is acknowledged.
private struct FinishedBell: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Image(systemName: "bell.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.red)
                .rotationEffect(.degrees(sin(t * 14) * 14), anchor: .top)
        }
    }
}

/// Light spilling from the widened notch while music plays, pulsing like the
/// ring on a speaker.
///
/// The pulse is a rhythm, not the music's: a kick at about 120 beats a minute
/// over two slow waves. Following the real sound would mean capturing system
/// audio for as long as anything plays — a permission and a cost out of
/// proportion to a decoration.
struct NotchGlow: View {
    enum Style: String, CaseIterable, Identifiable {
        case off, cover, rainbow, random
        var id: String { rawValue }

        var title: String {
            switch self {
            case .off: localized("Off")
            case .cover: localized("Cover")
            case .rainbow: localized("Rainbow")
            case .random: localized("Random")
            }
        }
    }

    let style: Style
    let accent: Color
    let randomColor: Color
    let topRadius: CGFloat
    let bottomRadius: CGFloat
    let isPlaying: Bool
    /// Beats per minute of the pulse.
    var bpm: Double = 120
    /// 1 is the original strength; below dims and narrows, above widens and
    /// brightens.
    var intensity: Double = 1

    /// Room around the outline for the halo to spill into.
    private static let margin: CGFloat = 48

    var body: some View {
        // Core Animation plays the pulse; see `LayerAnimations.swift`.
        LayerGlow(
            style: style,
            color: style == .random ? randomColor : accent,
            topRadius: topRadius,
            bottomRadius: bottomRadius,
            isPlaying: isPlaying,
            bpm: bpm,
            intensity: intensity,
            margin: Self.margin
        )
        .padding(-Self.margin)
        .allowsHitTesting(false)
    }
}
