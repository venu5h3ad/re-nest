//
//  HomebridgeBackend.swift
//  reNest
//
//  Reaches Nest devices through Homebridge, using the homebridge-nest-accfactory plugin
//  (github.com/n0rt0nthec4t/homebridge-nest-accfactory). Accfactory is the part that
//  signs in to your Google/Nest account and speaks Nest's cloud protocol, and it needs
//  Node.js, so it can't run inside an iPhone app. Instead it runs in your Homebridge,
//  and reNest talks to Homebridge's own web API:
//
//    POST /api/auth/login {username,password}  -> { access_token }
//    POST /api/auth/noauth                     -> { access_token }   (when UI auth is off)
//    GET  /api/accessories                     -> HomeKit services with their values
//    PUT  /api/accessories/{uniqueId} {characteristicType, value}
//
//  Homebridge must be running in insecure mode (`-I`) for the accessories API to work.
//  Any HomeKit thermostat that Homebridge exposes is picked up, not just Nest ones.
//  HomeKit uses Celsius on the wire.
//

import Foundation

nonisolated actor HomebridgeSession {
    private var token: String?

    func validToken(login: @Sendable () async throws -> String) async throws -> String {
        if let token { return token }
        let fresh = try await login()
        token = fresh
        return fresh
    }

    func invalidate() { token = nil }
}

nonisolated struct HomebridgeBackend: ThermostatBackend {
    let baseURL: String
    let username: String
    let password: String
    let session = HomebridgeSession()

    // MARK: Wire format

    private struct TokenResponse: Decodable {
        var access_token: String
    }

    private struct Service: Decodable {
        var uniqueId: String
        var type: String?
        var humanType: String?
        var serviceName: String?
        var values: [String: Scalar]?
    }

    /// Characteristic values are numbers, booleans or strings.
    private enum Scalar: Decodable {
        case number(Double), bool(Bool), text(String), other

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Double.self) {
                self = .number(value)
            } else if let value = try? container.decode(String.self) {
                self = .text(value)
            } else {
                self = .other
            }
        }

        var double: Double? {
            if case .number(let value) = self { return value }
            return nil
        }
    }

    // MARK: ThermostatBackend

    func thermostats() async throws -> [Thermostat] {
        let data = try await send(path: "/api/accessories", method: "GET", body: nil)
        let services: [Service]
        do {
            services = try JSONDecoder().decode([Service].self, from: data)
        } catch {
            throw ConnectorError.unexpected("This doesn't look like Homebridge's accessory list.")
        }
        return services
            .filter { ($0.type ?? $0.humanType) == "Thermostat" }
            .compactMap(Self.thermostat(from:))
    }

    func setTarget(_ thermostat: Thermostat, to value: Int) async throws {
        try await set(thermostat.id, "TargetTemperature", thermostat.scale.celsius(fromDisplay: value))
    }

    func setMode(_ thermostat: Thermostat, to mode: Thermostat.Mode) async throws {
        let state: Int
        switch mode {
        case .off: state = 0
        case .heat: state = 1
        case .cool: state = 2
        case .range: state = 3
        }
        try await set(thermostat.id, "TargetHeatingCoolingState", state)
    }

    /// Used by setup: signs in and returns how many thermostats were found.
    func verify() async throws -> Int {
        try await thermostats().count
    }

    // MARK: Internals

    private func set(_ uniqueId: String, _ characteristic: String, _ value: Any) async throws {
        let encoded = uniqueId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? uniqueId
        let body = try JSONSerialization.data(withJSONObject: ["characteristicType": characteristic, "value": value])
        _ = try await send(path: "/api/accessories/\(encoded)", method: "PUT", body: body)
    }

    private func send(path: String, method: String, body: Data?, retrying: Bool = true) async throws -> Data {
        let token = try await session.validToken(login: login)
        var request = try makeRequest(path: path)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await HTTP.data(for: request)
        switch response.statusCode {
        case 200..<300:
            return data
        case 401 where retrying:
            await session.invalidate()
            return try await send(path: path, method: method, body: body, retrying: false)
        case 401, 403:
            throw ConnectorError.rejected("Homebridge didn't accept the sign-in.")
        case 400:
            throw ConnectorError.rejected(HTTP.serverMessage(data) ?? "Homebridge must be running in insecure mode (-I) for reNest to see accessories.")
        default:
            throw ConnectorError.rejected(HTTP.serverMessage(data) ?? "Homebridge answered with status \(response.statusCode).")
        }
    }

    private func login() async throws -> String {
        var request = try makeRequest(path: username.isEmpty ? "/api/auth/noauth" : "/api/auth/login")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["username": username, "password": password])
        let (data, response) = try await HTTP.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 401 || response.statusCode == 403 {
                throw ConnectorError.rejected("Homebridge didn't accept that username and password.")
            }
            throw ConnectorError.rejected(HTTP.serverMessage(data) ?? "Homebridge answered with status \(response.statusCode).")
        }
        guard let token = try? JSONDecoder().decode(TokenResponse.self, from: data).access_token else {
            throw ConnectorError.unexpected("Homebridge didn't return a sign-in token.")
        }
        return token
    }

    private func makeRequest(path: String) throws -> URLRequest {
        guard !baseURL.isEmpty, let url = URL(string: baseURL + path) else { throw ConnectorError.badAddress }
        guard ServerURL.isAllowed(baseURL) else { throw ConnectorError.insecureAddress }
        return URLRequest(url: url)
    }

    private static func thermostat(from service: Service) -> Thermostat? {
        guard let values = service.values else { return nil }
        guard let currentC = values["CurrentTemperature"]?.double else { return nil }
        let targetC = values["TargetTemperature"]?.double ?? currentC

        // HomeKit: TemperatureDisplayUnits 0 = Celsius, 1 = Fahrenheit.
        let scale: TemperatureScale = values["TemperatureDisplayUnits"]?.double == 1 ? .fahrenheit : .celsius

        let mode: Thermostat.Mode
        switch Int(values["TargetHeatingCoolingState"]?.double ?? 0) {
        case 1: mode = .heat
        case 2: mode = .cool
        case 3: mode = .range
        default: mode = .off
        }
        let current = Int(values["CurrentHeatingCoolingState"]?.double ?? 0)

        var thermostat = Thermostat(
            id: service.uniqueId,
            name: service.serviceName ?? "Thermostat",
            source: .homebridge,
            scale: scale,
            mode: mode,
            ambient: scale.display(fromCelsius: currentC),
            target: scale.display(fromCelsius: targetC)
        )
        thermostat.low = values["HeatingThresholdTemperature"]?.double.map { scale.display(fromCelsius: $0) }
        thermostat.high = values["CoolingThresholdTemperature"]?.double.map { scale.display(fromCelsius: $0) }
        thermostat.humidity = values["CurrentRelativeHumidity"]?.double.map { Int($0.rounded()) }
        thermostat.isHeating = current == 1
        thermostat.isCooling = current == 2
        return thermostat
    }
}
