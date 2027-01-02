import Foundation

/// Weather for one chosen city from Open-Meteo: free, no key, no location
/// permission — the city is picked by name in Settings.
@MainActor
final class WeatherStore: ObservableObject {
    struct Day: Identifiable, Equatable, Sendable {
        let id: Int
        let date: Date
        let high: Double
        let low: Double
        let code: Int
    }

    struct Place: Identifiable, Equatable, Sendable {
        let id: Int
        let name: String
        let region: String
        let latitude: Double
        let longitude: Double
    }

    @Published private(set) var temperature: Double?
    @Published private(set) var code = 0
    /// Whether the sun is down there now.
    @Published private(set) var isNight = false
    @Published private(set) var days: [Day] = []
    @Published private(set) var places: [Place] = []

    private var poll: Task<Void, Never>?
    private var search: Task<Void, Never>?

    var hasCity: Bool { !ConfigStore.shared.weatherCity.isEmpty }

    func start() {
        guard poll == nil else { return }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(20 * 60))
            }
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
    }

    func choose(_ place: Place) {
        let config = ConfigStore.shared
        config.weatherCity = place.name
        config.weatherLatitude = place.latitude
        config.weatherLongitude = place.longitude
        places = []
        temperature = nil
        days = []
        Task { await refresh() }
    }

    /// No city: nothing is shown and nothing is asked for.
    func forget() {
        let config = ConfigStore.shared
        config.weatherCity = ""
        config.weatherLatitude = 0
        config.weatherLongitude = 0
        places = []
        temperature = nil
        days = []
    }

    func find(_ text: String) {
        search?.cancel()
        let query = text.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else {
            places = []
            return
        }
        search = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            let found = (try? await Self.lookup(query, language: appLanguage)) ?? []
            if Task.isCancelled { return }
            self?.places = found
        }
    }

    private struct Forecast: Decodable, Sendable {
        struct Current: Decodable, Sendable {
            let temperature_2m: Double
            let weather_code: Int
            let is_day: Int?
        }
        struct Daily: Decodable, Sendable {
            let weather_code: [Int?]
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
        }
        let current: Current
        let daily: Daily
    }

    func refresh() async {
        let config = ConfigStore.shared
        guard hasCity else { return }
        let city = config.weatherCity
        let address = "https://api.open-meteo.com/v1/forecast?latitude=\(config.weatherLatitude)"
            + "&longitude=\(config.weatherLongitude)&current=temperature_2m,weather_code,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min&forecast_days=6&timezone=auto"
        guard let url = URL(string: address),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let forecast = try? JSONDecoder().decode(Forecast.self, from: data),
              // Removed or changed while the answer was on its way.
              config.weatherCity == city
        else { return }
        temperature = forecast.current.temperature_2m
        code = forecast.current.weather_code
        isNight = forecast.current.is_day == 0
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var list: [Day] = []
        for index in forecast.daily.weather_code.indices {
            guard index < forecast.daily.temperature_2m_max.count,
                  index < forecast.daily.temperature_2m_min.count,
                  let high = forecast.daily.temperature_2m_max[index],
                  let low = forecast.daily.temperature_2m_min[index],
                  let date = calendar.date(byAdding: .day, value: index, to: today) else { continue }
            list.append(Day(id: index, date: date, high: high, low: low, code: forecast.daily.weather_code[index] ?? 0))
        }
        days = list
    }

    private struct Cities: Decodable {
        struct City: Decodable {
            let id: Int
            let name: String
            let country: String?
            let admin1: String?
            let latitude: Double
            let longitude: Double
        }
        let results: [City]?
    }

    nonisolated private static func lookup(_ query: String, language: String) async throws -> [Place] {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "5"),
            URLQueryItem(name: "language", value: language),
        ]
        guard let url = components?.url else { return [] }
        let (data, _) = try await URLSession.shared.data(from: url)
        let cities = try JSONDecoder().decode(Cities.self, from: data)
        return (cities.results ?? []).map { city in
            Place(
                id: city.id,
                name: city.name,
                region: [city.admin1, city.country].compactMap { $0 }.joined(separator: ", "),
                latitude: city.latitude,
                longitude: city.longitude
            )
        }
    }

    // MARK: - WMO codes

    nonisolated static func symbol(_ code: Int, night: Bool = false) -> String {
        switch code {
        case 0: night ? "moon.stars.fill" : "sun.max.fill"
        case 1, 2: night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    nonisolated static func title(_ code: Int) -> String {
        switch code {
        case 0: localized("Clear Sky")
        case 1, 2: localized("Partly Cloudy")
        case 3: localized("Cloudy")
        case 45, 48: localized("Fog")
        case 51...57: localized("Drizzle")
        case 61...67, 80...82: localized("Rain")
        case 71...77, 85, 86: localized("Snow")
        case 95...99: localized("Thunderstorm")
        default: localized("Cloudy")
        }
    }

    nonisolated static func degrees(_ value: Double) -> String {
        let whole = Int(value.rounded())
        return (whole < 0 ? "−\(-whole)" : "\(whole)") + "°"
    }
}
