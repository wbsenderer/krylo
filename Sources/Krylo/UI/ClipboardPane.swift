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

    var kindTitle: String {
        switch kind {
        case .text: localized("Text")
        case .link: localized("Link")
        case .color: localized("Color")
        case .picture: localized("Picture")
        case .file: localized("File")
        }
    }
}

private struct ClipCard: View {
    let item: ClipItem
    @ObservedObject var clipboard: ClipboardStore
    @ObservedObject var privacy: PrivacyMode
    @State private var hovering = false
    @State private var copied = false

    private var hidden: Bool { privacy.hides(.clipboard, item.id.uuidString) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch item.kind {
            case .color:
                // Covered, the swatch would give the value away.
                if !hidden {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(hex: item.preview) ?? .clear)
                        .frame(height: 30)
                }
            case .picture:
                if case .file(let url) = item.payload, !hidden { Thumbnail(url: url).frame(height: 30) }
            default:
                EmptyView()
            }
            if hidden {
                SpoilerField(seed: UInt64(bitPattern: Int64(item.id.uuidString.hashValue)))
                    .frame(height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Text(verbatim: item.preview)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .lineLimit(item.kind == .color || item.kind == .picture ? 1 : 3)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Text(verbatim: copied ? localized("Copied") : item.kindTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(copied ? Look.good : Look.text2)
                Spacer(minLength: 0)
                if hovering {
                    if privacy.covers(.clipboard) {
                        RevealEye(hidden: hidden) { privacy.toggle(item.id.uuidString) }
                    }
                    Button { clipboard.remove(item) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Look.text2)
                            .frame(width: 20, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button { clipboard.togglePin(item) } label: { Image(systemName: "pin") }
                    .buttonStyle(PillButtonStyle(prominent: item.pinned, height: 26, round: true))
                    .help(item.pinned ? localized("Unpin") : localized("Pin"))
            }
        }
        .padding(11)
        .frame(height: 108, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile(15, selected: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            clipboard.copy(item)
            flash($copied)
        }
        .animation(Theme.contentAnimation, value: copied)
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
