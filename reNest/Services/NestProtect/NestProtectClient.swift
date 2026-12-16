//
//  NestProtectClient.swift
//  reNest
//
//  Reads Nest Protect smoke / CO alarms from your Google account the same way the Home
//  Assistant "Nest Protect" integration and Nest Accfactory do. It uses Nest's own web service
//  (home.nest.com), which isn't an official API and could change or stop working.
//
//  Sign-in is three steps:
//    1. Your Google "issue_token" URL + browser cookie  ->  a short-lived Google access token
//    2. That token + an API key                         ->  a Nest JWT
//    3. The JWT                                         ->  a Nest session, then `app_launch`
//       with the "topaz" (Protect) and "where" (room name) buckets.
//  The cookie is as powerful as being signed in to your Google account in that browser, so it is
//  only kept in the iPhone Keychain and only ever sent to accounts.google.com.
//

import Foundation

nonisolated struct NestProtectCredentials: Sendable, Equatable {
    var issueToken: String
    var cookie: String
    var apiKey: String
}

nonisolated enum NestProtectError: LocalizedError {
    case invalidIssueToken
    case http(Int, String)
    case unexpected(String)

    var errorDescription: String? {
        switch self {
        case .invalidIssueToken:
            "The issue_token must be the full https://accounts.google.com/… address copied from the browser."
        case .http(let code, let stage):
            if code == 400 || code == 401 || code == 403 {
                "Google or Nest refused the \(stage) (\(code)). The cookie or API key may have expired, so copy them again."
            } else {
                "The \(stage) failed (HTTP \(code))."
            }
        case .unexpected(let text):
            text
        }
    }
}

nonisolated struct NestAccountSnapshot: Sendable {
    var protects: [ProtectDevice] = []
    var sensors: [TempSensor] = []
}

nonisolated struct NestProtectClient: Sendable {
    let credentials: NestProtectCredentials

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.2 Safari/605.1.15"

    func fetch() async throws -> NestAccountSnapshot {
        let google = try await googleAccessToken()
        let jwt = try await nestJWT(googleToken: google)
        let session = try await nestSession(jwt: jwt)
        return try await protects(session: session)
    }

    // MARK: Steps

    private func googleAccessToken() async throws -> String {
        guard let url = URL(string: credentials.issueToken.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host == "accounts.google.com" else {
            throw NestProtectError.invalidIssueToken
        }
        var request = URLRequest(url: url)
        request.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("XmlHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.setValue("https://accounts.google.com/o/oauth2/iframe", forHTTPHeaderField: "Referer")
        request.setValue(credentials.cookie.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "Cookie")
        let body = try await json(request, stage: "Google sign-in")
        guard let token = body["access_token"] as? String, !token.isEmpty else {
            throw NestProtectError.unexpected("Google didn't return a token. Copy the issue_token and cookie again.")
        }
        return token
    }

    private func nestJWT(googleToken: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://nestauthproxyservice-pa.googleapis.com/v1/issue_jwt")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(googleToken)", forHTTPHeaderField: "Authorization")
        request.setValue(credentials.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://home.nest.com", forHTTPHeaderField: "Referer")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let payload: [String: Any] = [
            "embed_google_oauth_access_token": true,
            "expire_after": "3600s",
            "google_oauth_access_token": googleToken,
            "policy_id": "authproxy-oauth-policy",
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let body = try await json(request, stage: "Nest sign-in")
        guard let jwt = body["jwt"] as? String, !jwt.isEmpty else {
            throw NestProtectError.unexpected("Nest didn't return a token. Check the API key.")
        }
        return jwt
    }

    private struct Session {
        let base: String
        let userID: String
        let token: String
    }

    private func nestSession(jwt: String) async throws -> Session {
        var request = URLRequest(url: URL(string: "https://home.nest.com/session")!)
        request.setValue("Basic \(jwt)", forHTTPHeaderField: "Authorization")
        request.setValue("https://home.nest.com", forHTTPHeaderField: "Referer")
        request.setValue("G_ENABLED_IDPS=google; eu_cookie_accepted=1; viewer-volume=0.5; cztoken=\(jwt)", forHTTPHeaderField: "Cookie")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let body = try await json(request, stage: "Nest session")
        guard let userID = body["userid"] as? String, let token = body["access_token"] as? String else {
            throw NestProtectError.unexpected("Nest didn't start a session for this account.")
        }
        let urls = body["urls"] as? [String: Any]
        let base = (urls?["rest_url"] as? String) ?? (urls?["transport_url"] as? String) ?? "https://home.nest.com"
        return Session(base: base.hasSuffix("/") ? String(base.dropLast()) : base, userID: userID, token: token)
    }

    private func protects(session: Session) async throws -> NestAccountSnapshot {
        guard let url = URL(string: "\(session.base)/api/0.1/user/\(session.userID)/app_launch") else {
            throw NestProtectError.unexpected("Nest sent an address reNest can't use.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Basic \(session.token)", forHTTPHeaderField: "Authorization")
        request.setValue(session.userID, forHTTPHeaderField: "X-nl-user-id")
        request.setValue("1", forHTTPHeaderField: "X-nl-protocol-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://home.nest.com", forHTTPHeaderField: "Referer")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let payload: [String: Any] = ["known_bucket_types": ["topaz", "kryptonite", "where"], "known_bucket_versions": [Any]()]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let body = try await json(request, stage: "Nest device list")
        let buckets = body["updated_buckets"] as? [[String: Any]] ?? []
        return NestAccountSnapshot(protects: Self.parse(buckets: buckets), sensors: Self.parseSensors(buckets: buckets))
    }

    static func parseSensors(buckets: [[String: Any]]) -> [TempSensor] {
        var rooms: [String: String] = [:]
        for bucket in buckets {
            guard (bucket["object_key"] as? String)?.hasPrefix("where.") == true,
                  let value = bucket["value"] as? [String: Any],
                  let wheres = value["wheres"] as? [[String: Any]] else { continue }
            for entry in wheres {
                if let id = entry["where_id"] as? String, let name = entry["name"] as? String { rooms[id] = name }
            }
        }
        var found: [TempSensor] = []
        for bucket in buckets {
            guard let key = bucket["object_key"] as? String, key.hasPrefix("kryptonite."),
                  let value = bucket["value"] as? [String: Any],
                  let celsius = (value["current_temperature"] as? NSNumber)?.doubleValue else { continue }
            let name = (value["where_id"] as? String).flatMap { rooms[$0] }
                ?? (value["description"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "Temperature Sensor"
            let level = (value["battery_level"] as? NSNumber)?.intValue
            found.append(TempSensor(
                id: String(key.dropFirst("kryptonite.".count)),
                name: name,
                celsius: celsius,
                battery: level.flatMap { (0...100).contains($0) ? $0 : nil }
            ))
        }
        return found.sorted { $0.name < $1.name }
    }

    // MARK: Parsing

    static func parse(buckets: [[String: Any]]) -> [ProtectDevice] {
        // Room names, keyed by where_id.
        var rooms: [String: String] = [:]
        for bucket in buckets {
            guard (bucket["object_key"] as? String)?.hasPrefix("where.") == true,
                  let value = bucket["value"] as? [String: Any],
                  let wheres = value["wheres"] as? [[String: Any]] else { continue }
            for entry in wheres {
                if let id = entry["where_id"] as? String, let name = entry["name"] as? String { rooms[id] = name }
            }
        }

        var found: [ProtectDevice] = []
        for bucket in buckets {
            guard let key = bucket["object_key"] as? String, key.hasPrefix("topaz."),
                  let value = bucket["value"] as? [String: Any] else { continue }
            let serial = String(key.dropFirst("topaz.".count))
            let whereID = value["where_id"] as? String
            let name = whereID.flatMap { rooms[$0] }
                ?? (value["description"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "Protect"

            func int(_ key: String) -> Int? { (value[key] as? NSNumber)?.intValue }
            func bool(_ key: String) -> Bool? { (value[key] as? NSNumber)?.boolValue }

            let smoke = int("smoke_status") ?? 0
            let co = int("co_status") ?? 0
            let level = int("battery_level")

            var device = ProtectDevice(
                id: serial,
                name: name,
                wired: bool("line_power_present") ?? ((int("wired_or_battery") ?? 1) == 0),
                battery: level.flatMap { (0...100).contains($0) ? $0 : nil }
            )
            device.batteryLow = (int("battery_health_state") ?? 0) != 0
            device.alarm = co > 0 ? .co : (smoke > 0 ? .smoke : nil)
            device.preAlarm = max(smoke, co) == 1
            device.hushed = bool("hushed_state") ?? false
            if let seconds = (value["last_manual_test_time"] as? NSNumber)?.doubleValue, seconds > 0 {
                device.lastChecked = Date(timeIntervalSince1970: seconds)
            }
            found.append(device)
        }
        return found.sorted { $0.name < $1.name }
    }

    // MARK: Plumbing

    private func json(_ request: URLRequest, stage: String) async throws -> [String: Any] {
        var request = request
        request.timeoutInterval = 20
        request.httpShouldHandleCookies = false
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NestProtectError.unexpected("No answer from the \(stage).")
        }
        guard (200..<300).contains(http.statusCode) else { throw NestProtectError.http(http.statusCode, stage) }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
}
