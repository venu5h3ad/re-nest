//
//  NLEBackend.swift
//  reNest
//
//  Talks to a NoLongerEvil self-hosted server (github.com/codykociemba/NoLongerEvil-SelfHosted).
//  That server stands in for Nest's retired cloud for Gen 1 and Gen 2 Learning
//  Thermostats that have been flashed with NoLongerEvil firmware.
//
//  Control API (default port 8082):
//    GET  /api/devices                      -> { devices: [ … ] }
//    POST /command {serial, command, value} -> set_temperature (°C), set_mode, set_away, set_fan
//  If the server has CONTROL_AUTH on, an API key from its Account page goes in as a Bearer token.
//

import Foundation

nonisolated struct NLEBackend: ThermostatBackend {
    static let defaultPort = 8082

    let baseURL: String
    let apiKey: String?

    // MARK: Wire format (every field optional: the server omits what the device hasn't reported)

    private struct DevicesResponse: Decodable {
        var devices: [Device]
    }

    private struct Device: Decodable {
        var serial: String
        var name: String?
        var is_available: Bool?
        var is_online: Bool?
        var current_temperature: Double?
        var target_temperature: Double?
        var target_temperature_high: Double?
        var target_temperature_low: Double?
        var humidity: Double?
        var mode: String?
        var temperature_scale: String?
        var hvac: HVAC?
        var away: Bool?
        var fan_timer_active: Bool?

        struct HVAC: Decodable {
            var heater: Bool?
            var heat_x2: Bool?
            var heat_x3: Bool?
            var aux_heat: Bool?
            var ac: Bool?
            var cool_x2: Bool?
            var cool_x3: Bool?
        }
    }

    // MARK: ThermostatBackend

    func thermostats() async throws -> [Thermostat] {
        var request = try makeRequest(path: "/api/devices")
        request.httpMethod = "GET"
        let (data, response) = try await HTTP.data(for: request)
        try check(response, data)

        let decoded: DevicesResponse
        do {
            decoded = try JSONDecoder().decode(DevicesResponse.self, from: data)
        } catch {
            throw ConnectorError.unexpected("This doesn't look like a NoLongerEvil control server.")
        }
        return decoded.devices.map(Self.thermostat(from:))
    }

    func setTarget(_ thermostat: Thermostat, to value: Int) async throws {
        try await command(serial: thermostat.id, name: "set_temperature", value: thermostat.scale.celsius(fromDisplay: value))
    }

    func setMode(_ thermostat: Thermostat, to mode: Thermostat.Mode) async throws {
        let wire: String
        switch mode {
        case .heat: wire = "heat"
        case .cool: wire = "cool"
        case .range: wire = "heat-cool"
        case .off: wire = "off"
        }
        try await command(serial: thermostat.id, name: "set_mode", value: wire)
    }

    func setEco(_ thermostat: Thermostat, to eco: Bool) async throws {
        try await command(serial: thermostat.id, name: "set_away", value: eco)
    }

    func setFan(_ thermostat: Thermostat, on: Bool) async throws {
        try await command(serial: thermostat.id, name: "set_fan", value: on ? "on" : "auto")
    }

    /// Home/Away for a thermostat. Best effort: the server decides what away means for it.
    func setAway(serial: String, away: Bool) async throws {
        try await command(serial: serial, name: "set_away", value: away)
    }

    /// Used by setup to prove the address (and key) work before saving them.
    func health() async throws {
        var request = try makeRequest(path: "/health")
        request.httpMethod = "GET"
        let (data, response) = try await HTTP.data(for: request)
        try check(response, data)
    }

    // MARK: Internals

    private func command(serial: String, name: String, value: Any) async throws {
        var request = try makeRequest(path: "/command")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "serial": serial, "command": name, "value": value
        ])
        let (data, response) = try await HTTP.data(for: request)
        try check(response, data)
    }

    private func makeRequest(path: String) throws -> URLRequest {
        guard !baseURL.isEmpty, let url = URL(string: baseURL + path) else { throw ConnectorError.badAddress }
        guard ServerURL.isAllowed(baseURL) else { throw ConnectorError.insecureAddress }
        var request = URLRequest(url: url)
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func check(_ response: HTTPURLResponse, _ data: Data) throws {
        switch response.statusCode {
        case 200..<300: return
        case 401, 403:
            throw ConnectorError.rejected("The server wants a login. Create an API key on its Account page and enter it here.")
        default:
            throw ConnectorError.rejected(HTTP.serverMessage(data) ?? "The server answered with status \(response.statusCode).")
        }
    }

    private static func thermostat(from device: Device) -> Thermostat {
        let scale: TemperatureScale = device.temperature_scale?.uppercased() == "F" ? .fahrenheit : .celsius
        let mode: Thermostat.Mode
        switch device.mode?.lowercased() {
        case "heat": mode = .heat
        case "cool": mode = .cool
        case "range", "heat-cool", "heat_cool", "auto": mode = .range
        default: mode = .off
        }

        func shown(_ celsius: Double?) -> Int? { celsius.map { scale.display(fromCelsius: $0) } }
        let ambient = shown(device.current_temperature) ?? scale.range.lowerBound
        let target = shown(device.target_temperature) ?? ambient

        let hvac = device.hvac
        let heating = (hvac?.heater ?? false) || (hvac?.heat_x2 ?? false) || (hvac?.heat_x3 ?? false) || (hvac?.aux_heat ?? false)
        let cooling = (hvac?.ac ?? false) || (hvac?.cool_x2 ?? false) || (hvac?.cool_x3 ?? false)

        var thermostat = Thermostat(
            id: device.serial,
            name: (device.name?.isEmpty == false ? device.name : nil) ?? "Thermostat",
            source: .noLongerEvil,
            scale: scale,
            mode: mode,
            ambient: ambient,
            target: target
        )
        thermostat.low = shown(device.target_temperature_low)
        thermostat.high = shown(device.target_temperature_high)
        thermostat.humidity = device.humidity.map { Int($0.rounded()) }
        thermostat.isHeating = heating
        thermostat.isCooling = cooling
        thermostat.isOnline = device.is_available ?? device.is_online ?? true
        thermostat.isEco = device.away ?? false
        thermostat.fanOn = device.fan_timer_active ?? false
        return thermostat
    }
}
