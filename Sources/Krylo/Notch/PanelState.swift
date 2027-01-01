import AppKit

/// One screen's share of the panel: whether the notch on *this* display is
/// open, and the geometry it is cut from.
///
/// The split is the pointer's. It is on exactly one display at a time, so
/// everything it drives — open, drop-targeted, holding the keyboard — belongs
/// to a screen, while the tab, the stores and the running services are the
/// same everywhere and stay in `NotchViewModel`.
@MainActor
final class PanelState: ObservableObject {
    @Published var isOpen = false { didSet { notify(isOpen != oldValue) } }
    @Published var isDropTargeted = false { didSet { notify(isDropTargeted != oldValue) } }
    /// Whether this screen's panel holds the keyboard. Per screen because only
    /// one window can be key, and it is this one the user clicked into.
    @Published var wantsKeyboard = false { didSet { notify(wantsKeyboard != oldValue) } }

    let geometry: NotchGeometry
    private let vm: NotchViewModel

    /// Raised when any of the three above moves, so whoever owns every screen
    /// can recompute what the shared model needs to know about the panels.
    var onChange: (() -> Void)?

    init(geometry: NotchGeometry, vm: NotchViewModel) {
        self.geometry = geometry
        self.vm = vm
    }

    /// Whether this screen is showing anything beyond the bare notch.
    var isActive: Bool { isOpen || isDropTargeted }

    /// Kept open by the pin on the dock, whatever the pointer does.
    @Published var isKept = false
    /// A tab is being carried along the dock; the panel waits for it to land.
    @Published var isArranging = false
    /// Which of the shelf's three targets a dragged file is over.
    @Published var dropZone: Int?

    /// Body this screen takes when open — asked whether it is open yet or not.
    ///
    /// Separate from `bodySize` because the rects are cut one step before the
    /// panel is marked open: `setOpen` grows the interactive area first, so
    /// the pointer never falls through a region the animation has not covered.
    /// Reading a size that returns the notch until `isOpen` flips would hand
    /// that step the collapsed size and leave the whole body drawn but deaf to
    /// the pointer.
    ///
    /// Each tab asks for what it needs; a narrow display caps the width.
    var openBodySize: CGSize {
        let wanted = vm.bodySize(for: vm.tab, header: geometry.notchSize.height)
        return CGSize(
            width: min(wanted.width, NotchGeometry.maxBody.width, geometry.screen.frame.width - 24),
            height: min(wanted.height, NotchGeometry.maxBody.height)
        )
    }

    /// Floating pill instead of a notch.
    var isIsland: Bool { ConfigStore.shared.shape == "island" }

    /// The island stands off the edge; over a real cutout only when open,
    /// since folded there is a hole to match.
    var topInset: CGFloat {
        guard isIsland, isActive || !geometry.isPhysical else { return 0 }
        return NotchGeometry.islandGap
    }

    /// The dock's width, near enough to cut the clickable area by.
    var dockWidth: CGFloat {
        min(CGFloat(vm.dockTabs.count + 3) * 37 + 110, NotchGeometry.maxBody.width, geometry.screen.frame.width - 24)
    }

    /// Everything that answers the pointer while open: the body, the dock
    /// under it and whatever lies between.
    var openFootprint: CGSize {
        CGSize(
            width: max(openBodySize.width, dockWidth),
            height: openBodySize.height + NotchGeometry.dockGap + NotchGeometry.dockHeight
                + (isIsland ? NotchGeometry.islandGap : 0)
        )
    }

    /// Size of the visible body for the current state.
    var bodySize: CGSize { isActive ? openBodySize : geometry.collapsedSize }

    /// Hover and click both land here. A tab that types takes the keyboard
    /// either way: showing a field one cannot type into is worse than briefly
    /// dimming the caret of the window underneath, and the dwell threshold on
    /// the rail already keeps a passing pointer from arriving here at all.
    ///
    /// The tab is shared and the keyboard is not: choosing on one screen
    /// changes what every screen shows, but only this one starts listening.
    func select(_ tab: NotchViewModel.Tab) {
        vm.tab = tab
        if tab.needsKeyboard { wantsKeyboard = true }
    }

    private func notify(_ changed: Bool) {
        guard changed else { return }
        onChange?()
    }
}
