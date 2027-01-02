import AppKit

/// Physical description of the notch (or a synthetic one on Macs without it)
/// plus every derived rect the panel needs, all in screen coordinates.
struct NotchGeometry {
    let screen: NSScreen
    /// Size of the physical notch in points.
    let notchSize: CGSize
    /// Horizontal centre of the notch, in global screen coordinates.
    let notchCenterX: CGFloat
    /// True when the display actually has a notch cut into it.
    let isPhysical: Bool
    /// True when a notch we drew keeps the full menu bar height while
    /// collapsed, the way it used to. Off by default — see `collapsedDepth`.
    let drawsFullSize: Bool

    /// Gap between the content and the bottom edge of the body.
    static let bodyBottomPadding: CGFloat = 16
    /// The dock hangs under the body, this far below it.
    static let dockGap: CGFloat = 8
    static let dockHeight: CGFloat = 42
    /// Space above a floating island.
    static let islandGap: CGFloat = 7

    /// The widest and tallest any tab can ask for. The window is cut to this
    /// once and never resized: it is transparent outside the visible panel,
    /// and what is clickable is decided separately by the active rect.
    static let maxBody = CGSize(width: 900, height: 470)

    /// Slack around the panel so the concave shoulders and shadow are not clipped.
    let windowPadding = NSEdgeInsets(top: 0, left: 40, bottom: 44, right: 40)

    /// Stable name for the display this geometry was cut from. AppKit hands
    /// out a fresh `NSScreen` for the same monitor on every reconfiguration,
    /// so this is the one thing worth keying a panel on — an index into
    /// `NSScreen.screens` is not, because that array reorders too.
    var displayID: CGDirectDisplayID? { screen.displayID }

    /// Posted when a switch the geometry is built from changes — every display
    /// or one, the full-height notch — so the panels are rebuilt at once
    /// rather than at the next relaunch.
    static let settingsChanged = Notification.Name("KryloGeometrySettingsChanged")

    /// Persisted in `config.json` (#67) — see `ConfigStore.showOnAllDisplays`
    /// for the default and the reason for it.
    @MainActor
    static var showsOnAllDisplays: Bool {
        get { ConfigStore.shared.showOnAllDisplays }
        set {
            ConfigStore.shared.showOnAllDisplays = newValue
            NotificationCenter.default.post(name: settingsChanged, object: nil)
        }
    }

    /// Where the notch stands — see `ConfigStore.displayMode`.
    enum DisplayMode: String, CaseIterable {
        case all, builtin, external

        var title: String {
            switch self {
            case .all: localized("All Displays")
            case .builtin: localized("Mac Screen")
            case .external: localized("Monitor")
            }
        }
    }

    @MainActor
    static var displayMode: DisplayMode {
        get { DisplayMode(rawValue: ConfigStore.shared.displayMode) ?? .all }
        set {
            ConfigStore.shared.displayMode = newValue.rawValue
            NotificationCenter.default.post(name: settingsChanged, object: nil)
        }
    }

    /// Persisted in `config.json` as `fullSizeDrawnNotch`. Off by default —
    /// see `collapsedDepth`.
    @MainActor
    static var drawsFullSizeNotch: Bool {
        get { ConfigStore.shared.fullSizeDrawnNotch }
        set {
            ConfigStore.shared.fullSizeDrawnNotch = newValue
            NotificationCenter.default.post(name: settingsChanged, object: nil)
        }
    }

    /// Every display the panel should stand on.
    ///
    /// Switched off, that is the screen with a physical notch if one is
    /// attached and the main display otherwise — the rule from before there
    /// was more than one screen to choose between.
    @MainActor
    static func all() -> [NotchGeometry] {
        // A mirrored display repeats another one's picture, so a panel of its
        // own would be a second copy of the same notch, drawn in the same
        // place, with a second pointer timer behind it.
        let screens = NSScreen.screens.filter { !$0.isMirroring }
        let fullSize = drawsFullSizeNotch
        let builtIn: (NSScreen) -> Bool = { screen in
            if screen.safeAreaInsets.top > 0 { return true }
            guard let id = screen.displayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
        let chosen: [NSScreen]
        switch displayMode {
        case .all:
            chosen = screens
        case .builtin:
            // Lid closed, or a desktop Mac: no screen of its own, so the main
            // one — the notch must never vanish altogether.
            let own = screens.filter(builtIn)
            chosen = own.isEmpty ? [NSScreen.main ?? screens.first].compactMap { $0 } : own
        case .external:
            // No monitor plugged in: back on the Mac's screen until there is.
            let monitors = screens.filter { !builtIn($0) }
            chosen = monitors.isEmpty ? screens : monitors
        }
        return chosen.map { current(on: $0, drawsFullSize: fullSize) }
    }

    static func current(on screen: NSScreen, drawsFullSize: Bool) -> NotchGeometry {
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return NotchGeometry(
                screen: screen,
                notchSize: CGSize(width: width, height: screen.safeAreaInsets.top),
                notchCenterX: screen.frame.minX + left.width + width / 2,
                isPhysical: true,
                drawsFullSize: false
            )
        }

        // No notch: pretend there is one the size of a typical MacBook cutout so
        // the app still works on external displays and pre-2021 machines.
        //
        // The height is the menu bar's own, not `NSStatusBar.thickness`: the two
        // disagree by several points (22 against 30 on a 13" M1 running macOS
        // 26). Collapsed, only a strip of it is drawn — see `collapsedDepth` —
        // but the open panel's header lines up with it, and the full-height
        // notch from Settings is drawn at it, where anything short of the bar
        // reads as a tab stuck onto the menu bar rather than a cutout of it.
        // `visibleFrame` is what the menu bar actually took — measured, not
        // assumed. It collapses to zero when the bar auto-hides, which is what
        // the floor is for.
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        return NotchGeometry(
            screen: screen,
            notchSize: CGSize(width: 180, height: max(menuBarHeight, NSStatusBar.system.thickness, 24)),
            notchCenterX: screen.frame.midX,
            isPhysical: false,
            drawsFullSize: drawsFullSize
        )
    }

    /// True when nothing that affects the panel has moved. Screen-parameter
    /// notifications fire for plenty of reasons that leave the notch exactly
    /// where it was, and rebuilding on those would throw away the open state
    /// and the selected tab.
    func matches(_ other: NotchGeometry) -> Bool {
        screen.frame == other.screen.frame
            && notchSize == other.notchSize
            && notchCenterX == other.notchCenterX
            && isPhysical == other.isPhysical
            && drawsFullSize == other.drawsFullSize
    }

    // MARK: - Derived frames

    var windowSize: CGSize {
        CGSize(
            width: Self.maxBody.width + windowPadding.left + windowPadding.right,
            height: Self.maxBody.height + Self.dockGap + Self.dockHeight + windowPadding.bottom
        )
    }

    /// Panel frame in global screen coordinates, flush with the top of the display.
    var windowFrame: CGRect {
        CGRect(
            x: notchCenterX - windowSize.width / 2,
            y: screen.frame.maxY - windowSize.height,
            width: windowSize.width,
            height: windowSize.height
        )
    }

    /// `CGRect.contains` treats `maxY` as exclusive, and the pointer parks on
    /// exactly `screen.frame.maxY` whenever it is thrown at the top of the
    /// display — which is precisely how one reaches the notch. Every rect that
    /// touches the top edge is grown past it so that position counts as inside.
    private func includingTopEdge(_ rect: CGRect) -> CGRect {
        guard rect.maxY >= screen.frame.maxY else { return rect }
        return CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + 2)
    }

    /// Rect the content occupies inside the window, in screen coordinates.
    func contentScreenRect(for size: CGSize) -> CGRect {
        includingTopEdge(contentRect(for: size).offsetBy(dx: windowFrame.minX, dy: windowFrame.minY))
    }

    /// Rect the content occupies inside the window, in AppKit window coordinates.
    func contentRect(for size: CGSize) -> CGRect {
        CGRect(
            x: (windowSize.width - size.width) / 2,
            y: windowSize.height - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// Depth of the collapsed notch — both what is drawn and what answers the
    /// pointer, measured down from the top edge.
    ///
    /// A real notch is a hole: nothing is drawn over it, and the whole of it
    /// can be claimed, because there is nothing underneath to claim it from.
    ///
    /// A notch we drew is a strip along the very top edge instead (#109). It
    /// used to be drawn the height of the menu bar, which only holds together
    /// while the bar is there to draw it on — and the bar leaves all the time:
    /// any window in full screen hides it, and on a second display macOS paints
    /// it only while that display has focus. The shape then stood on whatever
    /// was underneath, browser tabs as often as not. Whether the bar is showing
    /// right now is not something a geometry built once can know, so the notch
    /// no longer depends on it: a strip is right with the bar and without.
    ///
    /// The strip is also what answers the pointer, reached by throwing it at
    /// the top edge. The target used to be narrowed to it only when menu bar
    /// icons were measured under the notch; the measurement depended on which
    /// display had focus at the moment of the rebuild, so the same notch
    /// answered in its full height one time and in the top 8 points the next.
    ///
    /// `drawsFullSize` brings the old notch back for anyone who wants it.
    var collapsedDepth: CGFloat {
        isPhysical || drawsFullSize ? notchSize.height : Self.drawnStripDepth
    }

    /// The strip at the top of the open panel, beside the notch: as deep as
    /// the notch, but never too shallow for the buttons standing in it.
    var headerHeight: CGFloat { max(notchSize.height, 34) }

    /// See `collapsedDepth`.
    static let drawnStripDepth: CGFloat = 8

    /// Size of the collapsed notch: the hole itself, or the strip we draw.
    var collapsedSize: CGSize { CGSize(width: notchSize.width, height: collapsedDepth) }

    /// Hover target while collapsed, in global screen coordinates.
    ///
    /// No deeper than the notch itself. A hole used to get 4 pt of slack below
    /// it, so the panel would open just before the pointer landed — but right
    /// below a hole lies the top of whatever window is under the menu bar, and
    /// in a browser that is the tab strip. The slack was the top of the tabs
    /// in the middle of the screen: a pointer resting there, about to click a
    /// tab, opened the panel over the very tab it was clicking.
    var hoverRect: CGRect {
        includingTopEdge(CGRect(
            x: notchCenterX - notchSize.width / 2 - 6,
            y: screen.frame.maxY - collapsedDepth,
            width: notchSize.width + 12,
            height: collapsedDepth
        ))
    }

    /// Band along the top of the display in which pointer sampling runs at
    /// full rate. Deep enough that a pointer heading for the notch is always
    /// noticed before it arrives.
    var warmZone: CGRect {
        includingTopEdge(CGRect(
            x: screen.frame.minX,
            y: screen.frame.maxY - 260,
            width: screen.frame.width,
            height: 260
        ))
    }

    /// Area that keeps the panel open while expanded, in global screen
    /// coordinates. Taken for the body actually on screen, not for the standard one: on the
    /// teleprompter the panel reaches 400 pt down, and a rect cut for 208 would
    /// call the pointer "away" halfway through the tab it is resting on.
    func hoverRect(for body: CGSize) -> CGRect {
        includingTopEdge(CGRect(
            x: notchCenterX - body.width / 2 - 12,
            y: screen.frame.maxY - body.height - 12,
            width: body.width + 24,
            height: body.height + 12
        ))
    }
}

extension NSScreen {
    /// The display behind this screen, named the way the window server names
    /// it — the same number across every reconfiguration.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// True when this screen only repeats what another display already shows.
    var isMirroring: Bool {
        guard let displayID else { return false }
        return CGDisplayMirrorsDisplay(displayID) != kCGNullDirectDisplay
    }
}
