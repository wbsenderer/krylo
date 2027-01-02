import SwiftUI

struct NotchContentView: View {
    @ObservedObject var vm: NotchViewModel
    /// This screen's share of the panel. Everything the pointer decides is
    /// here; everything shown is in `vm`, the same on every display.
    @ObservedObject var panel: PanelState
    /// Shape, accent and background are drawn straight from the settings.
    @ObservedObject private var config = ConfigStore.shared
    /// Bright colour of the current cover, for "accent from the cover".
    @State private var coverAccent: Color?

    private var accent: Color {
        if config.accentFromCover, let coverAccent { return coverAccent }
        return Color(hex: config.accent) ?? Look.defaultAccent
    }

    private var isOpen: Bool { panel.isActive }
    private var size: CGSize { panel.bodySize }
    private var topRadius: CGFloat { isOpen ? Theme.openTopRadius : Theme.collapsedTopRadius }

    /// Whether the shape is painted at all.
    ///
    /// Folded over a real notch there is nothing to paint: the notch is a hole,
    /// and a hole is already black. The filled shape on top of it is invisible
    /// — but only for as long as what is behind it stays black, and that is not
    /// something the panel gets to assume. The window is `.stationary` and
    /// joins every space, so it stands still while the desktop moves: in
    /// Mission Control and mid-swipe between spaces the desktop shrinks away
    /// and the "notch" is left hanging in the air as a black rectangle over the
    /// Spaces bar. It reads as a second, squarer notch, which is exactly what
    /// it is — a picture of a hole with no hole behind it.
    ///
    /// A drawn notch is the opposite case: there the shape *is* the notch, and
    /// it has to be visible wherever the panel stands. So the rule is narrow —
    /// only the display that has a real cutout, and only while the panel has
    /// nothing of its own to show.
    ///
    /// "Nothing of its own" is asked of the body rather than of `isOpen`, and
    /// the difference is not stylistic. On a hole the body is the notch exactly
    /// when there is nothing to show — folded, `bodySize` is `collapsedSize`,
    /// and on a hole that is the notch itself —
    /// so any future state that grows the folded strip paints itself without
    /// anyone remembering to come back here. Keyed on `isOpen`, the next such
    /// state would draw its text onto a transparent background: white letters
    /// standing on the desktop with nothing behind them.
    private var paintsShape: Bool {
        !panel.geometry.isPhysical || size != panel.geometry.notchSize
    }

    var body: some View {
        VStack(spacing: NotchGeometry.dockGap) {
            plate
            if isOpen {
                Dock(vm: vm, panel: panel)
                    .frame(maxWidth: panel.openFootprint.width)
                    .transition(.opacity.combined(with: .offset(y: -18)))
            }
        }
        .padding(.top, panel.topInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.krAccent, accent)
        .environment(\.tileOpacity, config.tileOpacity)
        .tint(accent)
        .animation(Theme.openAnimation, value: isOpen)
        .animation(Theme.openAnimation, value: size)
        .animation(Theme.paneAnimation, value: vm.tab)
        .onAppear { readCover(vm.media.artwork) }
        .onChange(of: vm.media.artwork) { _, image in readCover(image) }
    }

    private func readCover(_ image: NSImage?) {
        guard let image, let color = ArtworkPalette.accent(from: image) else { return }
        coverAccent = color
    }

    /// A floating island has no shoulders, and round corners all the way.
    private var isFloating: Bool { panel.topInset > 0 }

    private var outline: AnyShape {
        if isFloating {
            return AnyShape(RoundedRectangle(
                cornerRadius: isOpen ? Theme.openBottomRadius + 4 : size.height / 2, style: .continuous
            ))
        }
        return AnyShape(NotchShape(
            topRadius: topRadius,
            bottomRadius: isOpen ? Theme.openBottomRadius : Theme.collapsedBottomRadius
        ))
    }

    private var outlineWidth: CGFloat { isFloating ? size.width : size.width + 2 * topRadius }

    private var plate: some View {
        // The shape is wider than the body by `topRadius` on each side: that
        // slack is where the concave shoulders live, so it must not be clipped.
        ZStack(alignment: .top) {
            outline
                .fill(paintsShape ? Color.black : Color.clear)
                .overlay {
                    // Only open: folded, the panel is the notch and stays black.
                    if isOpen && paintsShape {
                        PanelBackgroundView(
                            media: vm.media,
                            blackStrip: isFloating ? 0 : panel.geometry.collapsedSize.height
                        )
                        .clipShape(outline)
                        .transition(.opacity)
                    }
                }
                .frame(width: outlineWidth, height: size.height)
                .shadow(color: .black.opacity(isOpen ? 0.5 : 0), radius: 18, y: 8)

            // Over a real cutout, or over a drawn notch kept at full height
            // (Settings → Displays): the default drawn notch on another
            // display is a thin strip, with no room for a cover in it.
            if panel.geometry.isPhysical || panel.geometry.drawsFullSize {
                LiveActivityView(
                    vm: vm,
                    media: vm.media,
                    timers: vm.timers,
                    power: vm.power,
                    events: vm.events,
                    agent: vm.agent,
                    chats: vm.chats,
                    countdowns: vm.countdowns,
                    isOpen: isOpen,
                    notchSize: panel.geometry.collapsedSize
                )
            }

            VStack(spacing: 0) {
                header
                if isOpen {
                    content
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
        }
        .frame(width: outlineWidth, height: size.height, alignment: .top)
    }

    // MARK: - Header
    //
    // On either side of the notch nothing of the content can stand, which makes
    // it the place for what is the same on every tab: the buttons of the panel
    // itself, in its right corner.

    private var header: some View {
        HStack {
            Spacer(minLength: 0)
            if isOpen {
                PanelButtons(vm: vm, panel: panel)
                    .transition(.opacity)
            }
        }
        .padding(.trailing, 14)
        .frame(height: isOpen ? panel.geometry.headerHeight : panel.geometry.notchSize.height)
    }

    // MARK: - Body

    private var content: some View {
        panes
            .padding(.horizontal, 18)
            .padding(.top, 2)
            // The body's height is measured from this same number, so the two
            // cannot drift apart into content that does not fit.
            .padding(.bottom, NotchGeometry.bodyBottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var panes: some View {
        // Content is replaced in place — no travel. The rail is vertical and
        // the panes are unrelated, so a direction would only be decoration.
        ZStack {
            pane
                .id(vm.tab)
                .transition(.asymmetric(
                    insertion: .opacity
                        .combined(with: .scale(scale: 0.97))
                        .animation(Theme.paneIn),
                    removal: .opacity
                        .combined(with: .scale(scale: 1.02))
                        .animation(Theme.paneOut)
                ))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    @ViewBuilder
    private var pane: some View {
        switch vm.tab {
        case .home:
            HomePane(vm: vm, open: { panel.select($0) })
        case .media:
            MediaPane(media: vm.media, lyrics: vm.lyrics, sound: vm.sound, openStage: { vm.stage.show() })
        case .calendar:
            CalendarPane(calendar: vm.calendar, privacy: vm.privacy, wantsKeyboard: $panel.wantsKeyboard)
        case .tasks:
            TasksPane(tasks: vm.tasks)
        case .countdown:
            CountdownPane(countdowns: vm.countdowns)
        case .currency:
            FinancePane(finance: vm.finance, currencies: vm.currencies, wantsKeyboard: $panel.wantsKeyboard)
        case .shelf:
            ShelfPane(shelf: vm.shelf, tray: vm.tray, isTargeted: panel.isDropTargeted, dropZone: panel.dropZone)
        case .clipboard:
            ClipboardPane(clipboard: vm.clipboard, privacy: vm.privacy)
        case .snippets:
            SnippetsPane(snippets: vm.snippets, privacy: vm.privacy, wantsKeyboard: $panel.wantsKeyboard)
        case .notes:
            NotesPane(notes: vm.notes, privacy: vm.privacy, wantsKeyboard: $panel.wantsKeyboard)
        case .mail:
            MailPane(mail: vm.mail, privacy: vm.privacy)
        case .power:
            PowerPane(power: vm.power, calendar: vm.calendar)
        case .translate:
            TranslatePane(translator: vm.translator, wantsKeyboard: $panel.wantsKeyboard)
        case .teleprompter:
            TeleprompterPane(prompter: vm.teleprompter, wantsKeyboard: $panel.wantsKeyboard)
        case .typewriter:
            TypewriterPane(store: vm.typewriter, notes: vm.notes, openFull: { vm.showTypewriterFullScreen() })
        case .tools:
            ToolsPane(vm: vm)
        case .activity:
            ActivityPane(vm: vm)
        case .agent:
            AgentPane(agent: vm.agent, chats: vm.chats)
        }
    }
}

/// Tab switcher: a strip of icons under the panel, the chosen one named.
/// A press picks; an icon dragged sideways takes another place, the rest
/// making room for it.
private struct Dock: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var panel: PanelState
    @Environment(\.krAccent) private var accent

    @State private var hovered: NotchViewModel.Tab?
    @State private var pressed: NotchViewModel.Tab?
    @State private var drag: Drag?
    /// The named icon is wider than the rest, by how much only it knows.
    @State private var widths: [NotchViewModel.Tab: CGFloat] = [:]

    private struct Drag {
        let tab: NotchViewModel.Tab
        var shift: CGFloat
        /// Where it would land if let go now.
        var target: Int
    }

    private static let gap: CGFloat = 1
    /// Less than this is a press with an unsteady hand.
    private static let slack: CGFloat = 6

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(vm.dockTabs) { tab in
                icon(tab)
            }
        }
        .padding(.horizontal, 5)
        .frame(height: NotchGeometry.dockHeight)
        .background(Capsule().fill(Color.black))
        // An outline answers the pointer over everything it encloses, and the
        // icons under it would go deaf.
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .animation(Theme.openAnimation, value: vm.tab)
        .onDisappear { panel.isArranging = false }
    }

    private func icon(_ tab: NotchViewModel.Tab) -> some View {
        let on = vm.tab == tab
        let lifted = drag?.tab == tab
        return HStack(spacing: 6) {
            Image(systemName: tab.symbol)
                .font(.system(size: 13.5, weight: .medium))
            if on {
                Text(tab.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(on ? accent : (hovered == tab || lifted ? Color.white : Color.white.opacity(0.55)))
        .padding(.horizontal, on ? 13 : 0)
        .frame(minWidth: 34)
        .frame(height: 32)
        .background(Capsule().fill(background(on: on, lifted: lifted, hovered: hovered == tab)))
        .overlay(alignment: .topTrailing) {
            if tab == .agent, vm.agent.request != nil || vm.chats.waiting > 0, !on {
                Circle().fill(accent).frame(width: 7, height: 7).offset(x: -4, y: 4)
            }
        }
        .contentShape(Capsule())
        .opacity(pressed == tab && !lifted ? 0.6 : 1)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[tab] = $0 }
        .scaleEffect(lifted ? 1.12 : 1)
        .offset(x: shift(of: tab))
        .zIndex(lifted ? 1 : 0)
        .animation(lifted ? nil : .spring(response: 0.28, dampingFraction: 0.8), value: drag?.target)
        .gesture(
            // One gesture for both: a button would take the release at the end
            // of a drag for a press, since the icon travels under the pointer.
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { follow(tab, $0.translation.width) }
                .onEnded { _ in letGo(of: tab) }
        )
        .help(tab.title)
        .accessibilityElement()
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { panel.select(tab) }
        .onHover { inside in
            if inside {
                hovered = tab
            } else if hovered == tab {
                hovered = nil
            }
        }
    }

    private func background(on: Bool, lifted: Bool, hovered: Bool) -> Color {
        if lifted { return Look.control }
        if on { return accent.opacity(0.2) }
        return hovered ? Color.white.opacity(0.1) : .clear
    }

    // MARK: - Rearranging

    private func width(_ tab: NotchViewModel.Tab) -> CGFloat { (widths[tab] ?? 34) + Self.gap }

    private func follow(_ tab: NotchViewModel.Tab, _ shift: CGFloat) {
        guard drag != nil || abs(shift) > Self.slack else {
            pressed = tab
            return
        }
        panel.isArranging = true
        let tabs = vm.dockTabs
        guard let from = tabs.firstIndex(of: tab) else { return }
        // Past the middle of a neighbour is that neighbour's place.
        var target = from, left = shift
        while left > 0, target + 1 < tabs.count, left > width(tabs[target + 1]) / 2 {
            target += 1
            left -= width(tabs[target])
        }
        while left < 0, target > 0, -left > width(tabs[target - 1]) / 2 {
            target -= 1
            left += width(tabs[target])
        }
        drag = Drag(tab: tab, shift: shift, target: target)
    }

    /// How far an icon stands from its own place while one is being carried.
    private func shift(of tab: NotchViewModel.Tab) -> CGFloat {
        guard let drag else { return 0 }
        if drag.tab == tab { return drag.shift }
        let tabs = vm.dockTabs
        guard let from = tabs.firstIndex(of: drag.tab), let index = tabs.firstIndex(of: tab) else { return 0 }
        if index > from, index <= drag.target { return -width(drag.tab) }
        if index < from, index >= drag.target { return width(drag.tab) }
        return 0
    }

    private func letGo(of tab: NotchViewModel.Tab) {
        pressed = nil
        guard let landed = drag else {
            panel.select(tab)
            return
        }
        let tabs = vm.dockTabs
        // The order changes and the offsets go in one unanimated step: every
        // icon already stands where the new order puts it.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            drag = nil
            if let from = tabs.firstIndex(of: tab), from != landed.target {
                let next = landed.target > from ? landed.target + 1 : landed.target
                vm.moveTab(tab, before: next < tabs.count ? tabs[next] : nil)
            }
        }
        panel.isArranging = false
    }
}

/// The buttons of the panel itself, in its top right corner: arrange the
/// tiles, cover the contents, settings, keep open, fold.
private struct PanelButtons: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var panel: PanelState

    var body: some View {
        HStack(spacing: 1) {
            if vm.tab == .home {
                PanelButton(symbol: "square.grid.2x2", on: vm.isEditingHome, help: localized("Arrange Tiles")) {
                    withAnimation(Theme.openAnimation) { vm.isEditingHome.toggle() }
                }
            }
            PrivacyEye(privacy: vm.privacy)
            PanelButton(symbol: "gearshape", on: vm.isShowingSettings, help: localized("Settings")) {
                SettingsWindow.shared.toggle(vm: vm)
            }
            PanelButton(symbol: panel.isKept ? "pin.fill" : "pin", on: panel.isKept, help: localized("Keep Open")) {
                panel.isKept.toggle()
            }
            PanelButton(symbol: "chevron.up", on: false, help: localized("Fold")) { vm.fold() }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

private struct PanelButton: View {
    let symbol: String
    let on: Bool
    let help: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.krAccent) private var accent

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(on ? accent : Color.white.opacity(hovering ? 1 : 0.6))
                .frame(width: 26, height: 24)
                .background(Capsule().fill(Color.white.opacity(hovering ? 0.14 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// Covers every section that can be covered, or uncovers them — the switch
/// for a screen about to be shared.
private struct PrivacyEye: View {
    @ObservedObject var privacy: PrivacyMode

    var body: some View {
        PanelButton(
            symbol: privacy.coversAll ? "eye.slash" : "eye", on: privacy.coversAny, help: localized("Hide Contents")
        ) { privacy.setCoveringAll(!privacy.coversAll) }
    }
}
