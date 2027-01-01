import SwiftUI

/// Background, folded notch and menu bar icon rows. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    /// A slider under the glow switch; dimmed while there is no glow to tune.
    func glowSlider(
        symbol: String,
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        label: String
    ) -> some View {
        let active = config.liveActivity && config.notchGlow != NotchGlow.Style.off.rawValue
        return HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Slider(value: value, in: range, step: step)
                .controlSize(.small)
                .frame(width: 170)
            Text(verbatim: label)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .disabled(!active)
        .opacity(active ? 1 : 0.4)
    }

    /// What sits left in the folded notch while music plays.
    var companionRow: some View {
        let current = NotchCompanion.current
        return HStack(spacing: 11) {
            Image(systemName: "figure.dance")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(localized("Left of Notch"))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                ForEach(NotchCompanion.allCases) { option in
                    let selected = option == current
                    Button {
                        config.notchCompanion = option.rawValue
                    } label: {
                        Text(option.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Theme.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 27)
                            .background(Capsule().fill(selected ? Look.control : Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .disabled(!config.liveActivity)
            .opacity(config.liveActivity ? 1 : 0.4)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
    }

    var glowRow: some View {
        let current = NotchGlow.Style(rawValue: config.notchGlow) ?? .cover
        return HStack(spacing: 11) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(localized("Notch Glow"))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                ForEach(NotchGlow.Style.allCases) { style in
                    let selected = style == current
                    Button {
                        config.notchGlow = style.rawValue
                    } label: {
                        Text(style.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Theme.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 27)
                            .background(Capsule().fill(selected ? Look.control : Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .disabled(!config.liveActivity)
            .opacity(config.liveActivity ? 1 : 0.4)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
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
                            .font(.system(size: 13.5, weight: .medium))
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
                .foregroundStyle(selected ? Color.white : Theme.secondary)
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
