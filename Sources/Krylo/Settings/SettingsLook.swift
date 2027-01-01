import SwiftUI

/// The look and the home page of the panel. Everything here is seen at once
/// in the open panel above the window.
extension SettingsPane {
    @ViewBuilder
    var lookPage: some View {
        section(localized("Accent")) {
            row(symbol: "paintbrush.pointed", title: localized("Color")) {
                HStack(spacing: 7) {
                    ForEach(Look.palette, id: \.self) { hex in
                        ColorDot(hex: hex, selected: hex.caseInsensitiveCompare(config.accent) == .orderedSame) {
                            config.accent = hex
                            config.accentFromCover = false
                        }
                    }
                    ColorPicker("", selection: ownColor, supportsOpacity: false).labelsHidden()
                }
            }
            toggleRow(
                symbol: "music.note",
                title: localized("Take the Color from the Album Cover"),
                isOn: Binding(get: { config.accentFromCover }, set: { config.accentFromCover = $0 })
            )
        }
        section(localized("Shape")) {
            row(symbol: "rectangle.topthird.inset.filled", title: localized("Panel")) {
                Segments(
                    ["notch", "island"],
                    title: { $0 == "notch" ? localized("Notch") : localized("Island") },
                    selection: config.shape
                ) { config.shape = $0 }
            }
        }
        section(localized("Background")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(PanelBackgroundStyle.allCases) { style in
                    BackgroundChoice(style: style, selected: config.panelBackground == style.rawValue) {
                        if style == .photo, BackgroundPhoto.shared.image == nil {
                            BackgroundPhoto.shared.choose()
                        } else {
                            config.panelBackground = style.rawValue
                        }
                    }
                }
            }
            .padding(8)
            if config.panelBackground == PanelBackgroundStyle.photo.rawValue {
                actionRow(symbol: "photo", title: localized("Choose Another Photo")) { BackgroundPhoto.shared.choose() }
                sliderRow(
                    symbol: "drop", title: localized("Blur"),
                    value: Binding(get: { config.backgroundBlur }, set: { config.backgroundBlur = $0 }),
                    range: 0...40, label: "\(Int(config.backgroundBlur.rounded()))"
                )
            }
            if config.panelBackground != PanelBackgroundStyle.black.rawValue {
                sliderRow(
                    symbol: "circle.lefthalf.filled", title: localized("Dimming"),
                    value: Binding(get: { config.backgroundDim }, set: { config.backgroundDim = $0 }),
                    range: 0...0.8, label: "\(Int((config.backgroundDim * 100).rounded())) %"
                )
            }
            sliderRow(
                symbol: "square.on.square", title: localized("Tile Opacity"),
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
        section(localized("Tiles")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(HomeTile.allCases) { tile in
                    choice(tile.symbol, tile.title, on: vm.isOnHome(tile)) {
                        vm.setOnHome(tile, !vm.isOnHome(tile))
                    }
                }
            }
            .padding(6)
        }
        HStack(spacing: 8) {
            Button(localized("Arrange in the Panel")) {
                vm.tab = .home
                vm.isEditingHome = true
            }
            .buttonStyle(PillButtonStyle(prominent: true, height: 32))
            Button(localized("Reset Tiles")) {
                config.homeTiles = HomeTile.defaultOrder
                config.homeSizes = [:]
                vm.objectWillChange.send()
            }
            .buttonStyle(PillButtonStyle(height: 32))
        }
        section(localized("Weather")) {
            row(symbol: "mappin.and.ellipse", title: config.weatherCity.isEmpty ? localized("City") : config.weatherCity) {
                KrField(placeholder: localized("Find a city"), text: $cityQuery)
                    .frame(width: 230)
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
                    .font(.system(size: 13.5))
                    .padding(.leading, 45)
                    .frame(height: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A square to press: what it is, and whether it is on.
    func choice(_ symbol: String, _ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .frame(height: 20)
                Text(verbatim: title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Look.ink : Color.white)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(on ? accent : Look.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A background as it will look, with its name.
private struct BackgroundChoice: View {
    let style: PanelBackgroundStyle
    let selected: Bool
    let action: () -> Void
    @Environment(\.krAccent) private var accent

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? accent : Color.white.opacity(0.14), lineWidth: selected ? 2.5 : 1)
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
                Look.control.overlay { Image(systemName: "plus").foregroundStyle(.white) }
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
