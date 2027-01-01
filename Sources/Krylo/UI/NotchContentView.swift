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
    // This strip sits directly on top of the menu bar. Menu bar utilities such
    // as Ice watch for clicks there with a global event monitor — a passive
    // observer that sees the click no matter which window consumes it — so
    // clicking here toggles them as a side effect. Nothing interactive goes in
    // this row; the tab switcher lives in the rail below.

    private var header: some View {
        HStack(spacing: 0) {
            if isOpen {
                Text(vm.tab.title.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.tertiary)
                    .padding(.leading, 16)
                    .id(vm.tab)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: panel.geometry.notchSize.width, height: 1)
            Spacer(minLength: 0)
            if isOpen {
                trailing
                    .padding(.trailing, 16)
                    .transition(.opacity)
            }
        }
        .frame(height: panel.geometry.notchSize.height)
    }

    @ViewBuilder
    private var trailing: some View {
        switch vm.tab {
        case .media:
            Text(vm.media.sourceName ?? "")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.tertiary)
        case .shelf:
            counter(vm.shelf.items.count)
        case .clipboard:
            counter(vm.clipboard.items.count)
        case .snippets:
            counter(vm.snippets.items.count)
        case .calendar:
            if let next = vm.calendar.next {
                Text(CalendarPane.countdown(to: next, from: vm.calendar.now))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(next.isRunning ? Color.white.opacity(0.8) : Theme.tertiary)
            }
        case .notes:
            NotesCounter(notes: vm.notes)
        case .mail:
            MailUnreadCounter(mail: vm.mail)
        default:
            // The pane shows its own numbers big; a copy here would only
            // compete with them.
            EmptyView()
        }
    }

    @ViewBuilder
    private func counter(_ value: Int) -> some View {
        if value > 0 {
            Text("\(value)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiary)
        }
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
            MediaPane(media: vm.media, lyrics: vm.lyrics, openStage: { vm.stage.show() })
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
            PowerPane(power: vm.power)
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
            AgentPane(agent: vm.agent)
        }
    }
}

/// Watches the note store itself rather than reading through the view model:
/// notes are born and deleted inside the pane while this counter is on
/// screen, and the view model deliberately does not forward keystroke-driven
/// stores.
private struct NotesCounter: View {
    @ObservedObject var notes: NoteStore

    var body: some View {
        if !notes.notes.isEmpty {
            Text("\(notes.notes.count)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiary)
        }
    }
}

/// Tab switcher: a strip of icons under the panel, the chosen one named.
///
/// Hovering switches tabs, but only after the pointer has stopped: a pointer
/// crossing the dock on its way somewhere else is gone in a few dozen
/// milliseconds, while one that came to choose stays put. The same dwell
/// threshold is what separates "the mouse was flung across the top of the
/// screen" from "the mouse came to the notch" in `PointerWatcher`.
private struct Dock: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var panel: PanelState
    @Environment(\.krAccent) private var accent

    @State private var hovered: NotchViewModel.Tab?

    /// Long enough to swallow a pass-through, short enough that a deliberate
    /// hover still feels like it answered instantly.
    private let dwell = Duration.milliseconds(220)

    var body: some View {
        HStack(spacing: 1) {
            ForEach(vm.dockTabs) { tab in
                tabButton(tab)
            }
            Capsule()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 18)
                .padding(.horizontal, 4)
            if vm.tab == .home {
                control("square.grid.2x2.fill", on: vm.isEditingHome, help: localized("Arrange Tiles")) {
                    withAnimation(Theme.openAnimation) { vm.isEditingHome.toggle() }
                }
            }
            control("pin.fill", on: panel.isKept, help: localized("Keep Open")) { panel.isKept.toggle() }
            control("gearshape.fill", on: vm.isShowingSettings, help: localized("Settings")) {
                SettingsWindow.shared.toggle(vm: vm)
            }
        }
        .padding(.horizontal, 5)
        .frame(height: NotchGeometry.dockHeight)
        .background(Capsule().fill(Color.black))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .animation(Theme.openAnimation, value: vm.tab)
        // Moving to another icon cancels the pending one, so sweeping across
        // the dock settles on the last icon only.
        .task(id: hovered) {
            guard let hovered, hovered != vm.tab else { return }
            try? await Task.sleep(for: dwell)
            guard !Task.isCancelled else { return }
            panel.select(hovered)
        }
    }

    private func tabButton(_ tab: NotchViewModel.Tab) -> some View {
        let on = vm.tab == tab
        return Button { panel.select(tab) } label: {
            HStack(spacing: 6) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 13, weight: .semibold))
                if on {
                    Text(tab.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(on ? accent : (hovered == tab ? Color.white : Color.white.opacity(0.55)))
            .padding(.horizontal, on ? 13 : 0)
            .frame(minWidth: 34)
            .frame(height: 32)
            .background(Capsule().fill(on ? accent.opacity(0.2) : Color.clear))
            .overlay(alignment: .topTrailing) {
                if tab == .agent, vm.agent.request != nil, !on {
                    Circle().fill(accent).frame(width: 7, height: 7).offset(x: -4, y: 4)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(tab.title)
        .onHover { inside in
            if inside {
                hovered = tab
            } else if hovered == tab {
                hovered = nil
            }
        }
    }

    private func control(
        _ symbol: String, on: Bool, help: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? accent : Color.white.opacity(0.55))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
