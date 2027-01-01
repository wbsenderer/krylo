import AppKit
import SwiftUI

/// Settings in a window of their own. The panel stays open above it, so every
/// change is seen where it lands.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()

    private var window: PlainWindow?
    private weak var vm: NotchViewModel?
    private let route = SettingsRoute()

    func toggle(vm: NotchViewModel) {
        if let window, window.isVisible { window.close() } else { show(vm: vm) }
    }

    func show(vm: NotchViewModel, page: SettingsPane.Page? = nil) {
        self.vm = vm
        if let page { route.page = page }
        if let window {
            bring(window)
            return
        }
        let size = NSSize(width: 800, height: 540)
        let window = PlainWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = localized("Krylo Settings")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.055, green: 0.055, blue: 0.065, alpha: 1)
        window.minSize = NSSize(width: 700, height: 420)
        window.delegate = self
        window.contentView = NSHostingView(rootView: SettingsRoot(vm: vm, route: route))
        // Low on the screen: the top of it belongs to the open panel.
        if let area = NSScreen.main?.visibleFrame {
            let height = min(size.height, area.height - 40)
            window.setFrame(
                NSRect(x: area.midX - size.width / 2, y: area.minY + 24, width: size.width, height: height),
                display: false
            )
        }
        self.window = window
        bring(window)
    }

    private func bring(_ window: NSWindow) {
        vm?.isShowingSettings = true
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        vm?.isShowingSettings = false
    }
}

@MainActor
final class SettingsRoute: ObservableObject {
    @Published var page: SettingsPane.Page = .look
}

/// The app has no menu bar, so the keys a menu would carry are handled here:
/// ⌘W and Esc close, ⌘V and friends reach the field being typed in.
private final class PlainWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown else { return super.sendEvent(event) }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags.isEmpty, event.keyCode == 53 {
            close()
            return
        }
        guard flags == .command else { return super.sendEvent(event) }
        // Key codes, not letters: they survive a Cyrillic layout.
        let action: Selector?
        switch event.keyCode {
        case 13:
            close()
            return
        case 0: action = #selector(NSText.selectAll(_:))
        case 7: action = #selector(NSText.cut(_:))
        case 8: action = #selector(NSText.copy(_:))
        case 9: action = #selector(NSText.paste(_:))
        default: action = nil
        }
        if let action, firstResponder?.tryToPerform(action, with: self) == true { return }
        super.sendEvent(event)
    }
}

private struct SettingsRoot: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var route: SettingsRoute
    @ObservedObject private var config = ConfigStore.shared

    private var accent: Color { Color(hex: config.accent) ?? Look.defaultAccent }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsPane.Page.allCases) { page in
                    link(page)
                }
                Spacer()
            }
            .padding(.top, 44)
            .padding(.horizontal, 10)
            .frame(width: 214)
            .background(Color.white.opacity(0.035))
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: route.page.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 26)
                    .padding(.leading, 34)
                SettingsPane(
                    page: route.page, vm: vm, shelf: vm.shelf, weather: vm.weather, screenshots: vm.screenshotFolder
                )
                .id(route.page)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .environment(\.krAccent, accent)
        .tint(accent)
        .onChange(of: route.page) { _, page in
            // These two are about the folded notch, so it has to be folded.
            if page == .notch || page == .events { vm.fold() }
        }
    }

    private func link(_ page: SettingsPane.Page) -> some View {
        let on = route.page == page
        return Button { route.page = page } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 20)
                Text(verbatim: page.title)
                    .font(.system(size: 13.5, weight: on ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? accent : Color.white.opacity(0.8))
            .padding(.horizontal, 11)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? accent.opacity(0.16) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
