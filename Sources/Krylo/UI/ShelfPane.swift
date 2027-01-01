import SwiftUI

struct ShelfPane: View {
    @ObservedObject var shelf: ShelfStore
    @ObservedObject var tray: TrayFlow
    var isTargeted: Bool
    /// Which of the three targets the dragged file is over.
    var dropZone: Int?
    @Environment(\.krAccent) private var accent

    /// Which card the pointer is over — decided by the pane, not by the cards.
    ///
    /// Per-card `onHover` breaks on the shelf's most repetitive gesture:
    /// deleting cards one after another. Hover events are made of mouse
    /// movement, and when a deleted card's neighbour slides under a pointer
    /// that has not moved, there are no events — the neighbour never learns it
    /// is hovered, its ✕ never appears, and the click meant to delete it
    /// selects it instead, until a stray wiggle of the mouse fixes everything.
    /// So the pane tracks the pointer and every card's frame itself, and
    /// re-decides on either change: the pointer moving, or the cards moving
    /// under it. Scrolling the strip is the same case and heals the same way.
    @State private var hoveredID: UUID?
    @State private var hoverPoint: CGPoint?
    @State private var frames: [UUID: CGRect] = [:]

    var body: some View {
        Group {
            if isTargeted {
                targets
            } else {
                switch tray.step {
                case .list: cards
                case .choose(let urls): choice(urls)
                case .formats(let url): formats(url)
                case .working(let text): working(text)
                case .failed(let text): failure(text)
                }
            }
        }
        .animation(Theme.contentAnimation, value: isTargeted)
        .animation(Theme.contentAnimation, value: tray.step)
    }

    // MARK: - Targets

    /// Three halves of a panel: where the file is let go decides what happens.
    private var targets: some View {
        HStack(spacing: 10) {
            target(0, "tray", localized("Into the Tray"), localized("Keep at hand"))
            target(1, "dot.radiowaves.left.and.right", "AirDrop", localized("Send to a device nearby"))
            target(2, "arrow.triangle.2.circlepath", localized("Convert"), localized("Change the format"))
        }
    }

    private func target(_ index: Int, _ symbol: String, _ title: String, _ note: String) -> some View {
        let on = (dropZone ?? 0) == index
        return VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28, weight: .medium))
            Text(verbatim: title).font(.system(size: 14.5, weight: .semibold))
            Text(verbatim: note).font(.system(size: 12.5)).opacity(0.65)
        }
        .foregroundStyle(on ? Look.ink : Color.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(on ? accent : Look.control)
        )
        .scaleEffect(on ? 1 : 0.97)
        .animation(Theme.openAnimation, value: on)
    }

    // MARK: - Steps

    private func choice(_ urls: [URL]) -> some View {
        step(title: urls.count == 1 ? urls[0].lastPathComponent : localized("Files: %d", urls.count)) {
            HStack(spacing: 10) {
                big("tray", localized("Into the Tray")) { tray.keep(urls) }
                big("dot.radiowaves.left.and.right", "AirDrop") { tray.airDrop(urls) }
                if urls.count == 1 {
                    big("arrow.triangle.2.circlepath", localized("Convert")) { tray.askFormat(urls[0]) }
                }
            }
        }
    }

    private func formats(_ url: URL) -> some View {
        step(title: localized("%@ into…", url.lastPathComponent)) {
            HStack(spacing: 10) {
                ForEach(Converter.formats(for: url)) { format in
                    big(format.symbol, format.title) { tray.convert(url, to: format) }
                }
            }
        }
    }

    private func step<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(verbatim: title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Button(localized("Back")) { tray.back() }
                    .buttonStyle(PillButtonStyle(height: 28))
            }
            content()
        }
    }

    private func big(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium))
                Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tile(18, selected: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func working(_ text: String) -> some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text(verbatim: text).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Look.text2)
            Button(localized("Cancel")) { tray.back() }.buttonStyle(PillButtonStyle(height: 28))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failure(_ text: String) -> some View {
        VStack(spacing: 12) {
            Text(verbatim: text)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Button(localized("Back")) { tray.back() }.buttonStyle(PillButtonStyle(height: 28))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Cards

    /// What the buttons under the cards act on: the marked ones, or all.
    private var chosen: [URL] {
        let marked = shelf.items.filter { shelf.isSelected($0) }
        return (marked.isEmpty ? shelf.items : marked).map(\.url)
    }

    private var cards: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                Text(localized("Shelf"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
                if !shelf.selection.isEmpty {
                    Button(localized("Selected: %d", shelf.selection.count)) { tray.choose(chosen) }
                        .buttonStyle(PillButtonStyle(height: 34))
                    Button { shelf.clearSelection() } label: { Image(systemName: "xmark") }
                        .buttonStyle(PillButtonStyle(height: 34, round: true))
                        .help(localized("Deselect"))
                }
                Button { tray.downloadFromClipboard() } label: { Image(systemName: "link") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("Download a Copied Link"))
                Button { shelf.clear() } label: { Image(systemName: "trash") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .disabled(shelf.items.isEmpty)
                    .help(localized("Clear"))
                Button { tray.pick() } label: { Image(systemName: "plus") }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 34, round: true))
                    .help(localized("Add Files"))
            }
            if shelf.items.isEmpty {
                dropHint
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in
                            ShelfCard(item: item, shelf: shelf, isHovered: hoveredID == item.id) {
                                tray.choose([item.url])
                            }
                                .background(
                                    GeometryReader { geo in
                                        Color.clear.preference(
                                            key: CardFramesKey.self,
                                            value: [item.id: geo.frame(in: .named("shelf"))]
                                        )
                                    }
                                )
                        }
                    }
                    .padding(.horizontal, 2)
                    .frame(maxHeight: .infinity)
                }
                .coordinateSpace(name: "shelf")
                .onContinuousHover(coordinateSpace: .named("shelf")) { phase in
                    switch phase {
                    case .active(let point):
                        hoverPoint = point
                        rehit()
                    case .ended:
                        hoverPoint = nil
                        hoveredID = nil
                    }
                }
                .onPreferenceChange(CardFramesKey.self) { new in
                    frames = new
                    rehit()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(localized("Press a file to send it or change its format; ⌘-click picks several. Drag one out to use it."))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, 2)
    }

    /// The one decision both signals feed: which frame holds the last known
    /// pointer position.
    private func rehit() {
        guard let hoverPoint else { return }
        hoveredID = frames.first(where: { $0.value.contains(hoverPoint) })?.key
    }

    private var dropHint: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            .overlay(
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 22, weight: .regular))
                    Text(localized("Drag files to the notch")).font(.system(size: 13.5, weight: .medium))
                }
                .foregroundStyle(Look.text2)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

}

private struct CardFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct ShelfCard: View {
    let item: ShelfItem
    @ObservedObject var shelf: ShelfStore
    /// Handed down from the pane, which is the one place that can know it
    /// correctly when cards move under a stationary pointer.
    let isHovered: Bool
    /// A plain press: what to do with this file.
    let press: () -> Void

    private var isSelected: Bool { shelf.isSelected(item) }

    var body: some View {
        VStack(spacing: 6) {
            // Fit, not fill: a screenshot is landscape and a file icon is
            // square, and forcing either into the other's box is what squashed
            // the wide ones. The box is wide enough for a 16:10 frame, so a
            // square icon simply centres in it.
            Image(nsImage: item.icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 84, height: 54)
            Text(item.name)
                .font(.system(size: 11.5))
                .foregroundStyle(Look.text2)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30, alignment: .top)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(width: 128, height: 108)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isSelected || isHovered ? Look.control : Look.tile)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(isSelected ? 0.55 : 0), lineWidth: 1.5)
                .allowsHitTesting(false)
        )
        // Owns clicks and drags: a group drag needs one dragging item per file,
        // which SwiftUI's onDrag cannot express. It must stay *below* the close
        // button, otherwise it swallows every click aimed at it.
        .overlay(
            ShelfDragSource(
                urls: { shelf.dragURLs(startingAt: item) },
                onClick: { modifiers in
                    if modifiers.contains(.command) || modifiers.contains(.shift) {
                        shelf.select(item, modifiers: modifiers)
                    } else {
                        press()
                    }
                },
                onDoubleClick: { shelf.open(item) }
            )
        )
        .overlay(alignment: .topLeading) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isHovered {
                Button { shelf.remove(item) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.75))
                }
                .buttonStyle(.plain)
                .padding(4)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu {
            Button("Copy") { shelf.copy(item) }
            Button("Open") { shelf.open(item) }
            Button("Show in Finder") { shelf.reveal(item) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(item) }
        }
        .animation(Theme.contentAnimation, value: isHovered)
        .animation(Theme.contentAnimation, value: isSelected)
    }
}
