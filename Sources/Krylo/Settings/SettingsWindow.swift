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
    /// Where it stood when last closed.
    private var frame: NSRect?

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
        let size = NSSize(width: 840, height: 560)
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
        window.backgroundColor = NSColor(red: 0.125, green: 0.13, blue: 0.145, alpha: 1)
        window.minSize = NSSize(width: 700, height: 420)
        window.delegate = self
        window.contentView = NSHostingView(rootView: SettingsRoot(vm: vm, route: route))
        // Low on the screen: the top of it belongs to the open panel.
        if let frame {
            window.setFrame(frame, display: false)
        } else if let area = NSScreen.main?.visibleFrame {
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
        // A closed window keeps its views alive, and with them whatever they
        // measure for the samples. Made anew next time.
        frame = window?.frame
        window?.contentView = nil
        window = nil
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
    @State private var query = ""

    private var accent: Color { Color(hex: config.accent) ?? Look.defaultAccent }

    private var found: [SettingsPane.Page] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return SettingsPane.Page.allCases }
        return SettingsPane.Page.allCases.filter { $0.words.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                TextField(
                    "", text: $query,
                    prompt: Text(localized("Search")).foregroundStyle(Color.white.opacity(0.45))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Look.group))
                .padding(.bottom, 6)
                .onSubmit { if let first = found.first { route.page = first } }
                ForEach(found) { page in link(page) }
                if found.isEmpty {
                    Text(localized("Nothing found"))
                        .font(.system(size: 13))
                        .foregroundStyle(Look.text2)
                        .padding(10)
                }
                Spacer()
            }
            .padding(.top, 46)
            .padding(.horizontal, 10)
            .frame(width: 228)
            .background(Color(red: 0.09, green: 0.094, blue: 0.106))
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: route.page.title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 20)
                    .padding(.leading, 21)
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
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 22)
                Text(verbatim: page.title)
                    .font(.system(size: 14, weight: on ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? Color.white : Color(red: 0.725, green: 0.73, blue: 0.76))
            .padding(.horizontal, 10)
            .frame(height: 35)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(on ? Color(red: 0.188, green: 0.192, blue: 0.216) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
