import Carbon.HIToolbox
import SwiftUI

/// Settings → Tabs: the dock as a list. Drag a row to move it; the switch
/// hides a tab without losing its place, and stops what it does in the
/// background. The number is the ⌥-key that opens it.
struct TabOrderEditor: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject private var config = ConfigStore.shared
    /// The row (or the end) a drag is hovering over, to draw the gap.
    @State private var target: String?
    @Environment(\.krAccent) private var accent

    private typealias Tab = NotchViewModel.Tab

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(localized("Drag to change the order in the dock"))
                    .font(.system(size: 13))
                    .foregroundStyle(Look.text2)
                Spacer(minLength: 8)
                if vm.tabOrder != Tab.allCases {
                    Button(localized("Reset Order")) { vm.resetTabOrder() }
                        .buttonStyle(PillButtonStyle(height: 28))
                }
            }
            VStack(spacing: 0) {
                ForEach(vm.tabOrder) { tab in
                    row(tab)
                }
                // The end, so a tab can be dropped last.
                Color.clear
                    .frame(height: 18)
                    .contentShape(Rectangle())
                    .overlay(alignment: .top) { if target == "end" { gap } }
                    .dropDestination(for: String.self) { items, _ in
                        drop(items, before: nil)
                    } isTargeted: { hovering in
                        hover("end", hovering)
                    }
            }
            .padding(6)
            .tile()
        }
    }

    private func row(_ tab: Tab) -> some View {
        HStack(spacing: 11) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Look.text2)
            Image(systemName: tab.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Look.text2)
                .frame(width: 22)
            Text(verbatim: tab.title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 4)
            if config.hotkeyTabModifiers != 0, let number = vm.hotkeyNumber(of: tab) {
                Text(verbatim: Shortcut.symbols(config.hotkeyTabModifiers) + number)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Look.text2)
                    .padding(.horizontal, 7)
                    .frame(height: 21)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Look.control))
            }
            if tab.canHide {
                Toggle("", isOn: Binding(
                    get: { vm.isVisible(tab) },
                    set: { vm.setVisible(tab, $0) }
                ))
                .toggleStyle(NotchToggleStyle())
                .labelsHidden()
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .contentShape(Rectangle())
        .opacity(vm.isVisible(tab) ? 1 : 0.5)
        .overlay(alignment: .top) { if target == tab.rawValue { gap } }
        .draggable(tab.rawValue) {
            Label(tab.title, systemImage: tab.symbol)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Look.control))
                .foregroundStyle(.white)
        }
        .dropDestination(for: String.self) { items, _ in
            drop(items, before: tab)
        } isTargeted: { hovering in
            hover(tab.rawValue, hovering)
        }
    }

    /// Where the dragged tab will land: a line above the row it goes before.
    private var gap: some View {
        Capsule()
            .fill(accent)
            .frame(height: 2)
            .padding(.horizontal, 6)
            .offset(y: -1)
            .allowsHitTesting(false)
    }

    private func hover(_ id: String, _ hovering: Bool) {
        if hovering {
            target = id
        } else if target == id {
            target = nil
        }
    }

    private func drop(_ items: [String], before anchor: Tab?) -> Bool {
        target = nil
        guard let raw = items.first, let tab = Tab(rawValue: raw) else { return false }
        withAnimation(Theme.contentAnimation) { vm.moveTab(tab, before: anchor) }
        return true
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
                .background(Capsule().fill(recording ? accent : Look.control))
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
