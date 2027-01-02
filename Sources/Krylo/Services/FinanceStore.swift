import Foundation

/// Shares, crypto, metals and currencies with today's line.
///
/// From the chart endpoint behind Yahoo's own pages: no key, but no promise
/// either — it is not a published API, and if it changes the pane says the
/// prices are unavailable rather than showing old ones as new.
@MainActor
final class FinanceStore: ObservableObject {
    enum Kind: String, CaseIterable, Codable {
        case all, stock, crypto, metal, currency

        var title: String {
            switch self {
            case .all: localized("All")
            case .stock: localized("Shares")
            case .crypto: localized("Crypto")
            case .metal: localized("Metals")
            case .currency: localized("Currencies")
            }
        }
    }

    struct Asset: Identifiable, Codable, Equatable, Sendable {
        /// Yahoo's symbol: AAPL, BTC-USD, GC=F, UAH=X.
        let symbol: String
        let name: String
        let kind: String
        var id: String { symbol }

        /// The name, translated where it is an ordinary word.
        var title: String {
            switch symbol {
            case "GC=F": localized("Gold")
            case "SI=F": localized("Silver")
            default: name
            }
        }

        /// What to print under the name.
        var short: String {
            symbol.replacingOccurrences(of: "-USD", with: "")
                .replacingOccurrences(of: "=X", with: "")
                .replacingOccurrences(of: "=F", with: "")
        }
    }

    struct Quote: Equatable, Sendable {
        let price: Double
        /// Percent since yesterday's close.
        let change: Double
        let currency: String
        let line: [Double]
    }

    @Published private(set) var assets: [Asset]
    @Published private(set) var quotes: [String: Quote] = [:]
    @Published private(set) var failed = false
    @Published var kind: Kind = .all
    @Published private(set) var found: [Asset] = []

    static let suggested: [Asset] = [
        Asset(symbol: "BTC-USD", name: "Bitcoin", kind: "crypto"),
        Asset(symbol: "ETH-USD", name: "Ethereum", kind: "crypto"),
        Asset(symbol: "SOL-USD", name: "Solana", kind: "crypto"),
        Asset(symbol: "UAH=X", name: "USD → UAH", kind: "currency"),
        Asset(symbol: "EURUAH=X", name: "EUR → UAH", kind: "currency"),
        Asset(symbol: "EURUSD=X", name: "EUR → USD", kind: "currency"),
        Asset(symbol: "AAPL", name: "Apple", kind: "stock"),
        Asset(symbol: "NVDA", name: "NVIDIA", kind: "stock"),
        Asset(symbol: "TSLA", name: "Tesla", kind: "stock"),
        Asset(symbol: "MSFT", name: "Microsoft", kind: "stock"),
        Asset(symbol: "GC=F", name: "Gold", kind: "metal"),
        Asset(symbol: "SI=F", name: "Silver", kind: "metal"),
    ]

    private static let assetsKey = "finance.assets"
    private static let refreshEvery: Duration = .seconds(5 * 60)
    private var poll: Task<Void, Never>?
    private var search: Task<Void, Never>?
    private var fetchedAt: Date?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.assetsKey),
           let stored = try? JSONDecoder().decode([Asset].self, from: data) {
            assets = stored
        } else {
            let first = ["BTC-USD", "ETH-USD", "UAH=X", "EURUAH=X", "AAPL", "GC=F"]
            assets = Self.suggested.filter { first.contains($0.symbol) }
        }
    }

    /// Without the kinds switched off: those are neither shown nor fetched.
    var shown: [Asset] {
        let hidden = ConfigStore.shared.financeHidden
        return hidden.isEmpty ? assets : assets.filter { !hidden.contains($0.kind) }
    }

    var visible: [Asset] {
        kind == .all ? shown : shown.filter { $0.kind == kind.rawValue }
    }

    static let switchable = Kind.allCases.filter { $0 != .all }

    var kinds: [Kind] { Kind.allCases.filter { !ConfigStore.shared.financeHidden.contains($0.rawValue) } }

    func setHidden(_ kind: Kind, _ hidden: Bool) {
        var list = ConfigStore.shared.financeHidden.filter { $0 != kind.rawValue }
        if hidden { list.append(kind.rawValue) }
        ConfigStore.shared.financeHidden = list
        if hidden, self.kind == kind { self.kind = .all }
        if !hidden { Task { await refresh() } }
    }

    // MARK: - Lifecycle

    /// Prices are fetched while something shows them: the tab, a tile, or the
    /// folded notch with a pinned asset.
    func start() {
        guard poll == nil else { return }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.refreshEvery)
            }
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
    }

    func refreshIfStale() {
        if let fetchedAt, Date().timeIntervalSince(fetchedAt) < 60 { return }
        Task { await refresh() }
    }

    func refresh() async {
        let wanted = shown.map(\.symbol)
        guard !wanted.isEmpty else { return }
        var fresh: [String: Quote] = [:]
        await withTaskGroup(of: (String, Quote?).self) { group in
            for symbol in wanted {
                group.addTask { (symbol, try? await Self.quote(symbol)) }
            }
            for await (symbol, quote) in group {
                if let quote { fresh[symbol] = quote }
            }
        }
        failed = fresh.isEmpty
        guard !fresh.isEmpty else { return }
        fetchedAt = Date()
        quotes.merge(fresh) { _, new in new }
    }

    // MARK: - List

    func contains(_ asset: Asset) -> Bool { assets.contains { $0.symbol == asset.symbol } }

    func toggle(_ asset: Asset) {
        if contains(asset) {
            assets.removeAll { $0.symbol == asset.symbol }
        } else {
            assets.append(asset)
            Task {
                if let quote = try? await Self.quote(asset.symbol) { quotes[asset.symbol] = quote }
            }
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(assets), forKey: Self.assetsKey)
    }

    func find(_ text: String) {
        search?.cancel()
        let query = text.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else {
            found = Self.suggested.filter {
                query.isEmpty || ($0.name + $0.symbol).localizedCaseInsensitiveContains(query)
            }
            return
        }
        search = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            let online = (try? await Self.lookup(query)) ?? []
            if Task.isCancelled { return }
            let own = Self.suggested.filter { ($0.name + $0.symbol).localizedCaseInsensitiveContains(query) }
            self?.found = own + online.filter { item in !own.contains { $0.symbol == item.symbol } }
        }
    }

    // MARK: - Network

    private struct Chart: Decodable {
        struct Body: Decodable { let result: [Entry]? }
        struct Entry: Decodable {
            let meta: Meta
            let indicators: Indicators
        }
        struct Meta: Decodable {
            let currency: String?
            let regularMarketPrice: Double?
            let chartPreviousClose: Double?
            let previousClose: Double?
        }
        struct Indicators: Decodable { let quote: [Closes]? }
        struct Closes: Decodable { let close: [Double?]? }
        let chart: Body
    }

    nonisolated private static func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    nonisolated private static func quote(_ symbol: String) async throws -> Quote {
        let path = symbol.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? symbol
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(path)?range=1d&interval=15m")
        else { throw URLError(.badURL) }
        let chart = try JSONDecoder().decode(Chart.self, from: try await get(url))
        guard let entry = chart.chart.result?.first, let price = entry.meta.regularMarketPrice
        else { throw URLError(.cannotParseResponse) }
        let before = entry.meta.chartPreviousClose ?? entry.meta.previousClose ?? price
        let line = (entry.indicators.quote?.first?.close ?? []).compactMap { $0 }
        return Quote(
            price: price,
            change: before > 0 ? (price / before - 1) * 100 : 0,
            currency: entry.meta.currency ?? "USD",
            line: line
        )
    }

    private struct Found: Decodable {
        struct Item: Decodable {
            let symbol: String?
            let shortname: String?
            let longname: String?
            let quoteType: String?
        }
        let quotes: [Item]?
    }

    nonisolated private static func lookup(_ query: String) async throws -> [Asset] {
        var components = URLComponents(string: "https://query1.finance.yahoo.com/v1/finance/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "quotesCount", value: "8"),
            URLQueryItem(name: "newsCount", value: "0"),
        ]
        guard let url = components?.url else { return [] }
        let answer = try JSONDecoder().decode(Found.self, from: try await get(url))
        return (answer.quotes ?? []).compactMap { item in
            guard let symbol = item.symbol else { return nil }
            let kind: String
            switch item.quoteType ?? "" {
            case "CRYPTOCURRENCY": kind = "crypto"
            case "CURRENCY": kind = "currency"
            case "FUTURE": kind = "metal"
            default: kind = "stock"
            }
            return Asset(symbol: symbol, name: item.shortname ?? item.longname ?? symbol, kind: kind)
        }
    }

    // MARK: - Text

    nonisolated static func price(_ quote: Quote) -> String {
        let digits = quote.price >= 1000 ? 0 : (quote.price >= 1 ? 2 : 4)
        let number = quote.price.formatted(.number.precision(.fractionLength(digits)))
        switch quote.currency {
        case "USD": return "$" + number
        case "EUR": return "€" + number
        case "UAH": return number + " ₴"
        default: return number + " " + quote.currency
        }
    }

    nonisolated static func change(_ quote: Quote) -> String {
        let number = abs(quote.change).formatted(.number.precision(.fractionLength(1)))
        return (quote.change >= 0 ? "+" : "−") + number + " %"
    }
}
