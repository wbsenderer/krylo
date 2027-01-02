import SwiftUI

/// Quotes two in a row, each with its day's line; the converters along the
/// bottom. The gear says which kinds of quotes there are at all.
struct FinancePane: View {
    @ObservedObject var finance: FinanceStore
    @ObservedObject var currencies: CurrencyStore
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.krAccent) private var accent
    @State private var page: Page = .quotes
    @State private var query = ""

    private enum Page: Equatable { case quotes, adding, settings, picking(CurrencyPick) }

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                Segments(finance.kinds, title: { $0.title }, selection: finance.kind) { finance.kind = $0 }
                Spacer(minLength: 0)
                if finance.failed, page == .quotes {
                    Text(localized("Prices are unavailable right now"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Look.bad)
                        .lineLimit(1)
                }
                if page == .quotes {
                    Button { page = .settings } label: { Image(systemName: "gearshape.fill") }
                        .buttonStyle(PillButtonStyle(height: 34, round: true))
                        .help(localized("What to Show"))
                    Button { page = .adding } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                            Text(localized("Add"))
                        }
                    }
                    .buttonStyle(PillButtonStyle(height: 34))
                } else {
                    Button(localized("Done")) { page = .quotes }
                        .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                }
            }
            switch page {
            case .quotes: quotes
            case .adding:
                chooser
                quotes
            case .settings: switches
            case .picking(let pick):
                let pair = CurrencyPair(config.converters.indices.contains(pick.converter)
                    ? config.converters[pick.converter] : "eur-usd")
                CurrencyChooser(currencies: currencies, chosen: pick.isSource ? pair.from : pair.to) { code in
                    if config.converters.indices.contains(pick.converter) {
                        config.converters[pick.converter] = pair.with(code, isSource: pick.isSource).text
                    }
                    page = .quotes
                }
            }
            if page != .adding, !config.converters.isEmpty || page == .settings {
                Converters(currencies: currencies, editing: page == .settings) { page = .picking($0) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: query) { _, text in finance.find(text) }
        .onChange(of: page) { _, now in if now == .adding { finance.find(query) } }
        .animation(Theme.contentAnimation, value: page)
    }

    private var switches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 2), spacing: 7) {
            ForEach(FinanceStore.switchable, id: \.self) { kind in
                let on = Binding(
                    get: { !config.financeHidden.contains(kind.rawValue) },
                    set: { finance.setHidden(kind, !$0) }
                )
                Toggle(isOn: on) {
                    Text(verbatim: kind.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(accent)
                .padding(.horizontal, 13)
                .frame(height: 50)
                .tile(15)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            KrField(placeholder: localized("A name or a ticker"), text: $query, autofocus: true)
            ScrollView(showsIndicators: false) {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(finance.found) { asset in
                        Button(asset.title) { finance.toggle(asset) }
                            .buttonStyle(PillButtonStyle(prominent: finance.contains(asset), height: 28))
                            .help(asset.symbol)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 64)
        }
    }

    @ViewBuilder
    private var quotes: some View {
        if finance.visible.isEmpty {
            Text(localized("Nothing here yet. Press Add and pick what to follow."))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Look.text2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 2), spacing: 7) {
                    ForEach(finance.visible) { asset in row(asset) }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func row(_ asset: FinanceStore.Asset) -> some View {
        let quote = finance.quotes[asset.symbol]
        let color = (quote?.change ?? 0) >= 0 ? Look.good : Look.bad
        let pinned = config.financePin == asset.symbol
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: asset.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(verbatim: asset.short)
                    .font(.system(size: 12))
                    .foregroundStyle(Look.text2)
            }
            .lineLimit(1)
            .frame(width: 82, alignment: .leading)
            Group {
                if let quote, quote.line.count > 1 {
                    LineChart(values: quote.line, color: color)
                } else {
                    Color.clear
                }
            }
            .frame(height: 26)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: quote.map(FinanceStore.price) ?? "—")
                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                Text(verbatim: quote.map(FinanceStore.change) ?? "")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(color)
            }
            .fixedSize()
            Button { config.financePin = pinned ? "" : asset.symbol } label: { Image(systemName: "pin") }
                .buttonStyle(PillButtonStyle(prominent: pinned, height: 28, round: true))
                .help(localized("Show on the home page and in the notch"))
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .tile(15)
    }
}
