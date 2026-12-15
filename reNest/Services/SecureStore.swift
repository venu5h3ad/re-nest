//
//  SecureStore.swift
//  reNest
//
//  Holds the saved server connection, keeps a live view of the Nest Guard's state
//  (initial fetch + server-sent events, reconnecting with backoff) and sends
//  arm / disarm commands.
//

import Foundation
import Observation

@Observable
final class SecureStore {
    enum Connection: Equatable {
        case notConfigured
        case connecting
        case live
        case reconnecting(String)
        case rejected          // the server refused the access key
    }

    /// What the UI should show, boiled down from the raw status.
    enum Visual: Equatable {
        case unknown, offline, off, home, away, arming, prealarm, alarm
    }

    private(set) var config: ServerConfig?
    private var liveStatus: GuardStatus?
    private var liveConnection: Connection = .notConfigured
    private var demoStatus = SecureStore.demoHome()
    private(set) var demo = false

    /// The Guard's state: pretend while the demo home is on, otherwise the real server's.
    var status: GuardStatus? {
        get { demo ? demoStatus : liveStatus }
        set { liveStatus = newValue }
    }
    var connection: Connection {
        get { demo ? .live : liveConnection }
        set { liveConnection = newValue }
    }
    private(set) var lastAlarm: AlarmPayload?
    private(set) var isBusy = false

    @ObservationIgnored private let api = SecureAPI()
    @ObservationIgnored private var loop: Task<Void, Never>?

    private enum Keys {
        static let url = "secure.baseURL"
        static let name = "secure.homeName"
        static let token = "secure.apiToken"
    }

    init() {
        demo = UserDefaults.standard.bool(forKey: "debug.fullHouse")
        let defaults = UserDefaults.standard
        if let url = defaults.string(forKey: Keys.url),
           let token = KeychainStore.load(Keys.token),
           !url.isEmpty, !token.isEmpty {
            config = ServerConfig(baseURL: url, token: token, homeName: defaults.string(forKey: Keys.name) ?? "Home")
            connection = .connecting
        }
    }

    var isConfigured: Bool { config != nil || demo }

    var armMode: ArmMode { status?.armMode ?? .disarmed }

    var visual: Visual {
        guard let status else { return .unknown }
        if !status.online { return .offline }
        switch status.alarmState {
        case .alarming: return .alarm
        case .prealarming: return .prealarm
        case .notAlarming: break
        }
        if status.armState == .arming { return .arming }
        if status.armState == .disarmed { return .off }
        switch status.armMode {
        case .disarmed: return .off
        case .home: return .home
        case .away: return .away
        }
    }

    var connectionText: String {
        switch connection {
        case .notConfigured: "Not connected"
        case .connecting: "Connecting…"
        case .live: "Connected"
        case .reconnecting: "Reconnecting…"
        case .rejected: "Access key rejected"
        }
    }

    /// A short warning for the home tile, or nil when everything is fine.
    var connectionWarning: String? {
        switch connection {
        case .rejected: "Access key rejected — run setup again"
        case .reconnecting: "Can't reach your server — retrying"
        default: nil
        }
    }

    // MARK: Demo home

    /// Turns the pretend Nest Secure on or off. Nothing leaves the phone.
    func setDemo(_ on: Bool) {
        demo = on
        demoStatus = Self.demoHome()
    }

    private static func demoHome() -> GuardStatus {
        func sensor(_ id: String, _ place: String, _ placement: String, open: Bool = false, motion: Bool = false) -> DetectSensor {
            var s = DetectSensor()
            s.nodeId = id
            s.whereLabel = place
            s.placement = placement
            s.openCloseState = open ? "OPEN" : "CLOSED"
            s.motionDetected = motion
            s.batteryStatus = "OK"
            return s
        }
        var g = GuardStatus()
        g.online = true
        g.armMode = .disarmed
        g.armState = .disarmed
        g.batteryPercent = 100
        g.detects = [
            sensor("demo-1", "Front Door", "DOOR"),
            sensor("demo-2", "Back Door", "DOOR"),
            sensor("demo-3", "Kitchen Window", "WINDOW"),
            sensor("demo-4", "Hallway", "WALL", motion: false),
        ]
        return g
    }

    private func demoArm(_ mode: ArmMode) async {
        isBusy = true
        defer { isBusy = false }
        if mode == .disarmed {
            demoStatus.armMode = .disarmed
            demoStatus.armState = .disarmed
            demoStatus.alarmState = .notAlarming
            return
        }
        demoStatus.armMode = mode
        demoStatus.armState = mode == .away ? .arming : .armed
        if mode == .away {
            try? await Task.sleep(for: .seconds(3))
            if demoStatus.armMode == .away { demoStatus.armState = .armed }
        }
    }

    // MARK: Lifecycle

    func connect(_ newConfig: ServerConfig) {
        stop()
        config = newConfig
        status = nil
        lastAlarm = nil
        let defaults = UserDefaults.standard
        defaults.set(newConfig.baseURL, forKey: Keys.url)
        defaults.set(newConfig.homeName, forKey: Keys.name)
        KeychainStore.save(newConfig.token, for: Keys.token)
        connection = .connecting
        start()
    }

    func forget() {
        stop()
        config = nil
        status = nil
        lastAlarm = nil
        connection = .notConfigured
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Keys.url)
        defaults.removeObject(forKey: Keys.name)
        KeychainStore.delete(Keys.token)
    }

    func start() {
        guard config != nil, loop == nil else { return }
        loop = Task { await self.run() }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Call when the app returns to the foreground: iOS drops the stream in the background.
    func resume() {
        guard config != nil else { return }
        stop()
        start()
    }

    func refresh() async {
        if demo { return }
        guard let config else { return }
        if let fresh = try? await api.status(config) {
            status = fresh
            connection = .live
        }
    }

    private func run() async {
        guard let config else { return }
        var backoff = 2.0
        while !Task.isCancelled {
            do {
                if status == nil { connection = .connecting }
                status = try await api.status(config)
                connection = .live
                for try await event in api.events(config) {
                    switch event {
                    case .connected:
                        connection = .live
                        backoff = 2
                    case .state(let fresh):
                        status = fresh
                        connection = .live
                    case .alarm(let alarm):
                        lastAlarm = alarm
                    }
                }
                connection = .reconnecting("Connection closed")
            } catch is CancellationError {
                return
            } catch SecureAPIError.unauthorized {
                connection = .rejected
                return
            } catch {
                connection = .reconnecting(error.localizedDescription)
            }
            try? await Task.sleep(for: .seconds(backoff))
            backoff = min(backoff * 2, 30)
        }
    }

    // MARK: Commands (each returns nil on success, or a message to show)

    func arm(_ mode: ArmMode, pin: String? = nil) async -> String? {
        if demo { await demoArm(mode); return nil }
        guard let config else { return "Not connected to a Nest Secure server." }
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await api.arm(config, mode: mode, pin: pin)
            await refreshSoon()
            return result.ok ? nil : result.userMessage
        } catch {
            return error.localizedDescription
        }
    }

    func disarm(pin: String) async -> String? {
        if demo { await demoArm(.disarmed); return nil }
        guard let config else { return "Not connected to a Nest Secure server." }
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await api.disarm(config, pin: pin)
            await refreshSoon()
            return result.ok ? nil : result.userMessage
        } catch {
            return error.localizedDescription
        }
    }

    private func refreshSoon() async {
        try? await Task.sleep(for: .milliseconds(600))
        await refresh()
    }
}
