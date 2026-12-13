//
//  SecureAPI.swift
//  reNest
//
//  Minimal client for the local REST + SSE API served by nest-secure-resurrection
//  (default port 8420, bearer-token auth). Endpoints used:
//
//    GET  /api/v1/health            (no auth)
//    GET  /api/v1/status
//    POST /api/v1/command/arm       { mode, pin? }
//    POST /api/v1/command/disarm    { pin }
//    GET  /api/v1/events            (server-sent events: state, arm_change, alarm)
//

import Foundation

// MARK: - Config & addresses

nonisolated struct ServerConfig: Equatable, Sendable {
    var baseURL: String
    var token: String
    var homeName: String
}

nonisolated struct Pairing: Equatable, Sendable {
    let address: String
    let token: String
    let name: String
}

nonisolated enum ServerURL {
    static let defaultPort = 8420

    /// Turns whatever a person typed into a full base URL.
    /// Local addresses default to plain http on the server's port; anything else defaults to https.
    static func normalize(_ raw: String, defaultPort: Int = ServerURL.defaultPort) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty else { return "" }

        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return text }

        if isPrivateHost(text) {
            if !text.contains(":") { text += ":\(defaultPort)" }
            return "http://" + text
        }
        return "https://" + text
    }

    /// Private-network addresses where iOS allows plain http (with Allows Local Networking enabled).
    /// Tailscale/CGNAT (100.64.0.0/10) is deliberately *not* private here: iOS blocks http to it.
    static func isPrivateHost(_ value: String) -> Bool {
        var host = value.lowercased()
        if let range = host.range(of: "://") { host = String(host[range.upperBound...]) }
        if let slash = host.firstIndex(of: "/") { host = String(host[..<slash]) }
        if let colon = host.firstIndex(of: ":") { host = String(host[..<colon]) }

        if host == "localhost" || host.hasSuffix(".local") { return true }

        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else { return false }
        return octets[0] == 10
            || octets[0] == 127
            || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
            || (octets[0] == 169 && octets[1] == 254)
    }

    static func isAllowed(_ base: String) -> Bool {
        let lower = base.lowercased()
        if lower.hasPrefix("https://") { return true }
        return lower.hasPrefix("http://") && isPrivateHost(base)
    }

    /// Understands the server's `nsr://connect?url=…&token=…&name=…` pairing link, and the
    /// setup-page link `http://host:8420/#token=…`.
    static func parsePairing(_ text: String) -> Pairing? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: trimmed), let scheme = parts.scheme?.lowercased() else { return nil }

        if scheme == "nsr" {
            let items = parts.queryItems ?? []
            guard let address = items.first(where: { $0.name == "url" })?.value,
                  let token = items.first(where: { $0.name == "token" })?.value,
                  !address.isEmpty, !token.isEmpty else { return nil }
            let name = items.first(where: { $0.name == "name" })?.value ?? "Home"
            return Pairing(address: address, token: token, name: name.isEmpty ? "Home" : name)
        }

        if scheme == "http" || scheme == "https",
           let host = parts.host,
           let fragment = parts.fragment,
           let token = fragmentValue("token", in: fragment) {
            var base = "\(scheme)://\(host)"
            if let port = parts.port { base += ":\(port)" }
            return Pairing(address: base, token: token, name: "Home")
        }
        return nil
    }

    private static func fragmentValue(_ key: String, in fragment: String) -> String? {
        for pair in fragment.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2, kv[0] == key else { continue }
            let raw = String(kv[1])
            return raw.removingPercentEncoding ?? raw
        }
        return nil
    }
}

// MARK: - Errors

nonisolated enum SecureAPIError: LocalizedError, Equatable {
    case invalidAddress
    case insecureAddress
    case unauthorized
    case atsBlocked
    case server(Int, String)
    case unreadable(String)
    case unreachable(String)

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            "That server address doesn't look right."
        case .insecureAddress:
            "Use an https:// address unless the server is on your home network (for example 192.168.1.50). iOS only allows plain http to local addresses."
        case .unauthorized:
            "The server didn't accept that access key."
        case .atsBlocked:
            "iOS blocked a plain-http connection. In Xcode, open the reNest target's Info tab and add App Transport Security Settings > Allows Local Networking = YES (see the README), or use an https:// address."
        case .server(let code, let message):
            message.isEmpty ? "The server answered with HTTP \(code)." : message
        case .unreadable(let why):
            "Couldn't read the server's reply (\(why))."
        case .unreachable(let why):
            "Couldn't reach the server (\(why)). Check that your phone is on the same Wi-Fi and that Local Network access is allowed for reNest in Settings."
        }
    }
}

nonisolated enum SecureEvent: Sendable {
    case connected
    case state(GuardStatus)
    case alarm(AlarmPayload)
}

// MARK: - Server-sent events

nonisolated struct SSEParser {
    private var event = "message"

    /// Feed one line at a time. Returns a frame as soon as a `data:` line arrives
    /// (the server sends each payload as a single JSON line), so it works even if the
    /// line sequence drops the blank separator lines.
    mutating func feed(_ rawLine: String) -> (event: String, data: String)? {
        let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
        if line.isEmpty {
            event = "message"
            return nil
        }
        if line.hasPrefix(":") { return nil }
        if line.hasPrefix("event:") {
            event = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            return nil
        }
        if line.hasPrefix("data:") {
            var payload = String(line.dropFirst(5))
            if payload.hasPrefix(" ") { payload.removeFirst() }
            let frame = (event: event, data: payload)
            event = "message"
            return frame
        }
        return nil
    }
}

// MARK: - Client

nonisolated private struct ErrorBody: Decodable {
    let error: String?
    let detail: String?
}

nonisolated private struct ArmBody: Encodable {
    let mode: String
    let pin: String?
}

nonisolated private struct DisarmBody: Encodable {
    let pin: String
}

nonisolated struct SecureAPI: Sendable {
    private let session: URLSession
    private let streamSession: URLSession

    init() {
        let regular = URLSessionConfiguration.default
        regular.timeoutIntervalForRequest = 15
        regular.timeoutIntervalForResource = 30
        session = URLSession(configuration: regular)

        let stream = URLSessionConfiguration.default
        stream.timeoutIntervalForRequest = 300
        stream.timeoutIntervalForResource = 60 * 60 * 24
        stream.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        streamSession = URLSession(configuration: stream)
    }

    // MARK: Reads

    func health(baseURL: String) async throws -> HealthResponse {
        let base = try validatedBase(baseURL)
        guard let url = URL(string: base + "/api/v1/health") else { throw SecureAPIError.invalidAddress }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        return try await send(req)
    }

    func status(_ config: ServerConfig) async throws -> GuardStatus {
        let req = try request(config, path: "/api/v1/status", method: "GET")
        return try await send(req)
    }

    // MARK: Commands

    func arm(_ config: ServerConfig, mode: ArmMode, pin: String?) async throws -> CommandResult {
        let req = try jsonRequest(config, path: "/api/v1/command/arm", method: "POST", body: ArmBody(mode: mode.rawValue, pin: pin))
        return try await send(req)
    }

    func disarm(_ config: ServerConfig, pin: String) async throws -> CommandResult {
        let req = try jsonRequest(config, path: "/api/v1/command/disarm", method: "POST", body: DisarmBody(pin: pin))
        return try await send(req)
    }

    // MARK: Live events

    func events(_ config: ServerConfig) -> AsyncThrowingStream<SecureEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = try request(config, path: "/api/v1/events", method: "GET")
                    req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    let (bytes, response) = try await streamSession.bytes(for: req)
                    guard let http = response as? HTTPURLResponse else {
                        throw SecureAPIError.unreadable("no HTTP response")
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        if http.statusCode == 401 || http.statusCode == 403 { throw SecureAPIError.unauthorized }
                        throw SecureAPIError.server(http.statusCode, "")
                    }
                    continuation.yield(.connected)

                    var parser = SSEParser()
                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        guard let frame = parser.feed(line), let data = frame.data.data(using: .utf8) else { continue }
                        switch frame.event {
                        case "state", "arm_change":
                            if let status = try? decoder.decode(GuardStatus.self, from: data) {
                                continuation.yield(.state(status))
                            }
                        case "alarm":
                            if let alarm = try? decoder.decode(AlarmPayload.self, from: data) {
                                continuation.yield(.alarm(alarm))
                            }
                        default:
                            break
                        }
                    }
                    continuation.finish()
                } catch let error as URLError {
                    continuation.finish(throwing: Self.map(error))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Plumbing

    private func validatedBase(_ raw: String) throws -> String {
        let base = ServerURL.normalize(raw)
        guard !base.isEmpty, URL(string: base)?.host != nil else { throw SecureAPIError.invalidAddress }
        guard ServerURL.isAllowed(base) else { throw SecureAPIError.insecureAddress }
        return base
    }

    private func request(_ config: ServerConfig, path: String, method: String) throws -> URLRequest {
        let base = try validatedBase(config.baseURL)
        guard let url = URL(string: base + path) else { throw SecureAPIError.invalidAddress }
        var req = URLRequest(url: url)
        req.httpMethod = method
        let token = config.token.trimmingCharacters(in: .whitespacesAndNewlines)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return req
    }

    private func jsonRequest<Body: Encodable>(_ config: ServerConfig, path: String, method: String, body: Body) throws -> URLRequest {
        var req = try request(config, path: path, method: method)
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let data = try await perform(req)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw SecureAPIError.unreadable(error.localizedDescription)
        }
    }

    private func perform(_ req: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw SecureAPIError.unreadable("no HTTP response")
            }
            switch http.statusCode {
            case 200..<300:
                return data
            case 401, 403:
                throw SecureAPIError.unauthorized
            default:
                throw SecureAPIError.server(http.statusCode, Self.message(from: data))
            }
        } catch let error as URLError {
            throw Self.map(error)
        }
    }

    private static func message(from data: Data) -> String {
        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data),
           let text = body.error ?? body.detail, !text.isEmpty {
            return text
        }
        let raw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(raw.prefix(140))
    }

    private static func map(_ error: URLError) -> Error {
        switch error.code {
        case .cancelled:
            return CancellationError()
        case .appTransportSecurityRequiresSecureConnection:
            return SecureAPIError.atsBlocked
        case .timedOut:
            return SecureAPIError.unreachable("timed out")
        case .notConnectedToInternet:
            return SecureAPIError.unreachable("no network connection")
        case .cannotConnectToHost, .cannotFindHost:
            return SecureAPIError.unreachable("connection refused or host not found")
        default:
            return SecureAPIError.unreachable(error.localizedDescription)
        }
    }
}
