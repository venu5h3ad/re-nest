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

    @ObservationIgnored private var demoAlarmTask: Task<Void, Never>?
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
        demoAlarmTask?.cancel()
        demoStatus = Self.demoHome()
    }

    /// Detects added through the pretend setup in earlier launches.
    private static func savedDetectNames() -> [String] {
        guard let data = UserDefaults.standard.data(forKey: "demo.added"),
              let list = try? JSONDecoder().decode([AddedDemoProduct].self, from: data) else { return [] }
        return list.filter { $0.kind == "detect" }.map(\.name)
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
        ] + savedDetectNames().map { sensor("demo-saved-\($0)", $0, "DOOR") }
        return g
    }

    private func demoArm(_ mode: ArmMode) async -> String? {
        isBusy = true
        defer { isBusy = false }
        demoAlarmTask?.cancel()
        if mode == .disarmed {
            demoStatus.armMode = .disarmed
            demoStatus.armState = .disarmed
            demoStatus.alarmState = .notAlarming
            demoStatus.triggerSummary = nil
            return nil
        }
        let open = demoStatus.detects.filter { $0.isOpen }
        if let first = open.first {
            return open.count == 1 ? "Close \(first.displayName) before arming." : "Close the open doors and windows before arming."
        }
        demoStatus.alarmState = .notAlarming
        demoStatus.triggerSummary = nil
        demoStatus.armMode = mode
        demoStatus.armState = mode == .away ? .arming : .armed
        if mode == .away {
            try? await Task.sleep(for: .seconds(3))
            if demoStatus.armMode == .away, demoStatus.armState == .arming { demoStatus.armState = .armed }
        }
        return nil
    }

    /// Demo only: a Nest Detect added through the pretend setup.
    func demoAddSensor(name: String) {
        guard demo else { return }
        var sensor = DetectSensor()
        sensor.nodeId = "demo-\(UUID().uuidString.prefix(6))"
        sensor.whereLabel = name
        sensor.placement = "DOOR"
        sensor.openCloseState = "CLOSED"
        sensor.batteryStatus = "OK"
        demoStatus.detects.append(sensor)
    }

    /// Demo only: open or close a door or window, or start and stop motion. If the alarm is armed
    /// and that sensor is one it watches, the alarm goes off after a ten second warning.
    func demoToggle(_ sensorID: String) {
        guard demo, let index = demoStatus.detects.firstIndex(where: { $0.id == sensorID }) else { return }
        var sensor = demoStatus.detects[index]
        let isMotion = sensor.placement == "WALL"
        if isMotion { sensor.motionDetected.toggle() } else { sensor.openCloseState = sensor.isOpen ? "CLOSED" : "OPEN" }
        demoStatus.detects[index] = sensor

        let tripped = isMotion ? sensor.motionDetected : sensor.isOpen
        guard tripped, demoStatus.armState == .armed, demoStatus.alarmState == .notAlarming else { return }
        // At home, only doors and windows count; away, motion counts too.
        guard !isMotion || demoStatus.armMode == .away else { return }

        demoStatus.alarmState = .prealarming
        demoStatus.triggerSummary = isMotion ? "Motion in \(sensor.displayName)" : "\(sensor.displayName) opened"
        demoAlarmTask?.cancel()
        demoAlarmTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.demoStatus.alarmState == .prealarming else { return }
            self.demoStatus.alarmState = .alarming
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
        if demo { return await demoArm(mode) }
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
        if demo { return await demoArm(.disarmed) }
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
