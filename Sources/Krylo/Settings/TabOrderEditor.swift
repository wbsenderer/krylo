import Carbon.HIToolbox
import SwiftUI

/// Settings → Tabs: the dock as cards. Press one to switch the tab off and on —
/// off also stops what it does in the background. Drag one onto another to
/// take its place. The mark is the key that opens it.
struct TabOrderEditor: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject private var config = ConfigStore.shared
    /// The card a drag is hovering over.
    @State private var target: NotchViewModel.Tab?
    @Environment(\.krAccent) private var accent

    var body: some View {
        LazyVGrid(columns: SwitchCard.columns, spacing: 9) {
            ForEach(vm.tabOrder) { tab in
                SwitchCard(
                    symbol: tab.symbol, title: tab.title, on: vm.isVisible(tab), badge: key(of: tab),
                    fixed: !tab.canHide
                ) {
                    if tab.canHide { vm.setVisible(tab, !vm.isVisible(tab)) }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(target == tab ? accent : Color.clear, lineWidth: 3)
                        .allowsHitTesting(false)
                }
                .draggable(tab.rawValue) {
                    Label(tab.title, systemImage: tab.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Look.control))
                        .foregroundStyle(.white)
                }
                .dropDestination(for: String.self) { items, _ in
                    target = nil
                    guard let raw = items.first, let moved = NotchViewModel.Tab(rawValue: raw) else { return false }
                    withAnimation(Theme.openAnimation) { place(moved, at: tab) }
                    return true
                } isTargeted: { over in
                    if over { target = tab } else if target == tab { target = nil }
                }
            }
        }
        HStack {
            Text(localized("Press to hide or show, drag to rearrange"))
                .font(.system(size: 13))
                .foregroundStyle(Look.text2)
            Spacer(minLength: 8)
            if vm.tabOrder != NotchViewModel.Tab.allCases {
                Button(localized("Reset Order")) { vm.resetTabOrder() }
                    .buttonStyle(PillButtonStyle(height: 30))
            }
        }
    }

    private func key(of tab: NotchViewModel.Tab) -> String? {
        guard config.hotkeyTabModifiers != 0, let number = vm.hotkeyNumber(of: tab) else { return nil }
        return Shortcut.symbols(config.hotkeyTabModifiers) + number
    }

    /// Where the other card stands, whichever way it came from.
    private func place(_ tab: NotchViewModel.Tab, at anchor: NotchViewModel.Tab) {
        let order = vm.tabOrder
        guard let from = order.firstIndex(of: tab), let to = order.firstIndex(of: anchor), from != to else { return }
        let next = from < to ? order.index(after: to) : to
        vm.moveTab(tab, before: next < order.count ? order[next] : nil)
    }
}

/// A button that shows a shortcut and, clicked, records the next one.
/// Esc cancels, ⌫ clears. A shortcut needs ⌘, ⌥ or ⌃ — anything else would
/// take a key away from typing everywhere — except an F-key, which is free.
struct ShortcutRecorder: View {
    let shortcut: Shortcut?
    let onChange: (Shortcut?) -> Void
    /// The panel has to hold the keyboard for the keystroke to reach it.
    @Binding var wantsKeyboard: Bool

    @Environment(\.krAccent) private var accent
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? localized("Press keys…") : (shortcut?.display ?? localized("None")))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(recording ? Look.ink : Color.white)
                .padding(.horizontal, 12)
                .frame(minWidth: 84)
                .frame(height: 27)
                .background(Capsule().fill(recording ? accent : Look.chip))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKeys.shared.suspend()
        wantsKeyboard = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotKeys.shared.resume()
        wantsKeyboard = false
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let code = event.keyCode
        if flags.isEmpty, code == UInt16(kVK_Escape) {
            stop()
            return
        }
        if flags.isEmpty, code == UInt16(kVK_Delete) || code == UInt16(kVK_ForwardDelete) {
            onChange(nil)
            stop()
            return
        }
        guard !flags.intersection([.command, .option, .control]).isEmpty || Shortcut.isFunctionKey(code) else {
            NSSound.beep()
            return
        }
        onChange(Shortcut(keyCode: code, modifiers: flags.rawValue))
        stop()
    }
}
