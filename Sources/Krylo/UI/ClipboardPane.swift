import ImageIO
import SwiftUI

/// What was copied, as cards: a click puts one back, the pin keeps it.
struct ClipboardPane: View {
    @ObservedObject var clipboard: ClipboardStore
    @ObservedObject var privacy: PrivacyMode
    @State private var filter: Filter = .all
    @State private var query = ""

    private enum Filter: CaseIterable, Hashable {
        case all, pinned, text, picture, link, color

        var title: String {
            switch self {
            case .all: localized("All")
            case .pinned: localized("Pinned")
            case .text: localized("Text")
            case .picture: localized("Pictures")
            case .link: localized("Links")
            case .color: localized("Colors")
            }
        }

        func takes(_ item: ClipItem) -> Bool {
            switch self {
            case .all: true
            case .pinned: item.pinned
            case .text: item.kind == .text
            case .picture: item.kind == .picture || item.kind == .file
            case .link: item.kind == .link
            case .color: item.kind == .color
            }
        }
    }

    private var shown: [ClipItem] {
        clipboard.items.filter {
            filter.takes($0) && (query.isEmpty || $0.preview.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                KrField(placeholder: localized("Search"), text: $query)
                Segments(Filter.allCases, title: { $0.title }, selection: filter) { filter = $0 }
                    .fixedSize()
                PrivacySwitch(privacy: privacy, section: .clipboard)
                    .frame(width: 24)
                Button { clipboard.clear() } label: { Image(systemName: "trash") }
                    .buttonStyle(PillButtonStyle(height: 32, round: true))
                    .help(localized("Clear"))
            }
            if shown.isEmpty {
                Text(clipboard.items.isEmpty
                     ? localized("Copied text and pictures show up here") : localized("Nothing found"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Look.text2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(shown) { item in
                            ClipCard(item: item, clipboard: clipboard, privacy: privacy)
                        }
                    }
                }
            }
        }
    }
}

extension ClipItem {
    enum Kind { case text, link, color, picture, file }

    var kind: Kind {
        switch payload {
        case .text(let string):
            let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("#"), Color(hex: text) != nil { return .color }
            if text.hasPrefix("http://") || text.hasPrefix("https://"), !text.contains(" ") { return .link }
            return .text
        case .file(let url):
            let pictures = ["png", "jpg", "jpeg", "heic", "gif", "tiff", "webp"]
            return pictures.contains(url.pathExtension.lowercased()) ? .picture : .file
        }
    }
}

private struct ClipCard: View {
    let item: ClipItem
    @ObservedObject var clipboard: ClipboardStore
    @ObservedObject var privacy: PrivacyMode
    @State private var hovering = false
    @State private var copied = false
    @Environment(\.krAccent) private var accent

    private var hidden: Bool { privacy.hides(.clipboard, item.id.uuidString) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Covered, a swatch or a picture would give the value away.
            if case .file(let url) = item.payload, item.kind == .picture, !hidden {
                Thumbnail(url: url).frame(height: 29)
            }
            if hidden {
                SpoilerField(seed: UInt64(bitPattern: Int64(item.id.uuidString.hashValue)))
                    .frame(height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .padding(.trailing, 20)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if item.kind == .color {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color(hex: item.preview) ?? .clear)
                            .frame(width: 13, height: 13)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    }
                    Text(verbatim: item.preview)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white)
                        .lineLimit(item.kind == .text || item.kind == .link ? 3 : 1)
                        .truncationMode(.tail)
                }
                .padding(.trailing, item.kind == .picture ? 0 : 20)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(height: 70, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile(14, selected: hovering)
        .overlay {
            if copied {
                Label(localized("Copied"), systemImage: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Look.good)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.control))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            clipboard.copy(item)
            flash($copied)
        }
        .overlay(alignment: .topTrailing) { buttons.padding(5) }
        .onHover { hovering = $0 }
        .help(hidden ? "" : item.preview.count > 60 ? String(item.preview.prefix(600)) : "")
        .animation(Theme.contentAnimation, value: copied)
    }

    /// The pin stays; the rest comes with the pointer, over the words.
    private var buttons: some View {
        HStack(spacing: 2) {
            if hovering {
                if privacy.covers(.clipboard) {
                    RevealEye(hidden: hidden) { privacy.toggle(item.id.uuidString) }
                }
                Button { clipboard.remove(item) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 24, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(localized("Remove"))
            }
            Button { clipboard.togglePin(item) } label: {
                Image(systemName: "pin")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(item.pinned ? Look.ink : (hovering ? Color.white : Color.white.opacity(0.45)))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(item.pinned ? accent : Color.clear))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(item.pinned ? localized("Unpin") : localized("Pin"))
        }
        .background(Capsule().fill(hovering ? Look.control : Color.clear))
    }
}

/// A strip of the picture, read small and off the main thread.
private struct Thumbnail: View {
    let url: URL
    @State private var image: CGImage?

    var body: some View {
        Look.control
            .overlay {
                if let image {
                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .task(id: url) { image = await Self.read(url) }
    }

    nonisolated private static func read(_ url: URL) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 400,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
