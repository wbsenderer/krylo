import AppKit
import QuartzCore
import SwiftUI

// The folded notch's moving parts — equalizer, penguin, glow — as Core
// Animation rather than as SwiftUI timelines.
//
// A `TimelineView` asks the app for every frame: thirty times a second the
// main thread wakes, re-evaluates the view, re-renders it and commits the
// window. Measured, any one of the three kept Krylo at about 10 % of a core
// for as long as music played. Here the motion is handed to the system once —
// keyframes, a duration, repeat forever — and the render server plays it
// without waking the app at all. The app is asked again only when something
// actually changes: the track's colour, play and pause, the tempo.

/// Converts once per change, not per frame.
private extension Color {
    var cg: CGColor { NSColor(self).usingColorSpace(.sRGB)?.cgColor ?? NSColor(self).cgColor }
}

/// Core Animation runs at the display's own rate — 120 Hz on a ProMotion
/// screen — unless told otherwise, and every one of those frames is work for
/// WindowServer. A bar, a penguin and a soft glow read as smooth at 24–30.
private extension CAAnimation {
    func capped(at fps: Float) -> Self {
        preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: fps, preferred: fps)
        return self
    }
}

/// A plain layer-hosting view: the layers are ours, AppKit only places it.
class LayerHostView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The folded notch is built long before anything plays, and a layer
    /// animates only once it is on screen — so the motion is (re)started on
    /// arrival in a window and when the screen's scale changes.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { windowChanged() }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
        if window != nil { windowChanged() }
    }

    /// Restart whatever moves.
    func windowChanged() {}
}

// MARK: - Equalizer

/// Four bars rising and falling at unrelated speeds. Flat while paused.
struct LayerEqualizer: NSViewRepresentable {
    let isPlaying: Bool
    let color: Color

    func makeNSView(context: Context) -> EqualizerView { EqualizerView(frame: .zero) }

    func updateNSView(_ view: EqualizerView, context: Context) {
        view.update(playing: isPlaying, color: color.cg)
    }
}

final class EqualizerView: LayerHostView {
    private static let speeds: [Double] = [5.3, 7.1, 6.2, 8.3]
    private static let phases: [Double] = [0, 1.4, 2.3, 0.8]
    /// Long enough that the loop is never noticed; the two sines per bar
    /// make the pattern itself look unrepeating.
    private static let period: Double = 12
    private static let samples = 360

    private var bars: [CALayer] = []
    private var playing = false
    private var color: CGColor?
    private var laidOut: CGSize = .zero

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for _ in 0..<4 {
            let bar = CALayer()
            bar.cornerRadius = 1.25
            layer?.addSublayer(bar)
            bars.append(bar)
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 4 * 2.5 + 3 * 2, height: 14) }

    func update(playing: Bool, color: CGColor) {
        if self.color != color {
            self.color = color
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.5)
            bars.forEach { $0.backgroundColor = color }
            CATransaction.commit()
        }
        guard self.playing != playing else { return }
        self.playing = playing
        restart()
    }

    override func windowChanged() { restart() }

    override func layout() {
        super.layout()
        // Moved, not resized: the bars keep their beat.
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let total = 4 * 2.5 + 3 * 2.0
        let x0 = (bounds.width - total) / 2
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: 2.5, height: 3)
            bar.position = CGPoint(x: x0 + CGFloat(index) * 4.5 + 1.25, y: bounds.midY)
        }
        CATransaction.commit()
        restart()
    }

    private func restart() {
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "dance")
            guard playing, window != nil else { continue }
            let speed = Self.speeds[index]
            let phase = Self.phases[index]
            let values: [CGFloat] = (0...Self.samples).map { step in
                let t = Self.period * Double(step) / Double(Self.samples)
                let wave = (sin(t * speed + phase) + sin(t * speed * 0.57 + phase * 2)) / 2
                return 3 + CGFloat((wave + 1) / 2) * 11
            }
            let animation = CAKeyframeAnimation(keyPath: "bounds.size.height")
            animation.values = values
            animation.duration = Self.period
            animation.repeatCount = .infinity
            animation.calculationMode = .linear
            bar.add(animation.capped(at: 30), forKey: "dance")
        }
    }
}

// MARK: - Penguin

/// The penguin's dance as frames drawn once and flipped by the system.
struct LayerPenguin: NSViewRepresentable {
    let dancing: Bool
    let bpm: Double

    func makeNSView(context: Context) -> PenguinView { PenguinView(frame: .zero) }

    func updateNSView(_ view: PenguinView, context: Context) {
        view.update(dancing: dancing, bpm: bpm)
    }
}

final class PenguinView: LayerHostView {
    /// Frames per sway (two beats), and sways per loop: the blink lands in
    /// the last one, so it comes round every four sways.
    private static let framesPerSway = 24
    private static let sways = 4

    /// Rendered frames by pixel size, shared by every screen's notch.
    @MainActor private static var cache: [Int: (still: CGImage, dance: [CGImage])] = [:]

    private let sprite = CALayer()
    private var dancing = false
    private var bpm: Double = 120
    private var pixels = 0

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    override init(frame: NSRect) {
        super.init(frame: frame)
        sprite.contentsGravity = .resizeAspect
        layer?.addSublayer(sprite)
    }

    override func windowChanged() { restart() }

    func update(dancing: Bool, bpm: Double) {
        guard self.dancing != dancing || self.bpm != bpm else { return }
        self.dancing = dancing
        self.bpm = bpm
        restart()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.frame = bounds
        CATransaction.commit()
        let scale = window?.backingScaleFactor ?? 2
        let side = Int((min(bounds.width, bounds.height) * scale).rounded())
        if side != pixels {
            pixels = side
            restart()
        }
    }

    private func restart() {
        sprite.removeAnimation(forKey: "dance")
        guard pixels > 0, let frames = Self.frames(pixels: pixels) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = frames.still
        sprite.contentsScale = window?.backingScaleFactor ?? 2
        CATransaction.commit()
        guard dancing, window != nil else { return }
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames.dance
        animation.calculationMode = .discrete
        // One sway is two beats.
        animation.duration = Double(Self.sways) * 2 * 60 / max(bpm, 30)
        animation.repeatCount = .infinity
        // The frames change 24 times a sway at most; no point drawing more.
        sprite.add(animation.capped(at: 24), forKey: "dance")
    }

    @MainActor
    private static func frames(pixels: Int) -> (still: CGImage, dance: [CGImage])? {
        if let cached = cache[pixels] { return cached }
        let side = CGFloat(pixels) / 2
        func render(time: TimeInterval, dancing: Bool, eyesClosed: Bool) -> CGImage? {
            let renderer = ImageRenderer(content:
                Canvas { ctx, size in
                    DancingPenguin.drawFlat(
                        in: &ctx, size: size, time: time, bpm: 120,
                        dancing: dancing, eyesClosed: eyesClosed
                    )
                }
                .frame(width: side, height: side)
            )
            renderer.scale = 2
            return renderer.cgImage
        }
        guard let still = render(time: 0, dancing: false, eyesClosed: false) else { return nil }
        // At 120 bpm a sway lasts one second, so frame times are simply its
        // fractions; the animation's duration rescales them to any tempo.
        let total = framesPerSway * sways
        var dance: [CGImage] = []
        dance.reserveCapacity(total)
        for index in 0..<total {
            let time = Double(index) / Double(framesPerSway)
            let blink = index >= total - 3
            guard let frame = render(time: time, dancing: true, eyesClosed: blink) else { return nil }
            dance.append(frame)
        }
        let result = (still: still, dance: dance)
        cache[pixels] = result
        return result
    }
}

// MARK: - Glow

/// The glow around the widened notch: a soft halo and a thin bright line
/// along the panel's outline, pulsing on a beat. The blur is the system's
/// shadow, which the render server redraws on its own as the radius moves.
struct LayerGlow: NSViewRepresentable {
    let style: NotchGlow.Style
    let color: Color
    let topRadius: CGFloat
    let bottomRadius: CGFloat
    let isPlaying: Bool
    let bpm: Double
    let intensity: Double
    /// Room around the outline for the halo to spill into.
    let margin: CGFloat

    func makeNSView(context: Context) -> GlowView { GlowView(frame: .zero) }

    func updateNSView(_ view: GlowView, context: Context) {
        view.update(GlowView.Settings(
            rainbow: style == .rainbow,
            color: color.cg,
            topRadius: topRadius,
            bottomRadius: bottomRadius,
            playing: isPlaying,
            bpm: bpm,
            intensity: intensity,
            margin: margin
        ))
    }
}

final class GlowView: LayerHostView {
    struct Settings: Equatable {
        var rainbow: Bool
        var color: CGColor
        var topRadius: CGFloat
        var bottomRadius: CGFloat
        var playing: Bool
        var bpm: Double
        var intensity: Double
        var margin: CGFloat
    }

    private static let rainbowColors: [CGColor] = [
        NSColor.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemMint,
        .systemCyan, .systemBlue, .systemPurple, .systemPink, .systemRed,
    ].map(\.cgColor)

    /// Solid colour: the halo and the line drawn directly.
    private let halo = CALayer()
    private let line = CAShapeLayer()
    /// Rainbow: a turning conic gradient seen through the same two shapes.
    private let rainbowHolder = CALayer()
    private let rainbowGradient = CAGradientLayer()
    private let rainbowMask = CALayer()
    private let maskHalo = CALayer()
    private let maskLine = CAShapeLayer()

    private var settings: Settings?
    private var laidOut: CGSize = .zero

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    override init(frame: NSRect) {
        super.init(frame: frame)
        guard let root = layer else { return }
        for shadowed in [halo, maskHalo] {
            shadowed.shadowOffset = .zero
            shadowed.shadowOpacity = 0
        }
        for stroke in [line, maskLine] {
            stroke.fillColor = nil
            stroke.lineCap = .round
            stroke.lineJoin = .round
            stroke.shadowOffset = .zero
            stroke.shadowRadius = 1.5
            stroke.shadowOpacity = 1
        }
        maskHalo.shadowColor = .white
        maskLine.strokeColor = .white
        maskLine.shadowColor = .white
        rainbowMask.addSublayer(maskHalo)
        rainbowMask.addSublayer(maskLine)
        rainbowGradient.type = .conic
        rainbowGradient.colors = Self.rainbowColors
        rainbowGradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        rainbowGradient.endPoint = CGPoint(x: 0.5, y: 0)
        rainbowHolder.addSublayer(rainbowGradient)
        rainbowHolder.mask = rainbowMask
        root.addSublayer(rainbowHolder)
        root.addSublayer(halo)
        root.addSublayer(line)
    }

    func update(_ new: Settings) {
        guard new != settings else { return }
        let old = settings
        settings = new
        // Only a colour changed: let it fade, keep the beat going.
        if var compare = old {
            compare.color = new.color
            if compare == new {
                applyColor(new)
                return
            }
        }
        rebuild()
    }

    override func windowChanged() { rebuild() }

    override func layout() {
        super.layout()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        rebuild()
    }

    private func applyColor(_ s: Settings) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.6)
        halo.shadowColor = s.color
        line.strokeColor = s.color
        line.shadowColor = s.color
        CATransaction.commit()
    }

    private func rebuild() {
        guard let s = settings, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // The outline, in the view's own (bottom-up) coordinates: SwiftUI
        // draws top-down, so the shape is flipped on the way across.
        let rect = bounds.insetBy(dx: s.margin, dy: s.margin)
        let shape = NotchShape(topRadius: s.topRadius, bottomRadius: s.bottomRadius)
            .path(in: CGRect(origin: .zero, size: rect.size)).cgPath
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: rect.minX, ty: rect.maxY)
        let outline = shape.copy(using: &flip) ?? shape

        let k = CGFloat(s.intensity)
        let haloPath = outline.copy(strokingWithWidth: 5 * k, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let lineWidth = 1.6 * max(0.6, min(k, 1.5))

        for sub in [halo, line, rainbowHolder, rainbowMask, maskHalo, maskLine] {
            sub.frame = bounds
            sub.removeAllAnimations()
        }
        rainbowGradient.removeAllAnimations()
        halo.shadowPath = haloPath
        maskHalo.shadowPath = haloPath
        line.path = outline
        maskLine.path = outline
        line.lineWidth = lineWidth
        maskLine.lineWidth = lineWidth

        halo.shadowColor = s.color
        line.strokeColor = s.color
        line.shadowColor = s.color

        // A square comfortably larger than the view, turned about its middle.
        let side = max(bounds.width, bounds.height) * 1.5
        rainbowGradient.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        rainbowGradient.position = CGPoint(x: bounds.midX, y: bounds.midY)

        halo.isHidden = s.rainbow
        line.isHidden = s.rainbow
        rainbowHolder.isHidden = !s.rainbow

        let haloTarget = s.rainbow ? maskHalo : halo
        let lineTarget = s.rainbow ? maskLine : line

        // Still: the resting values the old glow had with nothing playing.
        let rest = 0.35
        // A fixed, mid-pulse radius; the beat is carried by opacity alone.
        for shadowed in [halo, maskHalo] {
            shadowed.shadowRadius = Self.haloRadius(0.5, k)
            shadowed.shadowOpacity = 1
            shadowed.opacity = 1
            shadowed.shouldRasterize = true
            shadowed.rasterizationScale = window?.backingScaleFactor ?? 2
        }
        // The thin line has its own small blur: rasterized too, so fading
        // it is a fade and not a redraw.
        for stroke in [line, maskLine] {
            stroke.shouldRasterize = true
            stroke.rasterizationScale = window?.backingScaleFactor ?? 2
        }
        haloTarget.opacity = Self.haloOpacity(rest, k)
        lineTarget.opacity = Self.lineOpacity(rest, k)
        CATransaction.commit()

        guard s.playing, window != nil else { return }

        // One loop of sixteen beats; the slow swell is made of whole waves
        // per loop, so the seam does not jump.
        let beatLength = 60 / max(s.bpm, 30)
        let loop = 16 * beatLength
        let samples = 16 * 12
        let beats: [Double] = (0...samples).map { step in
            let t = loop * Double(step) / Double(samples)
            let phase = (t / beatLength).truncatingRemainder(dividingBy: 1)
            let kick = exp(-phase * 5)
            let swell = (sin(2 * .pi * 3 * t / loop) + sin(2 * .pi * 5 * t / loop + 1.3)) / 4 + 0.5
            return min(1, 0.6 * kick + 0.4 * swell)
        }
        func keyframes(_ path: String, _ value: (Double) -> Double) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: path)
            animation.values = beats.map { value($0) }
            animation.duration = loop
            animation.repeatCount = .infinity
            animation.calculationMode = .linear
            return animation.capped(at: 30)
        }
        // Opacity only: the halo is rasterized once, and fading a finished
        // bitmap is the cheapest thing a compositor does. Moving the blur
        // radius instead made WindowServer re-blur it every frame.
        haloTarget.add(keyframes("opacity") { Double(Self.haloOpacity($0, k)) }, forKey: "beat.opacity")
        lineTarget.add(keyframes("opacity") { Double(Self.lineOpacity($0, k)) }, forKey: "beat.opacity")

        if s.rainbow {
            // 80° a second, as before.
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = -2 * Double.pi
            turn.duration = 360.0 / 80
            turn.repeatCount = .infinity
            rainbowGradient.add(turn.capped(at: 30), forKey: "turn")
        }
    }

    private static func haloRadius(_ beat: Double, _ k: CGFloat) -> CGFloat {
        CGFloat(9 + 9 * beat) * k
    }

    private static func haloOpacity(_ beat: Double, _ k: CGFloat) -> Float {
        Float(min(1, (0.45 + 0.55 * beat) * Double(min(k, 1.3))))
    }

    private static func lineOpacity(_ beat: Double, _ k: CGFloat) -> Float {
        Float(min(1, (0.55 + 0.45 * beat) * Double(min(k, 1.2))))
    }
}

// MARK: - Orbits

/// One Chrome profile: its colour and how many of its chats are at work.
struct OrbitRing: Equatable {
    let color: Color
    let planets: Int
}

/// Chats at work going round, a ring per profile. In the folded notch the
/// rings are one.
struct LayerOrbits: NSViewRepresentable {
    let rings: [OrbitRing]
    var small = false

    func makeNSView(context: Context) -> OrbitsView { OrbitsView(frame: .zero) }

    func updateNSView(_ view: OrbitsView, context: Context) { view.update(rings, small: small) }
}

final class OrbitsView: LayerHostView {
    private var rings: [OrbitRing] = []
    private var small = false
    private var laidOut: CGSize = .zero

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    override init(frame: NSRect) { super.init(frame: frame) }

    func update(_ rings: [OrbitRing], small: Bool) {
        guard rings != self.rings || small != self.small else { return }
        self.rings = rings
        self.small = small
        rebuild()
    }

    override func windowChanged() { rebuild() }

    override func layout() {
        super.layout()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        rebuild()
    }

    private func rebuild() {
        guard let root = layer, bounds.width > 4, bounds.height > 4 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        let outer = min(bounds.width, bounds.height) / 2 - (small ? 3 : 8)
        if small {
            // Everybody on one ring, each in the colour of their profile.
            let all = rings.flatMap { ring in Array(repeating: ring.color, count: ring.planets) }.prefix(4)
            add(radius: outer, track: .white, planets: Array(all), size: 5.5, period: 4, trail: 0.7)
        } else {
            let inner = outer * 0.48
            let gap = rings.count > 1 ? (outer - inner) / CGFloat(rings.count - 1) : 0
            for (index, ring) in rings.enumerated() {
                add(
                    radius: rings.count > 1 ? inner + gap * CGFloat(index) : outer * 0.78,
                    track: ring.color,
                    planets: Array(repeating: ring.color, count: min(ring.planets, 6)),
                    size: 12, period: 9 + Double(index) * 5, trail: 0.9
                )
            }
        }
        CATransaction.commit()
    }

    private func add(
        radius: CGFloat, track: Color, planets: [Color], size: CGFloat, period: Double, trail: CGFloat
    ) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let circle = CAShapeLayer()
        circle.path = CGPath(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2),
            transform: nil
        )
        circle.fillColor = nil
        circle.strokeColor = track.opacity(0.26).cg
        circle.lineWidth = small ? 1.2 : 1.5
        layer?.addSublayer(circle)
        guard !planets.isEmpty else { return }

        let spinner = CALayer()
        spinner.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        spinner.position = center
        let hub = CGPoint(x: radius, y: radius)
        for (index, color) in planets.enumerated() {
            let angle = CGFloat(index) / CGFloat(planets.count) * 2 * .pi
            // They go clockwise, so the tail is on the side the angle grows.
            let tail = CAShapeLayer()
            let arc = CGMutablePath()
            arc.addArc(
                center: hub, radius: radius, startAngle: angle,
                endAngle: angle + min(trail, 5 / CGFloat(planets.count)), clockwise: false
            )
            tail.path = arc
            tail.fillColor = nil
            tail.strokeColor = color.opacity(0.55).cg
            tail.lineWidth = small ? 1.6 : 2.5
            tail.lineCap = .round
            spinner.addSublayer(tail)
            let planet = CALayer()
            planet.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            planet.cornerRadius = size / 2
            planet.backgroundColor = color.cg
            planet.position = CGPoint(x: hub.x + cos(angle) * radius, y: hub.y + sin(angle) * radius)
            spinner.addSublayer(planet)
        }
        layer?.addSublayer(spinner)
        guard window != nil else { return }
        // Started from where the clock says it should be by now: a chat that
        // joins or leaves must not throw the others back to the beginning.
        let turned = (CACurrentMediaTime() / period).truncatingRemainder(dividingBy: 1) * 2 * .pi
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = -turned
        animation.toValue = -turned - 2 * .pi
        animation.duration = period
        animation.repeatCount = .infinity
        spinner.add(animation.capped(at: 30), forKey: "turn")
    }
}

// MARK: - Pulse

/// A sign that breathes: the warning before a power cut.
struct LayerPulse: NSViewRepresentable {
    let symbol: String
    let color: NSColor

    func makeNSView(context: Context) -> PulseView { PulseView(frame: .zero) }

    func updateNSView(_ view: PulseView, context: Context) { view.update(symbol, color) }
}

final class PulseView: LayerHostView {
    private let sign = CALayer()
    private var symbol = ""
    private var color = NSColor.white

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.addSublayer(sign)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    func update(_ symbol: String, _ color: NSColor) {
        guard symbol != self.symbol || color != self.color else { return }
        self.symbol = symbol
        self.color = color
        draw()
    }

    override func windowChanged() { draw() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sign.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    private func draw() {
        let style = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        guard let plain = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(style) else { return }
        let color = color
        let tinted = NSImage(size: plain.size, flipped: false) { rect in
            plain.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sign.bounds = CGRect(origin: .zero, size: plain.size)
        sign.contentsScale = scale
        sign.contents = tinted.layerContents(forContentsScale: scale)
        CATransaction.commit()
        guard window != nil, sign.animation(forKey: "pulse") == nil else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.5
        pulse.duration = 0.8
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sign.add(pulse.capped(at: 20), forKey: "pulse")
    }
}

// MARK: - Tank

/// A ball with liquid in it and a ring around, both as full as `share`.
struct LayerTank: NSViewRepresentable {
    let share: Double
    let color: Color

    func makeNSView(context: Context) -> TankView { TankView(frame: .zero) }

    func updateNSView(_ view: TankView, context: Context) { view.update(share, color) }
}

final class TankView: LayerHostView {
    private let track = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let ball = CALayer()
    private let liquid = CAShapeLayer()
    private var share = -1.0
    private var color = Color.clear

    override init(frame: NSRect) {
        super.init(frame: frame)
        for shape in [track, ring] {
            shape.fillColor = nil
            shape.lineWidth = 3.6
            shape.lineCap = .round
            layer?.addSublayer(shape)
        }
        ball.masksToBounds = true
        ball.backgroundColor = Color.white.opacity(0.1).cg
        ball.addSublayer(liquid)
        layer?.addSublayer(ball)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not supported") }

    func update(_ share: Double, _ color: Color) {
        guard share != self.share || color != self.color else { return }
        self.share = share
        self.color = color
        draw()
    }

    override func windowChanged() { draw() }

    override func layout() {
        super.layout()
        draw()
    }

    private func draw() {
        guard bounds.width > 12, share >= 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - 3
        // From the top, clockwise.
        let circle = CGMutablePath()
        circle.addArc(center: center, radius: radius, startAngle: .pi / 2, endAngle: -1.5 * .pi, clockwise: true)
        track.path = circle
        track.strokeColor = color.opacity(0.2).cg
        ring.path = circle
        ring.strokeColor = color.cg
        ring.strokeEnd = share
        ring.isHidden = share <= 0

        let inner = radius - 4.5
        ball.frame = CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)
        ball.cornerRadius = inner
        // Two balls wide for one wave, so that a shift by one is seamless.
        let wave = CGMutablePath()
        let level = inner * 2 * share
        wave.move(to: CGPoint(x: 0, y: level))
        for index in 0..<4 {
            let x = inner * CGFloat(index)
            wave.addQuadCurve(
                to: CGPoint(x: x + inner, y: level),
                control: CGPoint(x: x + inner / 2, y: level + (index.isMultiple(of: 2) ? 2.6 : -2.6))
            )
        }
        wave.addLine(to: CGPoint(x: inner * 4, y: 0))
        wave.addLine(to: .zero)
        wave.closeSubpath()
        liquid.path = wave
        liquid.fillColor = color.opacity(0.42).cg
        liquid.isHidden = share <= 0
        CATransaction.commit()
        guard window != nil, liquid.animation(forKey: "flow") == nil else { return }
        let flow = CABasicAnimation(keyPath: "transform.translation.x")
        flow.fromValue = 0
        flow.toValue = -inner * 2
        flow.duration = 3.4
        flow.repeatCount = .infinity
        liquid.add(flow.capped(at: 24), forKey: "flow")
    }
}
