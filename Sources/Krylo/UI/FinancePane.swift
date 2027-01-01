import SwiftUI

/// Quotes on cards, the converter behind the last segment.
struct FinancePane: View {
    @ObservedObject var finance: FinanceStore
    @ObservedObject var currencies: CurrencyStore
    @Binding var wantsKeyboard: Bool
    @ObservedObject private var config = ConfigStore.shared
    @State private var page: Page = .quotes
    @State private var query = ""

    private enum Page: Hashable, CaseIterable {
        case quotes, choose, converter
        var title: String {
            switch self {
            case .quotes: localized("Quotes")
            case .choose: localized("Choose")
            case .converter: localized("Converter")
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Segments(Page.allCases, title: { $0.title }, selection: page) { page = $0 }
                Spacer(minLength: 0)
                if page == .quotes {
                    Segments(
                        FinanceStore.Kind.allCases, title: { $0.title }, selection: finance.kind
                    ) { finance.kind = $0 }
                } else if page == .choose {
                    KrField(placeholder: localized("Apple, Bitcoin, EUR…"), text: $query, autofocus: true)
                        .frame(width: 260)
                }
            }
            switch page {
            case .quotes: quotes
            case .choose: chooser
            case .converter:
                CurrencyPane(currencies: currencies, wantsKeyboard: $wantsKeyboard)
                    .padding(12)
                    .tile()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: query) { _, text in finance.find(text) }
        .onChange(of: page) { _, next in if next == .choose { finance.find(query) } }
    }

    @ViewBuilder
    private var quotes: some View {
        if finance.visible.isEmpty {
            message(localized("Nothing here yet. Pick something on the Choose page."))
        } else {
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(finance.visible) { asset in
                        card(asset)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if finance.failed {
                    Text(localized("Prices are unavailable right now"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Look.bad)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(Capsule().fill(Color.black))
                }
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(Look.text2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func card(_ asset: FinanceStore.Asset) -> some View {
        let quote = finance.quotes[asset.symbol]
        let color = (quote?.change ?? 0) >= 0 ? Look.good : Look.bad
        let pinned = config.financePin == asset.symbol
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(verbatim: asset.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Button { config.financePin = pinned ? "" : asset.symbol } label: {
                    Image(systemName: pinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(pinned ? .white : Look.text2)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(localized("Show on the home page and in the notch"))
            }
            if let quote, quote.line.count > 1 {
                LineChart(values: quote.line, color: color).frame(height: 30)
            } else {
                Color.clear.frame(height: 30)
            }
            HStack {
                Text(verbatim: quote.map(FinanceStore.price) ?? "—")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer(minLength: 2)
                Text(verbatim: quote.map(FinanceStore.change) ?? "")
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(color)
            }
            .lineLimit(1)
        }
        .padding(13)
        .tile()
    }

    private var chooser: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 5) {
                ForEach(finance.found) { asset in
                    let on = finance.contains(asset)
                    Button { finance.toggle(asset) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16))
                                .foregroundStyle(on ? Look.good : Look.text2)
                            Text(verbatim: asset.title)
                                .font(.system(size: 13.5))
                                .foregroundStyle(.white)
                            Spacer(minLength: 4)
                            Text(verbatim: asset.short)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(Look.text2)
                        }
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .tile(12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
