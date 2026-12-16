//
//  ThermostatTypes.swift
//  reNest
//
//  What the UI knows about a thermostat, wherever it came from, and the small interface
//  every source (NoLongerEvil server, Homebridge, the demo) implements.
//

import Foundation

nonisolated enum TemperatureScale: String, Sendable, Codable {
    case fahrenheit, celsius

    var range: ClosedRange<Int> {
        self == .fahrenheit ? 50...90 : 10...32
    }

    var symbol: String { self == .fahrenheit ? "°F" : "°C" }

    func display(fromCelsius value: Double) -> Int {
        switch self {
        case .fahrenheit: Int((value * 9 / 5 + 32).rounded())
        case .celsius: Int(value.rounded())
        }
    }

    /// Nest thermostats work in half-degree Celsius steps.
    func celsius(fromDisplay value: Int) -> Double {
        let c = self == .fahrenheit ? (Double(value) - 32) * 5 / 9 : Double(value)
        return (c * 2).rounded() / 2
    }
}

nonisolated struct Thermostat: Identifiable, Equatable, Sendable {
    nonisolated enum Mode: String, CaseIterable, Identifiable, Sendable {
        case heat = "Heat"
        case cool = "Cool"
        case range = "Heat • Cool"
        case off = "Off"

        var id: String { rawValue }
    }

    nonisolated enum Activity: Sendable {
        case heating, cooling, idle, off
    }

    nonisolated enum Source: String, Sendable {
        case demo, noLongerEvil, homebridge
    }

    var id: String
    var name: String
    var source: Source
    var scale: TemperatureScale
    var mode: Mode
    var ambient: Int
    var target: Int
    var low: Int?
    var high: Int?
    var humidity: Int?
    var outdoor: Int?
    var isHeating = false
    var isCooling = false
    var isOnline = true
    /// Eco (the old app's "away" for a thermostat) and the fan running on its own.
    var isEco = false
    var fanOn = false

    /// What the thermostat is doing right now. The device's own heating / cooling flags are used,
    /// but never when they contradict the mode and the numbers (heating while the room is warmer
    /// than the target, cooling while in heat mode), so the color can't get stuck.
    var activity: Activity {
        if mode == .off { return .off }
        let wantsHeat: Bool
        let wantsCool: Bool
        switch mode {
        case .heat: wantsHeat = ambient <= target; wantsCool = false
        case .cool: wantsHeat = false; wantsCool = ambient >= target
        case .range: wantsHeat = ambient <= (low ?? target); wantsCool = ambient >= (high ?? target)
        case .off: wantsHeat = false; wantsCool = false
        }
        if isHeating && wantsHeat { return .heating }
        if isCooling && wantsCool { return .cooling }
        return .idle
    }

    /// Works out heating / cooling from the mode and targets. Used right after a change on the
    /// phone, before the device has had time to report what it is doing.
    mutating func inferActivity() {
        switch mode {
        case .heat:
            isHeating = ambient < target
            isCooling = false
        case .cool:
            isCooling = ambient > target
            isHeating = false
        case .range:
            isHeating = ambient < (low ?? target)
            isCooling = ambient > (high ?? target)
        case .off:
            isHeating = false
            isCooling = false
        }
    }

    /// The dial can only set one target. In heat-cool mode the device has two.
    var isDialLocked: Bool { mode == .range || !isOnline }

    var caption: String {
        if !isOnline { return "OFFLINE" }
        switch activity {
        case .heating: return "HEATING"
        case .cooling: return "COOLING"
        case .idle: return mode == .range ? "HEAT • COOL" : "SET TO"
        case .off: return "OFF"
        }
    }

    /// Replaces the big number when there isn't a single target.
    var centerText: String? {
        guard mode == .range, let low, let high else { return nil }
        return "\(low)–\(high)"
    }

    var summary: String {
        if !isOnline { return "Offline" }
        switch activity {
        case .heating: return "Heating to \(target)° · now \(ambient)°"
        case .cooling: return "Cooling to \(target)° · now \(ambient)°"
        case .idle: return "Set to \(target)° · now \(ambient)°"
        case .off: return "Off · now \(ambient)°"
        }
    }
}

nonisolated protocol ThermostatBackend: Sendable {
    func thermostats() async throws -> [Thermostat]
    func setTarget(_ thermostat: Thermostat, to value: Int) async throws
    func setMode(_ thermostat: Thermostat, to mode: Thermostat.Mode) async throws
    func setEco(_ thermostat: Thermostat, to eco: Bool) async throws
    func setFan(_ thermostat: Thermostat, on: Bool) async throws
}

extension ThermostatBackend {
    func setEco(_ thermostat: Thermostat, to eco: Bool) async throws {
        throw ConnectorError.unexpected("This source can't change Eco.")
    }

    func setFan(_ thermostat: Thermostat, on: Bool) async throws {
        throw ConnectorError.unexpected("This source can't control the fan.")
    }
}

/// One reading of a thermostat, kept so the History screen has something to draw.
struct HistorySample: Identifiable {
    let id = UUID()
    let date: Date
    let ambient: Int
    let target: Int
    let heating: Bool
    let cooling: Bool
}

nonisolated enum ConnectorError: LocalizedError {
    case badAddress
    case insecureAddress
    case unreachable(String)
    case rejected(String)
    case unexpected(String)

    var errorDescription: String? {
        switch self {
        case .badAddress:
            "That address doesn't look right."
        case .insecureAddress:
            "iOS only allows plain http to devices on your home network (like 192.168.x.x). Use https, or the server's local address."
        case .unreachable(let detail):
            "Couldn't reach the server. \(detail)"
        case .rejected(let detail):
            detail
        case .unexpected(let detail):
            "The server sent something reNest didn't understand. \(detail)"
        }
    }
}

/// Small shared helper so both backends talk HTTP the same way.
nonisolated enum HTTP {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ConnectorError.unexpected("No HTTP response.")
            }
            return (data, http)
        } catch let error as ConnectorError {
            throw error
        } catch {
            throw ConnectorError.unreachable(error.localizedDescription)
        }
    }

    static func serverMessage(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (object["error"] as? String) ?? (object["message"] as? String)
    }
}
