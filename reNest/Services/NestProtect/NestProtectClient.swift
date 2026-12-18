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

// MARK: - Nest x Yale locks
//
//  Locks live on a different Nest service than Protects: a gRPC-web "gateway" at
//  grpc-web.production.nest.com. reNest talks to it with the same three sign-in pieces, using the
//  Nest JWT directly. The message layouts below were read from the open-source Home Assistant
//  "Nest x Yale" integration by krozgrov (ha-nest-yale-integration); they are Nest's private
//  protocol and could change at any time. There is no generated protobuf code here, just a small
//  reader and writer for the handful of fields locks need.

/// A tiny protobuf reader and writer.
nonisolated enum PB {
    nonisolated enum Value {
        case varint(UInt64)
        case bytes([UInt8])
        case fixed32(UInt32)
        case fixed64(UInt64)
    }

    nonisolated struct Field {
        let number: Int
        let value: Value
    }

    static func readVarint(_ b: [UInt8], _ pos: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while pos < b.count {
            let byte = b[pos]
            pos += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
            if shift >= 64 { return nil }
        }
        return nil
    }

    /// Every complete field in `b`. `consumed` stops before a field that was cut off.
    static func fields(_ b: [UInt8]) -> (fields: [Field], consumed: Int) {
        var out: [Field] = []
        var pos = 0
        var good = 0
        while pos < b.count {
            guard let tag = readVarint(b, &pos) else { break }
            let number = Int(tag >> 3)
            switch tag & 7 {
            case 0:
                guard let v = readVarint(b, &pos) else { return (out, good) }
                out.append(Field(number: number, value: .varint(v)))
            case 1:
                guard pos + 8 <= b.count else { return (out, good) }
                var v: UInt64 = 0
                for i in 0..<8 { v |= UInt64(b[pos + i]) << UInt64(8 * i) }
                pos += 8
                out.append(Field(number: number, value: .fixed64(v)))
            case 2:
                guard let len = readVarint(b, &pos), len <= UInt64(b.count - pos) else { return (out, good) }
                let n = Int(len)
                out.append(Field(number: number, value: .bytes(Array(b[pos..<(pos + n)]))))
                pos += n
            case 5:
                guard pos + 4 <= b.count else { return (out, good) }
                var v: UInt32 = 0
                for i in 0..<4 { v |= UInt32(b[pos + i]) << UInt32(8 * i) }
                pos += 4
                out.append(Field(number: number, value: .fixed32(v)))
            default:
                return (out, good)
            }
            good = pos
        }
        return (out, good)
    }

    // Writing

    static func varint(_ value: UInt64) -> [UInt8] {
        var v = value
        var out: [UInt8] = []
        repeat {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            out.append(byte)
        } while v != 0
        return out
    }

    static func uint(_ field: Int, _ value: UInt64) -> [UInt8] { varint(UInt64(field << 3)) + varint(value) }
    static func bytes(_ field: Int, _ payload: [UInt8]) -> [UInt8] {
        varint(UInt64(field << 3 | 2)) + varint(UInt64(payload.count)) + payload
    }
    static func string(_ field: Int, _ text: String) -> [UInt8] { bytes(field, Array(text.utf8)) }
}

nonisolated extension Array where Element == PB.Field {
    func bytes(_ number: Int) -> [UInt8]? {
        for f in self where f.number == number { if case .bytes(let b) = f.value { return b } }
        return nil
    }
    func uint(_ number: Int) -> UInt64? {
        for f in self where f.number == number { if case .varint(let v) = f.value { return v } }
        return nil
    }
    func float32(_ number: Int) -> Float? {
        for f in self where f.number == number { if case .fixed32(let v) = f.value { return Float(bitPattern: v) } }
        return nil
    }
    func string(_ number: Int) -> String? {
        bytes(number).flatMap { String(bytes: $0, encoding: .utf8) }
    }
}

/// What the lock stream has said about one device so far. Updates only change the fields they carry.
nonisolated struct LockReading: Sendable, Equatable {
    var id: String
    var name: String?
    var lockedState: Int?   // 1 unlocked, 2 locked (3 unknown)
    var actuator: Int?      // 1 ok, 2 locking, 3 unlocking, 4 moving, 5-7 jammed
    var battery: Int?
}

nonisolated enum NestLockProtocol {
    static let host = "https://grpc-web.production.nest.com"
    static let observePath = "/nestlabs.gateway.v2.GatewayService/Observe"
    static let commandPath = "/nestlabs.gateway.v1.ResourceApi/SendCommand"

    static let traitNames = [
        "weave.trait.security.BoltLockTrait",
        "weave.trait.description.LabelSettingsTrait",
        "weave.trait.power.BatteryPowerSourceTrait",
    ]

    /// Observe request: state types ACCEPTED and CONFIRMED, then the traits we want.
    static func observeRequest() -> [UInt8] {
        var out: [UInt8] = []
        out += PB.uint(1, 2)
        out += PB.uint(1, 1)
        for name in traitNames { out += PB.bytes(3, PB.string(1, name)) }
        return out
    }

    /// SendCommand for BoltLockTrait.BoltLockChangeRequest.
    static func lockCommand(deviceID: String, lock: Bool, requestID: String) -> [UInt8] {
        let actor = PB.uint(1, 5)                              // BOLT_LOCK_ACTOR_METHOD_REMOTE_USER_EXPLICIT
        let change = PB.uint(1, lock ? 2 : 1) + PB.bytes(4, actor)   // EXTENDED = locked, RETRACTED = unlocked
        let any = PB.string(1, "type.nestlabs.com/weave.trait.security.BoltLockTrait.BoltLockChangeRequest")
            + PB.bytes(2, change)
        let command = PB.string(1, "bolt_lock") + PB.bytes(2, any)
        let request = PB.string(1, deviceID) + PB.string(2, requestID)
        return PB.bytes(1, request) + PB.bytes(2, command)
    }

    /// Reads a (possibly partial) Observe response and folds it into `readings`.
    static func apply(stream: [UInt8], to readings: inout [String: LockReading]) {
        // gRPC-web frames start with a 0x00 (data) or 0x80 (trailer) byte, which can't start a protobuf field.
        var payload: [UInt8] = []
        if let first = stream.first, first == 0x00 || first == 0x80 {
            var pos = 0
            while pos + 5 <= stream.count {
                let flag = stream[pos]
                let len = Int(stream[pos + 1]) << 24 | Int(stream[pos + 2]) << 16 | Int(stream[pos + 3]) << 8 | Int(stream[pos + 4])
                guard pos + 5 + len <= stream.count else { break }
                if flag == 0x00 { payload += stream[(pos + 5)..<(pos + 5 + len)] }
                pos += 5 + len
            }
        } else {
            payload = stream
        }

        for top in PB.fields(payload).fields where top.number == 1 {
            guard case .bytes(let inner) = top.value else { continue }
            for item in PB.fields(inner).fields where item.number == 3 {
                guard case .bytes(let traitState) = item.value else { continue }
                apply(traitState: traitState, to: &readings)
            }
        }
    }

    private static func apply(traitState: [UInt8], to readings: inout [String: LockReading]) {
        let fields = PB.fields(traitState).fields
        guard let idBytes = fields.bytes(1), let patch = fields.bytes(3) else { return }
        let ids = PB.fields(idBytes).fields
        guard let resourceID = ids.string(1), !resourceID.isEmpty else { return }
        guard let any = findAny(in: patch, depth: 2) else { return }
        var reading = readings[resourceID] ?? LockReading(id: resourceID)
        let body = PB.fields(any.value).fields

        switch any.type {
        case "weave.trait.security.BoltLockTrait":
            if let v = body.uint(3) { reading.lockedState = Int(v) }
            if let v = body.uint(2) { reading.actuator = Int(v) }
        case "weave.trait.power.BatteryPowerSourceTrait":
            if let remaining = body.bytes(33), let wrapper = PB.fields(remaining).fields.bytes(1),
               let percent = PB.fields(wrapper).fields.float32(1), percent.isFinite {
                reading.battery = max(0, min(100, Int(percent.rounded())))
            }
        case "weave.trait.description.LabelSettingsTrait":
            if let label = body.bytes(1) {
                let nested = PB.fields(label).fields.string(1)
                let text = (nested?.isEmpty == false ? nested : String(bytes: label, encoding: .utf8)) ?? ""
                let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty, clean.count <= 60, !clean.unicodeScalars.contains(where: { $0.value < 32 }) {
                    reading.name = clean
                }
            }
        default:
            return
        }
        readings[resourceID] = reading
    }

    /// The first known trait wrapped in a google.protobuf.Any somewhere inside `data`.
    private static func findAny(in data: [UInt8], depth: Int) -> (type: String, value: [UInt8])? {
        for field in PB.fields(data).fields {
            guard case .bytes(let b) = field.value else { continue }
            let parts = PB.fields(b).fields
            if let url = parts.string(1), url.hasPrefix("type."), let slash = url.lastIndex(of: "/") {
                let name = String(url[url.index(after: slash)...])
                if traitNames.contains(name) { return (name, parts.bytes(2) ?? []) }
                continue
            }
            if depth > 0, let found = findAny(in: b, depth: depth - 1) { return found }
        }
        return nil
    }

    static func locks(from readings: [String: LockReading]) -> [NestLock] {
        readings.values.compactMap { r in
            guard let locked = r.lockedState, locked == 1 || locked == 2 else { return nil }
            let state: NestLock.State
            switch r.actuator {
            case 2: state = .locking
            case 3: state = .unlocking
            case 4: state = locked == 2 ? .unlocking : .locking
            default: state = locked == 2 ? .locked : .unlocked
            }
            return NestLock(id: r.id, name: r.name ?? "Nest x Yale Lock", state: state, battery: r.battery ?? -1)
        }
        .sorted { $0.name < $1.name }
    }
}

/// Collects the bytes of a streaming response while another task watches the clock.
nonisolated final class LockByteSink: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: [UInt8] = []
    private var last = Date()

    func append(_ byte: UInt8) {
        lock.lock(); bytes.append(byte); last = Date(); lock.unlock()
    }
    func snapshot() -> (bytes: [UInt8], idle: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        return (bytes, Date().timeIntervalSince(last))
    }
}

extension NestProtectClient {
    /// A fresh Nest JWT (valid about an hour). The lock gateway takes it directly.
    func lockJWT() async throws -> String {
        try await nestJWT(googleToken: try await googleAccessToken())
    }

    private func lockRequest(path: String, jwt: String, body: [UInt8]) -> URLRequest {
        var request = URLRequest(url: URL(string: NestLockProtocol.host + path)!)
        request.httpMethod = "POST"
        request.httpBody = Data(body)
        request.httpShouldHandleCookies = false
        request.setValue("Basic \(jwt)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Content-Type")
        request.setValue("application/x-protobuf", forHTTPHeaderField: "Accept")
        request.setValue("true", forHTTPHeaderField: "X-Accept-Response-Streaming")
        request.setValue("binary", forHTTPHeaderField: "X-Accept-Content-Transfer-Encoding")
        request.setValue("https://home.nest.com/", forHTTPHeaderField: "Referer")
        request.setValue("https://home.nest.com", forHTTPHeaderField: "Origin")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Opens the observe stream, listens until it goes quiet (the first burst has everything), and returns the locks.
    func observeLocks(jwt: String) async throws -> [NestLock] {
        var request = lockRequest(path: NestLockProtocol.observePath, jwt: jwt, body: NestLockProtocol.observeRequest())
        request.timeoutInterval = 30
        let finalRequest = request
        let sink = LockByteSink()

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                do {
                    let (bytes, response) = try await URLSession.shared.bytes(for: finalRequest)
                    guard let http = response as? HTTPURLResponse else {
                        throw NestProtectError.unexpected("No answer from the lock service.")
                    }
                    guard (200..<300).contains(http.statusCode) else { throw NestProtectError.http(http.statusCode, "lock service") }
                    for try await byte in bytes { sink.append(byte) }
                } catch {
                    if Task.isCancelled { return }
                    throw error
                }
            }
            group.addTask {
                let start = Date()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    let snap = sink.snapshot()
                    if !snap.bytes.isEmpty && snap.idle > 1.5 { return }
                    if Date().timeIntervalSince(start) > 12 { return }
                }
            }
            _ = try await group.next()
            group.cancelAll()
        }

        var readings: [String: LockReading] = [:]
        NestLockProtocol.apply(stream: sink.snapshot().bytes, to: &readings)
        return NestLockProtocol.locks(from: readings)
    }

    /// Asks the lock to lock or unlock. Success only means Nest accepted the command.
    func sendLockCommand(jwt: String, deviceID: String, lock: Bool) async throws {
        var request = lockRequest(
            path: NestLockProtocol.commandPath, jwt: jwt,
            body: NestLockProtocol.lockCommand(deviceID: deviceID, lock: lock, requestID: UUID().uuidString)
        )
        request.timeoutInterval = 20
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NestProtectError.unexpected("No answer from the lock service.")
        }
        guard (200..<300).contains(http.statusCode) else { throw NestProtectError.http(http.statusCode, "lock command") }
        if let status = http.value(forHTTPHeaderField: "grpc-status"), status != "0" {
            let detail = http.value(forHTTPHeaderField: "grpc-message") ?? "code \(status)"
            throw NestProtectError.unexpected("The lock didn't accept the command (\(detail)). It may be out of range or asleep.")
        }
    }
}
