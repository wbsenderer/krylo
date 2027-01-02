import SwiftUI

/// Up to three pairs of currencies side by side, each with an amount of its
/// own.
struct Converters: View {
    @ObservedObject var currencies: CurrencyStore
    /// Shows the crosses and the plus.
    let editing: Bool
    let pick: (CurrencyPick) -> Void
    @ObservedObject private var config = ConfigStore.shared

    static let most = 3

    var body: some View {
        HStack(spacing: 7) {
            ForEach(Array(config.converters.enumerated()), id: \.offset) { index, pair in
                card(index, CurrencyPair(pair))
            }
            if editing, config.converters.count < Self.most {
                Button { add() } label: {
                    Label(localized("Converter"), systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Look.text2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tile(15)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 84)
    }

    private func card(_ index: Int, _ pair: CurrencyPair) -> some View {
        let text = Binding(
            get: { currencies.amounts[index] ?? "100" },
            set: { currencies.amounts[index] = $0 }
        )
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                code(pair.from) { pick(CurrencyPick(converter: index, isSource: true)) }
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Look.text2)
                code(pair.to) { pick(CurrencyPick(converter: index, isSource: false)) }
                Spacer(minLength: 0)
                if editing {
                    Button { remove(index) } label: { Image(systemName: "xmark") }
                        .buttonStyle(PillButtonStyle(height: 26, round: true))
                        .help(localized("Remove"))
                } else {
                    Button { set(index, CurrencyPair(from: pair.to, to: pair.from)) } label: {
                        Image(systemName: "arrow.left.arrow.right")
                    }
                    .buttonStyle(PillButtonStyle(height: 26, round: true))
                    .help(localized("Swap"))
                }
            }
            HStack(spacing: 8) {
                KrField(placeholder: "100", text: text)
                    .frame(width: 88)
                Text(verbatim: currencies.convert(text.wrappedValue, from: pair.from, to: pair.to) ?? "—")
                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tile(15)
    }

    private func code(_ code: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: code.uppercased())
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .frame(height: 26)
                .background(Capsule().fill(Look.control))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(currencies.name(for: code) + "\n" + localized("Press to choose another"))
    }

    private func set(_ index: Int, _ pair: CurrencyPair) {
        guard config.converters.indices.contains(index) else { return }
        config.converters[index] = pair.text
    }

    private func add() {
        let taken = Set(config.converters)
        let fresh = ["eur-usd", "eur-uah", "usd-uah", "gbp-uah"].first { !taken.contains($0) } ?? "eur-usd"
        config.converters.append(fresh)
    }

    private func remove(_ index: Int) {
        guard config.converters.indices.contains(index) else { return }
        config.converters.remove(at: index)
        currencies.amounts = [:]
    }
}

struct CurrencyPair: Equatable {
    var from: String
    var to: String

    init(from: String, to: String) {
        self.from = from
        self.to = to
    }

    /// "eur-uah", as it is kept in the settings.
    init(_ text: String) {
        let parts = text.lowercased().split(separator: "-").map(String.init)
        from = parts.first ?? "eur"
        to = parts.count > 1 ? parts[1] : "usd"
    }

    var text: String { from + "-" + to }

    /// With one side replaced. Picking the other side's own currency turns
    /// the pair round instead of converting something into itself.
    func with(_ code: String, isSource: Bool) -> CurrencyPair {
        if isSource { return code == to ? CurrencyPair(from: to, to: from) : CurrencyPair(from: code, to: to) }
        return code == from ? CurrencyPair(from: to, to: from) : CurrencyPair(from: from, to: code)
    }
}

/// Which currency of which converter is being chosen.
struct CurrencyPick: Equatable {
    let converter: Int
    let isSource: Bool
}

/// Every currency there is a rate for, by code or by name.
struct CurrencyChooser: View {
    @ObservedObject var currencies: CurrencyStore
    let chosen: String
    let choose: (String) -> Void
    @State private var query = ""

    var body: some View {
        VStack(spacing: 8) {
            KrField(placeholder: localized("A currency or its code"), text: $query, autofocus: true) {
                if let first = currencies.filtered(query: query).first { choose(first.code) }
            }
            ScrollView(showsIndicators: false) {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(currencies.filtered(query: query).prefix(60)) { item in
                        Button { choose(item.code) } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: item.displayCode)
                                Text(verbatim: item.name).fontWeight(.medium).opacity(0.7)
                            }
                        }
                        .buttonStyle(PillButtonStyle(prominent: item.code == chosen, height: 28))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .tile(18)
    }
}
