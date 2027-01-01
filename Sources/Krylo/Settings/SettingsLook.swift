import SwiftUI

/// The look and the home page of the panel. Everything here is seen at once
/// in the open panel above the window.
extension SettingsPane {
    @ViewBuilder
    var lookPage: some View {
        section {
            row(title: localized("Shape")) {
                pills(
                    ["notch", "island"],
                    title: { $0 == "notch" ? localized("Notch") : localized("Island") },
                    selection: config.shape
                ) { config.shape = $0 }
            }
            glowRow
            glowSlider(
                title: localized("Glow Speed"),
                value: Binding(get: { config.glowSpeed }, set: { config.glowSpeed = $0 }),
                range: ConfigStore.glowSpeedRange,
                step: 5,
                label: localized("%d BPM", Int(config.glowSpeed.rounded()))
            )
            glowSlider(
                title: localized("Glow Strength"),
                value: Binding(get: { config.glowIntensity }, set: { config.glowIntensity = $0 }),
                range: ConfigStore.glowIntensityRange,
                step: 0.1,
                label: "\(Int((config.glowIntensity * 100).rounded())) %"
            )
        }
        section {
            row(title: localized("Accent")) {
                HStack(spacing: 6) {
                    ForEach(Look.palette, id: \.self) { hex in
                        ColorDot(
                            hex: hex,
                            selected: !config.accentFromCover
                                && hex.caseInsensitiveCompare(config.accent) == .orderedSame,
                            side: 24
                        ) {
                            config.accent = hex
                            config.accentFromCover = false
                        }
                    }
                    ColorPicker("", selection: ownColor, supportsOpacity: false).labelsHidden()
                }
            }
            row(title: localized("Your Own Shade")) { HueBar(color: ownColor).frame(width: 240, height: 24) }
            toggleRow(
                title: localized("Take the Color from the Album Cover"),
                isOn: Binding(get: { config.accentFromCover }, set: { config.accentFromCover = $0 })
            )
        }
        section {
            VStack(alignment: .leading, spacing: 9) {
                Text(localized("Panel Background")).font(.system(size: 14)).foregroundStyle(.white)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 9) {
                    ForEach(PanelBackgroundStyle.allCases) { style in
                        BackgroundChoice(style: style, selected: config.panelBackground == style.rawValue) {
                            if style == .photo, BackgroundPhoto.shared.image == nil {
                                BackgroundPhoto.shared.choose()
                                return
                            }
                            // Plates let a picture through, and over plain
                            // black there is nothing to let.
                            if style == .black {
                                config.tileOpacity = 1
                            } else if config.tileOpacity > 0.95 {
                                config.tileOpacity = 0.72
                            }
                            config.panelBackground = style.rawValue
                        }
                    }
                }
            }
            .padding(.vertical, 12)
            if config.panelBackground == PanelBackgroundStyle.photo.rawValue {
                row(title: localized("Your Photo")) {
                    Button(localized("Choose Another Photo")) { BackgroundPhoto.shared.choose() }
                        .buttonStyle(PillButtonStyle(height: 30, plain: Look.chip))
                }
                sliderRow(
                    title: localized("Blur"),
                    value: Binding(get: { config.backgroundBlur }, set: { config.backgroundBlur = $0 }),
                    range: 0...40, label: "\(Int(config.backgroundBlur.rounded()))"
                )
            }
            if config.panelBackground != PanelBackgroundStyle.black.rawValue {
                sliderRow(
                    title: localized("Dimming"),
                    value: Binding(get: { config.backgroundDim }, set: { config.backgroundDim = $0 }),
                    range: 0...0.8, label: "\(Int((config.backgroundDim * 100).rounded())) %"
                )
            }
            sliderRow(
                title: localized("Tile Opacity"),
                value: Binding(get: { config.tileOpacity }, set: { config.tileOpacity = $0 }),
                range: 0.3...1, label: "\(Int((config.tileOpacity * 100).rounded())) %"
            )
        }
    }

    private var ownColor: Binding<Color> {
        Binding(
            get: { Color(hex: config.accent) ?? Look.defaultAccent },
            set: {
                config.accent = $0.hexString
                config.accentFromCover = false
            }
        )
    }

    @ViewBuilder
    var homePage: some View {
        LazyVGrid(columns: SwitchCard.columns, spacing: 9) {
            ForEach(HomeTile.allCases) { tile in
                SwitchCard(symbol: tile.symbol, title: tile.title, on: vm.isOnHome(tile)) {
                    vm.setOnHome(tile, !vm.isOnHome(tile))
                }
            }
        }
        HStack(spacing: 8) {
            Button(localized("Arrange in the Panel")) {
                vm.tab = .home
                vm.isEditingHome = true
            }
            .buttonStyle(PillButtonStyle(prominent: true, height: 34))
            Button(localized("Reset Tiles")) {
                config.homeTiles = HomeTile.defaultOrder
                config.homeSizes = [:]
                vm.objectWillChange.send()
            }
            .buttonStyle(PillButtonStyle(height: 34))
        }
    }

    @ViewBuilder
    var weatherPage: some View {
        section {
            if !config.weatherCity.isEmpty {
                row(title: config.weatherCity) {
                    if let now = weather.temperature {
                        Text(verbatim: WeatherStore.title(weather.code) + ", " + WeatherStore.degrees(now))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Look.text2)
                    }
                    Button { weather.forget() } label: { Image(systemName: "xmark") }
                        .buttonStyle(PillButtonStyle(height: 28, round: true, plain: Look.chip))
                        .help(localized("Remove the City"))
                }
            }
            row(title: config.weatherCity.isEmpty ? localized("City") : localized("Another City")) {
                KrField(placeholder: localized("Find a city"), text: $cityQuery, fill: Look.chip)
                .frame(width: 250)
                .onChange(of: cityQuery) { _, text in weather.find(text) }
            }
            ForEach(weather.places) { place in
                Button {
                    weather.choose(place)
                    cityQuery = ""
                } label: {
                    HStack {
                        Text(verbatim: place.name).foregroundStyle(.white)
                        Text(verbatim: place.region).foregroundStyle(Look.text2)
                        Spacer()
                    }
                    .font(.system(size: 14))
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { Task { await weather.refresh() } }
        hint(localized("From open-meteo.com, free and without an account. Your location is not asked for."))
    }
}

/// A card that is a switch: white when on.
struct SwitchCard: View {
    let symbol: String
    let title: String
    let on: Bool
    /// A word in the middle of the top row, such as a shortcut.
    var badge: String?
    /// One that cannot be switched off shows no switch.
    var fixed = false
    let flip: () -> Void

    static let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)
    private static let deep = Color(red: 0.078, green: 0.157, blue: 0.169)

    var body: some View {
        Button(action: flip) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .medium))
                        .frame(height: 24)
                    Spacer(minLength: 4)
                    if let badge {
                        Text(verbatim: badge)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .opacity(0.55)
                    }
                    if !fixed {
                        Capsule()
                            .fill(on ? Self.deep : Color(red: 0.333, green: 0.337, blue: 0.369))
                            .frame(width: 42, height: 25)
                            .overlay(Circle().fill(.white).padding(3).offset(x: on ? 8.5 : -8.5))
                    }
                }
                Text(verbatim: title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(on ? Self.deep : Color.white)
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(on ? Color(red: 0.957, green: 0.969, blue: 0.961) : Look.group)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: on)
    }
}

/// The standby displays as they will stand in the notch, with what they show
/// right now.
struct StandbyPicker: View {
    let vm: NotchViewModel
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent

    var body: some View {
        LazyVGrid(columns: SwitchCard.columns, spacing: 9) {
            ForEach(Standby.allCases) { kind in
                let on = config.standby == kind.rawValue
                Button { config.standby = kind.rawValue } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 6) {
                            StandbyWing(kind: kind, side: .left, vm: vm)
                            Spacer(minLength: 4)
                            StandbyWing(kind: kind, side: .right, vm: vm)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black))
                        Text(verbatim: kind.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 4)
                    }
                    .padding(9)
                    .padding(.bottom, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.group))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(on ? accent : Color.clear, lineWidth: 2)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        if config.standby == Standby.custom.rawValue {
            VStack(alignment: .leading, spacing: 0) {
                pieces(localized("On the Left"), chosen: config.standbyLeft) { config.standbyLeft = $0 }
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                pieces(localized("On the Right"), chosen: config.standbyRight) { config.standbyRight = $0 }
            }
            .padding(.horizontal, 15)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Look.group))
        }
        Color.clear.frame(height: 0).onAppear {
            // The samples show real numbers, so those have to be fetched.
            vm.system.start()
            vm.finance.refreshIfStale()
            Task { await vm.weather.refresh() }
        }
        .onDisappear { vm.system.stop() }
    }

    private func pieces(_ title: String, chosen: String, pick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(verbatim: title).font(.system(size: 14)).foregroundStyle(.white)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(StandbyItem.allCases) { item in
                    let on = item.rawValue == chosen
                    Button { pick(item.rawValue) } label: {
                        Text(verbatim: item.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(on ? Look.ink : Color.white)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Capsule().fill(on ? accent : Look.chip))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A shade dragged along a rainbow. Its own saturation: pale enough to read
/// as light on black, like the palette's.
private struct HueBar: View {
    @Binding var color: Color

    private static func shade(_ hue: Double) -> Color { Color(hue: hue, saturation: 0.52, brightness: 1) }

    private var hue: Double {
        Double(NSColor(color).usingColorSpace(.sRGB)?.hueComponent ?? 0)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            Capsule()
                .fill(LinearGradient(
                    colors: (0...12).map { Self.shade(Double($0) / 12) }, startPoint: .leading, endPoint: .trailing
                ))
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(.white)
                        .padding(3)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .frame(width: proxy.size.height)
                        .offset(x: (width - proxy.size.height) * hue)
                }
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        let part = Double((drag.location.x - proxy.size.height / 2) / max(width - proxy.size.height, 1))
                        color = Self.shade(min(max(part, 0), 0.999))
                    }
                )
        }
    }
}

/// Everything covered at once, as the eye on the dock does it.
struct PrivacyRow: View {
    @ObservedObject var privacy: PrivacyMode

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(localized("Privacy Mode")).font(.system(size: 14)).foregroundStyle(.white)
                Text(localized("Hides mail, clipboard, notes and meetings"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Look.text2)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { privacy.coversAll }, set: { privacy.setCoveringAll($0) }))
                .toggleStyle(NotchToggleStyle())
                .labelsHidden()
        }
        .frame(minHeight: 50)
    }
}

/// A background as it will look, with its name.
private struct BackgroundChoice: View {
    let style: PanelBackgroundStyle
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? Color.white : Color.white.opacity(0.12), lineWidth: selected ? 3 : 1)
                    }
                Text(verbatim: style.title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? .white : Look.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var picture: some View {
        switch style {
        case .black:
            Color.black
        case .photo:
            if let image = BackgroundPhoto.shared.image {
                Color.clear.overlay { Image(nsImage: image).resizable().scaledToFill() }
            } else {
                Look.chip.overlay { Image(systemName: "plus").foregroundStyle(.white) }
            }
        case .artwork:
            LinearGradient(
                colors: [.pink, .orange, .yellow, .green, .blue, .purple], startPoint: .leading, endPoint: .trailing
            )
            .opacity(0.6)
            .overlay { Image(systemName: "music.note").foregroundStyle(.white) }
        default:
            LinearGradient(colors: style.presetColors ?? [.black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
