import SwiftUI

/// Quotes two in a row, each with its day's line; a converter along the
/// bottom.
struct FinancePane: View {
    @ObservedObject var finance: FinanceStore
    @ObservedObject var currencies: CurrencyStore
    @Binding var wantsKeyboard: Bool
    @ObservedObject private var config = ConfigStore.shared
    @State private var adding = false
    /// The full converter, with its list of currencies.
    @State private var converting = false
    @State private var query = ""

    var body: some View {
        VStack(spacing: 9) {
            if converting {
                HStack {
                    Text(localized("Converter")).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    Spacer()
                    Button(localized("Done")) { converting = false }
                        .buttonStyle(PillButtonStyle(prominent: true, height: 32))
                }
                CurrencyPane(currencies: currencies, wantsKeyboard: $wantsKeyboard)
                    .padding(13)
                    .tile(18)
            } else {
                HStack(spacing: 10) {
                    Segments(
                        FinanceStore.Kind.allCases, title: { $0.title }, selection: finance.kind
                    ) { finance.kind = $0 }
                    Spacer(minLength: 0)
                    Button { adding.toggle() } label: {
                        HStack(spacing: 6) {
                            if !adding { Image(systemName: "plus") }
                            Text(adding ? localized("Done") : localized("Add"))
                        }
                    }
                    .buttonStyle(PillButtonStyle(prominent: adding, height: 34))
                }
                if adding { chooser }
                quotes
                if !adding { converter }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: query) { _, text in finance.find(text) }
        .onChange(of: adding) { _, on in if on { finance.find(query) } }
        .animation(Theme.contentAnimation, value: adding)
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

    private var converter: some View {
        HStack(spacing: 9) {
            KrField(
                placeholder: "100",
                text: Binding(get: { currencies.sourceText }, set: { currencies.setSourceText($0) })
            )
            .frame(width: 110)
            code(currencies.sourceCode)
            Text(localized("is"))
                .font(.system(size: 13.5))
                .foregroundStyle(Look.text2)
            Text(verbatim: currencies.targetText.isEmpty ? "—" : currencies.targetText)
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
            code(currencies.targetCode)
            Spacer(minLength: 0)
            if finance.failed {
                Text(localized("Prices are unavailable right now"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Look.bad)
            }
        }
    }

    private func code(_ code: String) -> some View {
        Button(code.uppercased()) { converting = true }
            .buttonStyle(PillButtonStyle(height: 30))
            .help(localized("Choose Currencies"))
    }
}
