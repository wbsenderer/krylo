import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// What fills the open panel behind its content.
///
/// Stored in `config.json` by raw value, like the tab switches, so the file
/// stays readable and a style added later does not break an older file: an
/// unknown value simply falls back to `.black`.
enum PanelBackgroundStyle: String, CaseIterable, Identifiable {
    /// The original look: nothing but black.
    case black
    /// Two colours taken from the cover of whatever is playing.
    case artwork
    case aurora
    case ocean
    case sunset
    case forest
    case graphite
    case lilac
    case ember
    /// A picture of the user's own.
    case photo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: localized("Black")
        case .artwork: localized("From Album Cover")
        case .aurora: localized("Aurora")
        case .ocean: localized("Ocean")
        case .sunset: localized("Sunset")
        case .forest: localized("Forest")
        case .graphite: localized("Graphite")
        case .lilac: localized("Lilac")
        case .ember: localized("Ember")
        case .photo: localized("Your Photo")
        }
    }

    /// Fixed colours of a preset. Dark on purpose: everything in the panel is
    /// white text and white icons, and they have to stay readable on top.
    /// `nil` for the two styles whose colours are not fixed.
    var presetColors: [Color]? {
        switch self {
        case .black, .artwork, .photo: nil
        case .aurora: [Color(red: 0.24, green: 0.13, blue: 0.42), Color(red: 0.05, green: 0.27, blue: 0.33)]
        case .ocean: [Color(red: 0.04, green: 0.16, blue: 0.36), Color(red: 0.02, green: 0.30, blue: 0.40)]
        case .sunset: [Color(red: 0.42, green: 0.13, blue: 0.18), Color(red: 0.40, green: 0.22, blue: 0.08)]
        case .forest: [Color(red: 0.05, green: 0.25, blue: 0.16), Color(red: 0.16, green: 0.26, blue: 0.08)]
        case .graphite: [Color(white: 0.20), Color(white: 0.09)]
        case .lilac: [Color(red: 0.36, green: 0.22, blue: 0.47), Color(red: 0.50, green: 0.20, blue: 0.34)]
        case .ember: [Color(red: 0.30, green: 0.07, blue: 0.07), Color(red: 0.58, green: 0.20, blue: 0.09)]
        }
    }

    /// Used by `.artwork` while nothing with a cover has played yet.
    static let artworkFallback: [Color] = PanelBackgroundStyle.aurora.presetColors ?? []
}

/// The coloured layer laid over the black panel.
///
/// The top strip stays black, as tall as the notch: that is the part that
/// grows out of the physical cutout, and any colour there would show exactly
/// where the hole ends and the panel begins. The colour fades in below it.
struct PanelBackgroundView: View {
    @ObservedObject var media: MediaController
    @ObservedObject private var config = ConfigStore.shared
    /// Height of the strip that must stay black, in points.
    let blackStrip: CGFloat

    /// Colours of the last cover seen. Kept when the music stops, so the panel
    /// does not flip back to a preset every time a track ends.
    @State private var artworkColors: [Color]?

    private var style: PanelBackgroundStyle {
        PanelBackgroundStyle(rawValue: config.panelBackground) ?? .black
    }

    private var colors: [Color]? {
        switch style {
        case .black, .photo: nil
        case .artwork: artworkColors ?? PanelBackgroundStyle.artworkFallback
        default: style.presetColors
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if style == .photo, let photo = BackgroundPhoto.shared.image {
                    Image(nsImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        // Grown a little, so the blur does not fade the edges.
                        .scaleEffect(1 + config.backgroundBlur / 120)
                        .blur(radius: config.backgroundBlur, opaque: true)
                        .clipped()
                } else if let colors, colors.count >= 2 {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if style != .black {
                    Color.black.opacity(config.backgroundDim)
                }
            }
            .mask(fade(height: proxy.size.height))
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.6), value: colors)
        .onAppear {
            if let image = media.artwork, let picked = ArtworkPalette.colors(from: image) {
                artworkColors = picked
            }
        }
        .onChange(of: media.artwork) { _, image in
            guard let image, let picked = ArtworkPalette.colors(from: image) else { return }
            artworkColors = picked
        }
    }

    /// Transparent over the notch strip, opaque a little below it.
    private func fade(height: CGFloat) -> LinearGradient {
        guard height > 0 else { return LinearGradient(colors: [.black], startPoint: .top, endPoint: .bottom) }
        let start = min(1, blackStrip / height)
        let end = min(1, (blackStrip + 56) / height)
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .clear, location: start),
                .init(color: .black, location: end),
                .init(color: .black, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The user's own background picture, copied into Krylo's folder so that the
/// original may be moved or deleted.
@MainActor
final class BackgroundPhoto {
    static let shared = BackgroundPhoto()
    private static let file = Support.file("background.jpg")

    private(set) lazy var image: NSImage? = NSImage(contentsOf: Self.file)

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        // Shrunk to what the panel can show: a photo straight off a phone
        // would sit in memory at fifty megabytes.
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
        ] as CFDictionary
        guard let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return }
        let bitmap = NSBitmapImageRep(cgImage: small)
        guard let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { return }
        try? data.write(to: Self.file, options: .atomic)
        image = NSImage(cgImage: small, size: NSSize(width: small.width, height: small.height))
        let config = ConfigStore.shared
        config.panelBackground = PanelBackgroundStyle.photo.rawValue
        if config.tileOpacity > 0.95 { config.tileOpacity = 0.72 }
    }
}

/// Picks two colours out of an album cover.
///
/// The cover is shrunk to a handful of pixels — the scaler does the averaging
/// — and out of those the most vivid one is taken first, then the one that
/// differs from it most in hue. Both are then pulled down to a brightness the
/// white text can stand on. A grey cover gives a grey gradient, which is what
/// it should give.
enum ArtworkPalette {
    private static let side = 6

    /// One bright colour of the cover, for something small drawn on black:
    /// the most vivid sample, lifted to near-full brightness. White for a grey
    /// cover, where any hue would be invented.
    @MainActor
    static func accent(from image: NSImage) -> Color? {
        guard let samples = sampled(from: image) else { return nil }
        let best = samples.max { $0.s * $0.b < $1.s * $1.b }!
        guard best.s > 0.15 else { return .white }
        return Color(hue: Double(best.h), saturation: Double(min(max(best.s, 0.45), 0.75)), brightness: 0.98)
    }

    @MainActor
    static func colors(from image: NSImage) -> [Color]? {
        guard let samples = sampled(from: image) else { return nil }
        return pick(from: samples)
    }

    @MainActor
    private static func sampled(from image: NSImage) -> [(h: CGFloat, s: CGFloat, b: CGFloat)]? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: side,
                  height: side,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }

        let rowBytes = context.bytesPerRow
        let bytes = data.bindMemory(to: UInt8.self, capacity: rowBytes * side)
        var samples: [(h: CGFloat, s: CGFloat, b: CGFloat)] = []
        for y in 0..<side {
            for x in 0..<side {
                let i = y * rowBytes + x * 4
                let alpha = CGFloat(bytes[i + 3]) / 255
                guard alpha > 0.5 else { continue }
                let color = NSColor(
                    srgbRed: CGFloat(bytes[i]) / 255 / alpha,
                    green: CGFloat(bytes[i + 1]) / 255 / alpha,
                    blue: CGFloat(bytes[i + 2]) / 255 / alpha,
                    alpha: 1
                )
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
                samples.append((h, s, b))
            }
        }
        return samples.isEmpty ? nil : samples
    }

    private static func pick(from samples: [(h: CGFloat, s: CGFloat, b: CGFloat)]) -> [Color] {
        // Most vivid: saturated and not near-black.
        let first = samples.max { $0.s * $0.b < $1.s * $1.b }!
        // Furthest in hue from the first, weighted by how much colour it has.
        let second = samples.max {
            hueDistance($0.h, first.h) * $0.s < hueDistance($1.h, first.h) * $1.s
        }!

        let pickedSecond: (h: CGFloat, s: CGFloat, b: CGFloat) =
            hueDistance(second.h, first.h) * second.s > 0.04
                ? second
                : (h: first.h, s: first.s, b: first.b * 0.55)

        return [toned(first, brightness: 0.42), toned(pickedSecond, brightness: 0.26)]
    }

    private static func hueDistance(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        let d = abs(a - b)
        return min(d, 1 - d)
    }

    /// Caps brightness and saturation so white text stays readable on top.
    private static func toned(_ c: (h: CGFloat, s: CGFloat, b: CGFloat), brightness cap: CGFloat) -> Color {
        Color(
            hue: Double(c.h),
            saturation: Double(min(c.s, 0.8)),
            brightness: Double(min(max(c.b, 0.16), cap))
        )
    }
}
