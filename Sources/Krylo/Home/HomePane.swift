import SwiftUI

/// The first page: a grid of tiles put together by the user. Arranging
/// happens in place — drag a tile onto another, press its corner to resize.
struct HomePane: View {
    @ObservedObject var vm: NotchViewModel
    /// Goes to a tab the way the dock does, keyboard included.
    let open: (NotchViewModel.Tab) -> Void
    @ObservedObject private var config = ConfigStore.shared
    @State private var target: HomeTile?
    @Environment(\.krAccent) private var accent

    private var editing: Bool { vm.isEditingHome }

    var body: some View {
        VStack(spacing: 10) {
            let tiles = vm.homeTiles
            if tiles.isEmpty {
                Text(localized("No tiles yet. Press the grid button below to add some."))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Look.text2)
                    .frame(maxWidth: .infinity)
                    .frame(height: HomeGrid.rowHeight)
                    .tile()
            } else {
                // Scrolls once there are more rows than the panel may be tall.
                ScrollView(showsIndicators: false) {
                    HomeGridLayout(spans: vm.homeSpans) {
                        ForEach(tiles) { tile in
                            cell(tile)
                        }
                    }
                    .frame(height: HomeGrid.height(rows: HomeGrid.pack(vm.homeSpans).rows))
                    .animation(Theme.openAnimation, value: tiles)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if editing { shelfOfTiles }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { ActionNote(actions: vm.actions) }
    }

    @ViewBuilder
    private func cell(_ tile: HomeTile) -> some View {
        let span = vm.span(of: tile)
        let face = HomeTileFace(tile: tile, span: span, vm: vm, open: open)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tile()
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        if editing {
            face
                .allowsHitTesting(false)
                .overlay { handles(tile) }
        } else {
            face
        }
    }

    private func handles(_ tile: HomeTile) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.black.opacity(0.35))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        target == tile ? accent : Color.white.opacity(0.28),
                        style: StrokeStyle(lineWidth: target == tile ? 2 : 1, dash: target == tile ? [] : [5, 4])
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .draggable(tile.rawValue) {
                Label(tile.title, systemImage: tile.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Look.control))
            }
            .dropDestination(for: String.self) { items, _ in
                target = nil
                guard let raw = items.first, let moved = HomeTile(rawValue: raw) else { return false }
                withAnimation(Theme.openAnimation) { vm.moveHomeTile(moved, to: tile) }
                return true
            } isTargeted: { over in
                if over { target = tile } else if target == tile { target = nil }
            }
            .overlay(alignment: .topTrailing) {
                corner("xmark", help: localized("Remove")) {
                    withAnimation(Theme.openAnimation) { vm.setOnHome(tile, false) }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if tile.spans.count > 1 {
                    corner("arrow.up.left.and.arrow.down.right", help: localized("Change Size")) {
                        withAnimation(Theme.openAnimation) { vm.cycleSize(tile) }
                    }
                }
            }
    }

    private func corner(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Look.ink)
                .frame(width: 19, height: 19)
                .background(Circle().fill(Color.white))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(5)
        .help(help)
    }

    /// Everything that is not on the page, one press away from it.
    private var shelfOfTiles: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(HomeTile.allCases.filter { !vm.isOnHome($0) }) { tile in
                        Button {
                            withAnimation(Theme.openAnimation) { vm.setOnHome(tile, true) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                                Text(verbatim: tile.title)
                            }
                        }
                        .buttonStyle(PillButtonStyle(height: 28))
                    }
                }
            }
            Button(localized("Done")) {
                withAnimation(Theme.openAnimation) { vm.isEditingHome = false }
            }
            .buttonStyle(PillButtonStyle(prominent: true, height: 28))
        }
        .frame(height: 32)
    }
}

/// A word about what a quick action just did.
private struct ActionNote: View {
    @ObservedObject var actions: QuickActions

    var body: some View {
        ZStack {
            if let note = actions.note {
                Text(verbatim: note)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(Look.control))
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
        .animation(Theme.contentAnimation, value: actions.note)
        .allowsHitTesting(false)
    }
}

/// Picks the face of a tile.
private struct HomeTileFace: View {
    let tile: HomeTile
    let span: HomeTile.Span
    let vm: NotchViewModel
    let open: (NotchViewModel.Tab) -> Void

    var body: some View {
        switch tile {
        case .music: MusicTile(media: vm.media, open: { open(.media) })
        case .focus: FocusTile(timers: vm.timers, compact: span.rows == 1)
        case .volume: VolumeTile(sound: vm.sound)
        case .brightness: BrightnessTile(sound: vm.sound)
        case .meeting: MeetingTile(calendar: vm.calendar, privacy: vm.privacy, open: { open(.calendar) })
        case .weather: WeatherTile(weather: vm.weather, tall: span.rows > 1, vm: vm)
        case .actions: ActionsTile(actions: vm.actions, sound: vm.sound, vm: vm)
        case .apps: AppsTile()
        case .power: PowerTile(power: vm.power, open: { open(.power) })
        case .cpu, .memory, .battery: LoadTile(tile: tile, monitor: vm.system)
        case .countdown: CountdownTile(countdowns: vm.countdowns, open: { open(.countdown) })
        case .tasks: TasksTile(tasks: vm.tasks, open: { open(.tasks) })
        case .note: NoteTile(notes: vm.notes, privacy: vm.privacy, open: { open(.notes) })
        case .finance: FinanceTile(finance: vm.finance, tall: span.rows > 1, open: { open(.currency) })
        case .mirror: MirrorView()
        }
    }
}
