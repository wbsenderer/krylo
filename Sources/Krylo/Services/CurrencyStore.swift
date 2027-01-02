import AppKit
import Foundation

/// Live exchange rates from [fawazahmed0/exchange-api](https://github.com/fawazahmed0/exchange-api).
///
/// The CDN is the primary host; Cloudflare Pages is the documented fallback.
/// Rates land once a day upstream, so this store refreshes every hour and when
/// its tab is opened.
@MainActor
final class CurrencyStore: ObservableObject {
    struct Currency: Identifiable, Hashable {
        let code: String
        let name: String
        var id: String { code }
        var displayCode: String { code.uppercased() }
    }

    @Published private(set) var currencies: [Currency] = []
    /// One dollar buys this many of the key, a lowercase code. Every other
    /// pair follows from these.
    @Published private(set) var rates: [String: Double] = [:]
    @Published private(set) var failure: String?
    /// What was typed into each converter, by its place.
    @Published var amounts: [Int: String] = [:]

    private var timer: Timer?
    private let refreshInterval: TimeInterval = 60 * 60
    /// Own session rather than `URLSession.shared`: jsDelivr sends
    /// `max-age=604800` on these files, and the shared cache would keep
    /// serving yesterday's rates for a week no matter how often we "refresh".
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    private static let primaryHost = "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1"
    private static let fallbackHost = "https://latest.currency-api.pages.dev/v1"

    // MARK: - Lifecycle

    func start() {
        Task { await refresh() }
        timer?.invalidate()
        let timer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        // Common Mode, not just the default one: while a tracking loop or a
        // scroll is running the default mode pauses, and a currency refresh
        // queued for "in an hour" would quietly slip past.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Opening the tab always asks the network again. Skipping when a table is
    /// already in memory is what made yesterday's rates look permanent: the
    /// timer alone is not enough if the app was quit overnight.
    func refreshIfNeeded() {
        Task { await refresh() }
    }

    // MARK: - List

    func filtered(query: String) -> [Currency] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return currencies }
        return currencies.filter {
            $0.code.contains(q) || $0.name.lowercased().contains(q)
        }
    }

    func name(for code: String) -> String {
        currencies.first { $0.code == code }?.name ?? code.uppercased()
    }

    // MARK: - Networking

    private func refresh() async {
        do {
            if currencies.isEmpty { try await loadCurrencies() }
            try await loadRates()
            failure = nil
        } catch {
            // Keep whatever rates we already have; only surface the error when
            // there is nothing to convert with.
            if rates.isEmpty { failure = error.localizedDescription }
        }
    }

    private func loadCurrencies() async throws {
        let data = try await fetch("currencies.min.json")
        let decoded = try JSONDecoder().decode([String: String].self, from: data)
        currencies = decoded
            .map { Currency(code: $0.key.lowercased(), name: $0.value.isEmpty ? $0.key.uppercased() : $0.value) }
            .sorted {
                if $0.code == $1.code { return false }
                // Everyday fiat first, then the long tail alphabetically.
                let a = Self.pinboard.contains($0.code)
                let b = Self.pinboard.contains($1.code)
                if a != b { return a && !b }
                if a, b {
                    return Self.pinboard.firstIndex(of: $0.code)! < Self.pinboard.firstIndex(of: $1.code)!
                }
                return $0.code < $1.code
            }
    }

    private func loadRates() async throws {
        let data = try await fetch("currencies/usd.min.json")
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let table = object?["usd"] as? [String: Any] ?? [:]
        var parsed = table.compactMapValues { ($0 as? NSNumber)?.doubleValue }
        parsed["usd"] = 1
        rates = parsed
    }

    /// Tries the jsDelivr CDN first, then the Cloudflare Pages mirror the
    /// upstream README asks every client to keep as a fallback.
    private func fetch(_ endpoint: String) async throws -> Data {
        var lastError: Error?
        for host in [Self.primaryHost, Self.fallbackHost] {
            guard let url = URL(string: "\(host)/\(endpoint)") else { continue }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            request.setValue("no-cache", forHTTPHeaderField: "Pragma")
            do {
                let (data, response) = try await session.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                return data
            } catch {
                lastError = error
            }
        }
        throw lastError ?? URLError(.cannotConnectToHost)
    }

    // MARK: - Conversion

    /// What `text` of one currency is in another; nil without rates or a
    /// number.
    func convert(_ text: String, from: String, to: String) -> String? {
        guard let amount = Self.parse(text), let rate = Self.rate(from, to, in: rates) else { return nil }
        return Self.format(amount * rate)
    }

    nonisolated static func rate(_ from: String, _ to: String, in rates: [String: Double]) -> Double? {
        guard let a = rates[from], let b = rates[to], a > 0 else { return nil }
        return b / a
    }

    /// Currencies people actually reach for, pinned to the top of the picker.
    private static let pinboard: [String] = [
        "usd", "eur", "rub", "gbp", "cny", "jpy", "chf", "try", "kzt", "uah",
        "byn", "pln", "aed", "btc", "eth", "usdt",
    ]

    /// Accepts both "1 234,56" and "1234.56". Empty and lone separators are
    /// not numbers — the other field stays put so a mid-edit "1." does not
    /// wipe the result.
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var normalized = trimmed
            .replacingOccurrences(of: "\u{00a0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        if normalized.contains(","), normalized.contains(".") {
            // "1,234.56" vs "1.234,56" — the rightmost separator is decimal.
            if let lastComma = normalized.lastIndex(of: ","),
               let lastDot = normalized.lastIndex(of: ".") {
                if lastComma > lastDot {
                    normalized = normalized.replacingOccurrences(of: ".", with: "")
                    normalized = normalized.replacingOccurrences(of: ",", with: ".")
                } else {
                    normalized = normalized.replacingOccurrences(of: ",", with: "")
                }
            }
        } else {
            normalized = normalized.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    /// Compact enough for the panel: whole numbers stay whole, fiat keeps a
    /// couple of decimals, tiny crypto rates keep more.
    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        let abs = abs(value)
        let fraction: Int
        if abs >= 1000 { fraction = 2 }
        else if abs >= 1 { fraction = 2 }
        else if abs >= 0.01 { fraction = 4 }
        else if abs >= 0.0001 { fraction = 6 }
        else { fraction = 8 }

        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = fraction
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
