//
//  WeatherStore.swift
//  reNest
//
//  The home's location and its current weather, for the "43° & Cloudy" line under the big
//  circle on the home screen. The location is a city you pick, so no location permission is
//  needed. Weather comes from Open-Meteo, which needs no account.
//

import Foundation
import Observation

@MainActor
@Observable
final class WeatherStore {
    private(set) var location: SavedLocation?
    private(set) var snapshot: WeatherSnapshot?

    @ObservationIgnored private let client = OpenMeteoClient()
    private static let key = "weather.location"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(SavedLocation.self, from: data) {
            location = saved
        }
    }

    var scale: TemperatureScale {
        Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
    }

    /// "43° & Cloudy", or nil until there is a location and a reading.
    var summary: String? {
        guard let snapshot else { return nil }
        return "\(snapshot.temperature(in: scale))° & \(snapshot.condition.shortName)"
    }

    func setLocation(_ new: SavedLocation?) {
        location = new
        snapshot = nil
        if let new, let data = try? JSONEncoder().encode(new) {
            UserDefaults.standard.set(data, forKey: Self.key)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.key)
        }
        Task { await refresh() }
    }

    func search(_ query: String) async -> [SavedLocation] {
        (try? await client.searchCities(query: query)) ?? []
    }

    func refresh() async {
        guard let location else { return }
        if let fresh = try? await client.fetchWeather(
            latitude: location.latitude, longitude: location.longitude, locationName: location.name
        ) {
            snapshot = fresh
        }
    }

    /// Keeps the reading fresh while the home screen is showing.
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(15 * 60))
        }
    }
}

extension WeatherCondition {
    /// The short word the old app used: "Cloudy", not "Overcast".
    var shortName: String {
        switch self {
        case .cloudy: "Cloudy"
        default: displayName
        }
    }
}
