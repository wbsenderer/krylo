import SwiftUI

/// Background, folded notch and menu bar icon rows. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    /// A slider under the glow switch; dimmed while there is no glow to tune.
    func glowSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        label: String
    ) -> some View {
        let active = config.liveActivity && config.notchGlow != NotchGlow.Style.off.rawValue
        return HStack(spacing: 11) {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            // Rounded by hand: given a step, the slider draws a tick for each.
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: { value.wrappedValue = ($0 / step).rounded() * step }
            ), in: range)
                .controlSize(.small)
                .frame(width: 170)
            Text(verbatim: label)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.secondary)
                .frame(width: 84, alignment: .trailing)
        }
        .frame(minHeight: 44)
        .disabled(!active)
        .opacity(active ? 1 : 0.4)
    }

    /// What sits left in the folded notch while music plays.
    var companionRow: some View {
        let current = NotchCompanion.current
        return HStack(spacing: 11) {
            Text(localized("Left of Notch"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(NotchCompanion.allCases) { option in
                    let selected = option == current
                    Button {
                        config.notchCompanion = option.rawValue
                    } label: {
                        Text(option.title)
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
            .disabled(!config.liveActivity)
            .opacity(config.liveActivity ? 1 : 0.4)
        }
        .frame(minHeight: 44)
    }

    var glowRow: some View {
        let current = NotchGlow.Style(rawValue: config.notchGlow) ?? .cover
        return HStack(spacing: 11) {
            Text(localized("Notch Glow"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(NotchGlow.Style.allCases) { style in
                    let selected = style == current
                    Button {
                        config.notchGlow = style.rawValue
                    } label: {
                        Text(style.title)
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
            .disabled(!config.liveActivity)
            .opacity(config.liveActivity ? 1 : 0.4)
        }
        .frame(minHeight: 44)
    }

    /// The symbols on offer, then the user's own picture if there is one, then
    /// the button that asks for a new one.
    var menuBarIconRow: some View {
        // Read through `config` so the row redraws when the choice changes.
        let current = config.menuBarIcon
        let custom = MenuBarIcon.customFile
        return HStack(spacing: 2) {
            ForEach(MenuBarIcon.symbols, id: \.self) { symbol in
                iconChoice(selected: current == symbol) {
                    MenuBarIcon.select(symbol: symbol)
                } label: {
                    if symbol == MenuBarIcon.feather {
                        Image(nsImage: MenuBarIcon.featherImage())
                            .renderingMode(.template)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 14))
                    }
                }
            }
            Spacer(minLength: 6)
            if let custom, let picture = MenuBarIcon.customImage(at: custom) {
                iconChoice(selected: MenuBarIcon.isCustom) {
                    MenuBarIcon.selectCustom()
                } label: {
                    Image(nsImage: picture)
                        .renderingMode(picture.isTemplate ? .template : .original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 15, height: 15)
                }
            }
            iconChoice(selected: false) {
                MenuBarIcon.chooseCustom()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
            }
            .help(localized("Custom Image…"))
        }
        .padding(.horizontal, 6)
        .frame(height: 42)
    }

    func iconChoice<Label: View>(
        selected: Bool,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(selected ? Look.ink : Color.white)
                .frame(width: 32, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? Look.control : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
