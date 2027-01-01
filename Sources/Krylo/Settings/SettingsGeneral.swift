import SwiftUI

/// General rows: language, open delay, keyboard shortcuts. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    var languageRow: some View {
        HStack(spacing: 11) {
            Text(localized("Language"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(InterfaceLanguage.allCases) { option in
                    let selected = option == language
                    Button {
                        InterfaceLanguage.choose(option)
                        language = option
                    } label: {
                        Text(verbatim: option.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selected ? Look.ink : Color.white)
                            .padding(.horizontal, 8)
                            .frame(height: 30)
                            .background(Capsule().fill(selected ? accent : Look.chip))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(minHeight: 44)
    }

    var restartRow: some View {
        HStack(spacing: 11) {
            Text(localized("The language changes after a restart"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Button {
                InterfaceLanguage.relaunch()
            } label: {
                Text(localized("Restart"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Look.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Look.defaultAccent))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(minHeight: 44)
    }

    /// A slider, like the teleprompter's speed: the right wait is found by
    /// moving it and reaching for the notch, not by picking from a list.
    /// From 50 ms, the old wait, up to well past any overshoot.
    var openDelayRow: some View {
        HStack(spacing: 11) {
            Text(localized("Open Delay"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Slider(value: Binding(
                get: { openDelay },
                set: { openDelayBinding.wrappedValue = ($0 / 0.05).rounded() * 0.05 }
            ), in: ConfigStore.openDelayRange)
                .controlSize(.small)
                .frame(width: 170)
            Text(localized("%d ms", Int((openDelay * 1000).rounded())))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.secondary)
                .frame(width: 62, alignment: .trailing)
        }
        .frame(minHeight: 44)
    }

    /// Native names, so the way back is readable from any language.
    var shortcutRow: some View {
        HStack(spacing: 11) {
            Text(localized("Open Panel"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            ShortcutRecorder(
                shortcut: config.hotkeyPanel,
                onChange: { config.hotkeyPanel = $0 },
                wantsKeyboard: $wantsKeyboard
            )
        }
        .frame(minHeight: 44)
    }

    /// Which modifiers go with the digits; the numbers themselves follow the
    /// order of the rails above.
    var tabShortcutRow: some View {
        HStack(spacing: 11) {
            Text(localized("Tabs"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(Shortcut.tabModifierChoices, id: \.self) { modifiers in
                    let selected = modifiers == config.hotkeyTabModifiers
                    Button {
                        config.hotkeyTabModifiers = modifiers
                    } label: {
                        Text(verbatim: modifiers == 0 ? localized("Off") : Shortcut.symbols(modifiers) + "1…0")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selected ? Look.ink : Color.white)
                            .padding(.horizontal, 8)
                            .frame(height: 30)
                            .background(Capsule().fill(selected ? accent : Look.chip))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(minHeight: 44)
    }
}
