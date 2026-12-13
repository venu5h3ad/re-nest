//
//  WeatherModels.swift
//  reNest
//
//  Weather condition types, time-of-day phases, and Open-Meteo API client.
//

import Foundation

nonisolated enum WeatherCondition: String, Codable, Equatable, Sendable {
    case clear
    case partlyCloudy
    case cloudy
    case fog
    case rain
    case thunderstorm
    case snow

    /// Maps a WMO weather interpretation code (0-99) from Open-Meteo.
    init(wmoCode: Int) {
        switch wmoCode {
        case 0:
            self = .clear
        case 1, 2:
            self = .partlyCloudy
        case 3:
            self = .cloudy
        case 45, 48:
            self = .fog
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82:
            self = .rain
        case 71, 73, 75, 77, 85, 86:
            self = .snow
        case 95, 96, 99:
            self = .thunderstorm
        default:
            self = .cloudy
        }
    }

    var displayName: String {
        switch self {
        case .clear: "Clear"
        case .partlyCloudy: "Partly Cloudy"
        case .cloudy: "Overcast"
        case .fog: "Fog"
        case .rain: "Rain"
        case .thunderstorm: "Thunderstorm"
        case .snow: "Snow"
        }
    }
}

nonisolated enum DayPhase: String, Equatable, Sendable {
    case day
    case dawn
    case dusk
    case night
}

nonisolated struct WeatherSnapshot: Equatable, Sendable {
    var temperatureC: Double
    var condition: WeatherCondition
    var cloudCover: Double
    var isDay: Bool
    var sunrise: Date?
    var sunset: Date?
    var locationName: String?
    var fetchedAt: Date

    func temperature(in scale: TemperatureScale) -> Int {
        scale.display(fromCelsius: temperatureC)
    }

    func dayPhase(at date: Date = .now) -> DayPhase {
        let twilightWindow: TimeInterval = 40 * 60
        if let sunrise, abs(date.timeIntervalSince(sunrise)) <= twilightWindow {
            return .dawn
        }
        if let sunset, abs(date.timeIntervalSince(sunset)) <= twilightWindow {
            return .dusk
        }
        if let sunrise, let sunset, sunrise < sunset {
            return (date >= sunrise && date < sunset) ? .day : .night
        }
        return isDay ? .day : .night
    }
}

nonisolated struct SavedLocation: Codable, Equatable, Identifiable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double

    var id: String {
        "\(name)-\(latitude)-\(longitude)"
    }
}

nonisolated enum LocationMode: String, Codable, Equatable, Sendable {
    case automatic
    case manual
}

nonisolated enum WeatherError: LocalizedError, Sendable {
    case invalidURL
    case httpError(Int)
    case missingData

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Couldn't build the weather request."
        case .httpError(let code):
            "Weather service returned status \(code)."
        case .missingData:
            "Weather service returned incomplete data."
        }
    }
}

nonisolated struct OpenMeteoClient: Sendable {
    func fetchWeather(latitude: Double, longitude: Double, locationName: String?) async throws -> WeatherSnapshot {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,cloud_cover,is_day"),
            URLQueryItem(name: "daily", value: "sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        guard let url = components?.url else {
            throw WeatherError.invalidURL
        }

        let request = URLRequest(url: url)
        let (data, http) = try await HTTP.data(for: request)
        guard (200..<300).contains(http.statusCode) else {
            throw WeatherError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
        let current = decoded.current
        let tz = TimeZone(secondsFromGMT: decoded.utcOffsetSeconds) ?? .current
        let sunrise = decoded.daily?.sunrise?.first.flatMap { Self.parseLocalDate($0, timeZone: tz) }
        let sunset = decoded.daily?.sunset?.first.flatMap { Self.parseLocalDate($0, timeZone: tz) }

        return WeatherSnapshot(
            temperatureC: current.temperature2m,
            condition: WeatherCondition(wmoCode: current.weatherCode),
            cloudCover: min(max(current.cloudCover / 100.0, 0), 1),
            isDay: current.isDay != 0,
            sunrise: sunrise,
            sunset: sunset,
            locationName: locationName,
            fetchedAt: .now
        )
    }

    func searchCities(query: String) async throws -> [SavedLocation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url else {
            throw WeatherError.invalidURL
        }

        let request = URLRequest(url: url)
        let (data, http) = try await HTTP.data(for: request)
        guard (200..<300).contains(http.statusCode) else {
            throw WeatherError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
        let results = decoded.results ?? []
        var seen = Set<String>()
        var locations: [SavedLocation] = []
        for item in results {
            let parts = [item.name, item.admin1, item.country]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            var uniqueParts: [String] = []
            for part in parts where !uniqueParts.contains(part) {
                uniqueParts.append(part)
            }
            let display = uniqueParts.joined(separator: ", ")
            guard !display.isEmpty, seen.insert(display).inserted else { continue }
            locations.append(SavedLocation(name: display, latitude: item.latitude, longitude: item.longitude))
        }
        return locations
    }

    private static func parseLocalDate(_ text: String, timeZone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: text)
    }
}

private nonisolated struct ForecastResponse: Decodable {
    let utcOffsetSeconds: Int
    let current: CurrentBlock
    let daily: DailyBlock?

    enum CodingKeys: String, CodingKey {
        case utcOffsetSeconds = "utc_offset_seconds"
        case current
        case daily
    }

    struct CurrentBlock: Decodable {
        let temperature2m: Double
        let weatherCode: Int
        let cloudCover: Double
        let isDay: Int

        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case cloudCover = "cloud_cover"
            case isDay = "is_day"
        }
    }

    struct DailyBlock: Decodable {
        let sunrise: [String]?
        let sunset: [String]?
    }
}

private nonisolated struct GeocodingResponse: Decodable {
    let results: [GeocodingResult]?

    struct GeocodingResult: Decodable {
        let name: String
        let latitude: Double
        let longitude: Double
        let admin1: String?
        let country: String?
    }
}
