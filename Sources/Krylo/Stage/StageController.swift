import AppKit
import SwiftUI

/// The song on the whole screen: words, cover, light. Opened from the Music
/// tab, closed with Esc.
@MainActor
final class StageController: ObservableObject {
    enum Style: String, CaseIterable, Identifiable {
        case poster, deep, drum, line
        var id: String { rawValue }

        var title: String {
            switch self {
            case .poster: localized("Poster")
            case .deep: localized("Depth")
            case .drum: localized("Drum")
            case .line: localized("Line")
            }
        }
    }

    weak var vm: NotchViewModel?
    private var window: FullScreenWindow?

    var isShown: Bool { window != nil }

    func show() {
        guard window == nil, let vm else { return }
        vm.fold()
        let window = FullScreenWindow.make()
        self.window = window
        vm.media.onStage = true
        vm.loadLyrics()
        window.onClose = { [weak self] in self?.hide() }
        window.present(
            StageView(media: vm.media, lyrics: vm.lyrics, sound: vm.sound, close: { [weak self] in self?.hide() })
        )
    }

    func hide() {
        window?.dismiss()
        window = nil
        vm?.media.onStage = false
    }
}

/// A borderless window over one whole screen, closed with Esc.
///
/// Not the system's full screen: that is a space of its own, with a slide
/// there and back for what is meant to appear at once.
final class FullScreenWindow: NSWindow {
    var onClose: (() -> Void)?

    static func make() -> FullScreenWindow {
        let window = FullScreenWindow(
            contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.animationBehavior = .none
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        return window
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func present<Content: View>(_ content: Content) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screen else { return }
        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = []
        contentView = hosting
        setFrame(screen.frame, display: true)
        // Over the menu bar even when macOS keeps another app in front, and
        // still under the notch.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        alphaValue = 0
        // The Dock and the menu bar step aside while this window is in front.
        NSApp.presentationOptions = [.autoHideDock, .autoHideMenuBar]
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        NSApp.presentationOptions = []
        orderOut(nil)
        // On the next pass: this is often called from a button inside that
        // very view.
        Task { @MainActor in self.contentView = nil }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 {
            onClose?()
            return
        }
        super.sendEvent(event)
    }
}
