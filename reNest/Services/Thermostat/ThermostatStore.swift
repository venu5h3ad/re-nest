//
//  ThermostatStore.swift
//  reNest
//
//  Owns every thermostat the app shows. A thermostat can come from:
//    - a NoLongerEvil server (Gen 1/2 thermostats running NoLongerEvil firmware),
//    - Homebridge (Nest Accfactory and any other HomeKit thermostat), or
//    - the built-in demo, which simulates a house so the dial has something to do.
//
//  Credentials go in the Keychain, addresses in UserDefaults.
//

import SwiftUI
import Observation

@Observable
final class ThermostatStore {
    private(set) var thermostats: [Thermostat] = []
    private(set) var problem: String?
    /// True once the first refresh has finished, whether or not it found anything.
    private(set) var hasLoaded = false
    private(set) var nleAddress: String?
    private(set) var homebridgeAddress: String?
    private(set) var demoEnabled: Bool
    /// Test mode: a whole house of simulated Nest products, so every screen has something real-looking.
    private(set) var debugHouse: Bool
    /// Cameras found directly through your Google Home / Nest account.
    let nestCloud = NestCloudStore()
    /// Simulated Nest Protects, present only in the demo home.
    private(set) var protects: [ProtectDevice] = []
    private(set) var demoSensors: [TempSensor] = []
    private(set) var locks: [NestLock] = []

    @ObservationIgnored private var nle: NLEBackend?
    @ObservationIgnored private var homebridge: HomebridgeBackend?
    @ObservationIgnored private var demos: [Thermostat] = []
    @ObservationIgnored private var historyLog: [String: [HistorySample]] = [:]
    @ObservationIgnored private var lastSample: [String: Date] = [:]
    @ObservationIgnored private var live: [Thermostat] = []
    /// Values the person just set, held for a while so a slow device doesn't flick them back.
    @ObservationIgnored private var pending: [String: Pending] = [:]
    @ObservationIgnored private var sendTasks: [String: Task<Void, Never>] = [:]

    private struct Pending {
        var target: Int?
        var mode: Thermostat.Mode?
        var eco: Bool?
        var fan: Bool?
        var until: Date
    }

    private enum Key {
        static let nleURL = "thermostat.nle.url"
        static let hbURL = "thermostat.homebridge.url"
        static let hbUser = "thermostat.homebridge.user"
        static let demo = "thermostat.demo"
        static let added = "demo.added"
        static let debug = "debug.fullHouse"
        static let nleKey = "nle.apikey"
        static let hbPassword = "homebridge.password"
    }

    var hasLiveSource: Bool { nle != nil || homebridge != nil }

    init() {
        let defaults = UserDefaults.standard
        demoEnabled = defaults.object(forKey: Key.demo) as? Bool ?? false
        debugHouse = defaults.bool(forKey: Key.debug)

        if let url = defaults.string(forKey: Key.nleURL), !url.isEmpty {
            nle = NLEBackend(baseURL: url, apiKey: KeychainStore.load(Key.nleKey))
            nleAddress = url
        }
        if let url = defaults.string(forKey: Key.hbURL), !url.isEmpty {
            homebridge = HomebridgeBackend(
                baseURL: url,
                username: defaults.string(forKey: Key.hbUser) ?? "",
                password: KeychainStore.load(Key.hbPassword) ?? ""
            )
            homebridgeAddress = url
        }
        if hasLiveSource { demoEnabled = false }
        nestCloud.setDebug(debugHouse)
        protects = debugHouse ? ProtectDevice.demo : []
        demoSensors = debugHouse ? TempSensor.demo : []
        locks = debugHouse ? NestLock.demo : []
        applyDemoSetting()
        if debugHouse { restoreAddedDemoProducts() }
    }

    func thermostat(id: String) -> Thermostat? {
        thermostats.first { $0.id == id }
    }

    // MARK: Connecting

    func connectNLE(address: String, apiKey: String) {
        let url = ServerURL.normalize(address, defaultPort: NLEBackend.defaultPort)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(url, forKey: Key.nleURL)
        if key.isEmpty { KeychainStore.delete(Key.nleKey) } else { KeychainStore.save(key, for: Key.nleKey) }
        nle = NLEBackend(baseURL: url, apiKey: key.isEmpty ? nil : key)
        nleAddress = url
        setDemo(false)
        Task { await refresh() }
    }

    func connectHomebridge(address: String, username: String, password: String) {
        let url = ServerURL.normalize(address, defaultPort: 8581)
        UserDefaults.standard.set(url, forKey: Key.hbURL)
        UserDefaults.standard.set(username, forKey: Key.hbUser)
        if password.isEmpty { KeychainStore.delete(Key.hbPassword) } else { KeychainStore.save(password, for: Key.hbPassword) }
        homebridge = HomebridgeBackend(baseURL: url, username: username, password: password)
        homebridgeAddress = url
        setDemo(false)
        Task { await refresh() }
    }

    func disconnectNLE() {
        UserDefaults.standard.removeObject(forKey: Key.nleURL)
        KeychainStore.delete(Key.nleKey)
        nle = nil
        nleAddress = nil
        live.removeAll { $0.source == .noLongerEvil }
        rebuild()
    }

    func disconnectHomebridge() {
        UserDefaults.standard.removeObject(forKey: Key.hbURL)
        UserDefaults.standard.removeObject(forKey: Key.hbUser)
        KeychainStore.delete(Key.hbPassword)
        homebridge = nil
        homebridgeAddress = nil
        live.removeAll { $0.source == .homebridge }
        rebuild()
    }

    /// Tells every NoLongerEvil thermostat that you are away (or back). Best effort.
    func setAway(_ away: Bool) {
        guard let nle else { return }
        let serials = thermostats.filter { $0.source == .noLongerEvil }.map(\.id)
        Task { for serial in serials { try? await nle.setAway(serial: serial, away: away) } }
    }

    func setDemo(_ enabled: Bool) {
        demoEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Key.demo)
        applyDemoSetting()
        rebuild()
    }

    /// Demo only: puts a pretend product into the demo house, and remembers it for next launch.
    func addDemoProduct(_ kind: DemoProduct, name: String) {
        guard debugHouse else { return }
        let record = AddedDemoProduct(kind: kind.rawValue, name: name, id: String(UUID().uuidString.prefix(6)))
        insertDemoProduct(record)
        var saved = Self.savedDemoProducts()
        saved.append(record)
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Key.added) }
    }

    /// Demo only: forgets everything added through the pretend setup.
    func resetDemoHouse() {
        UserDefaults.standard.removeObject(forKey: Key.added)
        if debugHouse { setDebugHouse(true) }
    }

    private static func savedDemoProducts() -> [AddedDemoProduct] {
        guard let data = UserDefaults.standard.data(forKey: Key.added),
              let list = try? JSONDecoder().decode([AddedDemoProduct].self, from: data) else { return [] }
        return list
    }

    private func restoreAddedDemoProducts() {
        for record in Self.savedDemoProducts() { insertDemoProduct(record) }
    }

    private func insertDemoProduct(_ record: AddedDemoProduct) {
        let name = record.name
        let suffix = record.id
        switch DemoProduct(rawValue: record.kind) {
        case .thermostat:
            var item = Thermostat(id: "debug-added-\(suffix)", name: name, source: .demo,
                                  scale: demos.first?.scale ?? .fahrenheit, mode: .heat, ambient: 66, target: 70)
            item.humidity = 40
            item.outdoor = 41
            Self.updateDemoActivity(&item)
            demos.append(item)
            historyLog[item.id] = Self.syntheticHistory(for: item)
            rebuild()
        case .camera: nestCloud.addDebugCamera(name: name, isDoorbell: false, id: "debug-added-\(suffix)")
        case .doorbell: nestCloud.addDebugCamera(name: name, isDoorbell: true, id: "debug-added-\(suffix)")
        case .protect: protects.append(ProtectDevice(id: "demo-protect-\(suffix)", name: name, wired: false, battery: 100))
        case .sensor: demoSensors.append(TempSensor(id: "demo-sensor-\(suffix)", name: name, celsius: 21.5, battery: 100))
        case .lock: locks.append(NestLock(id: "demo-lock-\(suffix)", name: name))
        case .detect, .none: break   // Detects are added to the Secure's sensor list by SecureStore
        }
    }

    /// Demo only: lock or unlock, taking a moment like the real thing.
    func setLock(_ id: String, locked: Bool) {
        guard let index = locks.firstIndex(where: { $0.id == id }), !locks[index].isMoving,
              locks[index].isLocked != locked else { return }
        locks[index].state = locked ? .locking : .unlocking
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, let i = self.locks.firstIndex(where: { $0.id == id }) else { return }
            self.locks[i].state = locked ? .locked : .unlocked
        }
    }

    func updateProtect(_ id: String, _ change: (inout ProtectDevice) -> Void) {
        guard let index = protects.firstIndex(where: { $0.id == id }) else { return }
        change(&protects[index])
    }

    func setDebugHouse(_ enabled: Bool) {
        debugHouse = enabled
        UserDefaults.standard.set(enabled, forKey: Key.debug)
        demos = []
        historyLog = [:]
        nestCloud.setDebug(enabled)
        protects = enabled ? ProtectDevice.demo : []
        demoSensors = enabled ? TempSensor.demo : []
        locks = enabled ? NestLock.demo : []
        applyDemoSetting()
        if enabled { restoreAddedDemoProducts() }
    }

    private func applyDemoSetting() {
        if debugHouse {
            if demos.first?.id.hasPrefix("debug-") != true {
                demos = Self.debugHouseThermostats()
                for item in demos { historyLog[item.id] = Self.syntheticHistory(for: item) }
            }
        } else if demoEnabled {
            if demos.first?.id != "demo" {
                var thermostat = Thermostat(
                    id: "demo", name: "Demo", source: .demo, scale: .fahrenheit,
                    mode: .heat, ambient: 69, target: 72
                )
                thermostat.humidity = 38
                thermostat.outdoor = 62
                Self.updateDemoActivity(&thermostat)
                demos = [thermostat]
            }
        } else {
            demos = []
        }
        rebuild()
    }

    // MARK: Refreshing

    /// Runs while the home screen is on screen: polls real sources and steps the demo.
    func run() async {
        if nestCloud.isEnabled { Task { await nestCloud.refresh() } }
        await refresh()
        hasLoaded = true
        var beat = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(6))
            if Task.isCancelled { break }
            tickDemo()
            beat += 1
            if beat % 2 == 0 { await refresh() }
        }
    }

    func refresh() async {
        var found: [Thermostat] = []
        var failures: [String] = []

        if let nle {
            do { found += try await nle.thermostats() }
            catch { failures.append("NoLongerEvil: \(error.localizedDescription)") }
        }
        if let homebridge {
            do { found += try await homebridge.thermostats() }
            catch { failures.append("Homebridge: \(error.localizedDescription)") }
        }

        // If one source failed, keep its last known thermostats (marked offline) instead of dropping them.
        if !failures.isEmpty {
            let fetched = Set(found.map(\.source))
            for var old in live where !fetched.contains(old.source) {
                old.isOnline = false
                found.append(old)
            }
        }
        live = found
        problem = failures.isEmpty ? nil : failures.joined(separator: "\n")
        rebuild()
    }

    private func rebuild() {
        let now = Date()
        pending = pending.filter { $0.value.until > now }

        var merged: [Thermostat] = []
        merged += demos
        for var item in live {
            if let hold = pending[item.id] {
                if let target = hold.target { item.target = target }
                if let mode = hold.mode { item.mode = mode }
                if hold.target != nil || hold.mode != nil { item.inferActivity() }
                if let eco = hold.eco { item.isEco = eco }
                if let fan = hold.fan { item.fanOn = fan }
            }
            merged.append(item)
        }
        thermostats = merged
        record(merged)
    }

    // MARK: Changing things

    func setTarget(id: String, to value: Int) {
        guard var item = thermostat(id: id), !item.isDialLocked else { return }
        let clamped = min(max(value, item.scale.range.lowerBound), item.scale.range.upperBound)
        guard clamped != item.target else { return }
        item.target = clamped

        if item.source == .demo {
            Self.updateDemoActivity(&item)
            replaceDemo(item)
            rebuild()
            return
        }

        item.inferActivity()
        pending[id] = Pending(target: clamped, mode: pending[id]?.mode, until: Date().addingTimeInterval(25))
        replaceLive(item)
        rebuild()

        // Wait for the person to stop dragging before sending.
        send(id: id, delay: .milliseconds(600)) { backend, thermostat in
            try await backend.setTarget(thermostat, to: clamped)
        }
    }

    func setMode(id: String, to mode: Thermostat.Mode) {
        guard var item = thermostat(id: id), item.mode != mode else { return }
        item.mode = mode

        if item.source == .demo {
            Self.updateDemoActivity(&item)
            replaceDemo(item)
            rebuild()
            return
        }

        item.inferActivity()
        pending[id] = Pending(target: pending[id]?.target, mode: mode, until: Date().addingTimeInterval(25))
        replaceLive(item)
        rebuild()

        send(id: id, delay: .milliseconds(100)) { backend, thermostat in
            try await backend.setMode(thermostat, to: mode)
        }
    }

    func setEco(id: String, to on: Bool) {
        guard var item = thermostat(id: id), item.isEco != on else { return }
        item.isEco = on
        if item.source == .demo { replaceDemo(item); rebuild(); return }
        var hold = pending[id] ?? Pending(until: Date())
        hold.eco = on
        hold.until = Date().addingTimeInterval(25)
        pending[id] = hold
        replaceLive(item)
        rebuild()
        send(id: id, delay: .milliseconds(100)) { backend, thermostat in
            try await backend.setEco(thermostat, to: on)
        }
    }

    func setFan(id: String, on: Bool) {
        guard var item = thermostat(id: id), item.fanOn != on else { return }
        item.fanOn = on
        if item.source == .demo { replaceDemo(item); rebuild(); return }
        var hold = pending[id] ?? Pending(until: Date())
        hold.fan = on
        hold.until = Date().addingTimeInterval(25)
        pending[id] = hold
        replaceLive(item)
        rebuild()
        send(id: id, delay: .milliseconds(100)) { backend, thermostat in
            try await backend.setFan(thermostat, on: on)
        }
    }

    // MARK: History

    func history(for id: String) -> [HistorySample] {
        historyLog[id] ?? []
    }

    /// Keeps a reading per thermostat every half minute, for the last 24 hours. Only while the app is open.
    private func record(_ items: [Thermostat]) {
        let now = Date()
        for item in items where item.isOnline {
            if let last = lastSample[item.id], now.timeIntervalSince(last) < 30 { continue }
            lastSample[item.id] = now
            var samples = historyLog[item.id] ?? []
            samples.append(HistorySample(date: now, ambient: item.ambient, target: item.target, heating: item.isHeating, cooling: item.isCooling))
            let cutoff = now.addingTimeInterval(-24 * 3600)
            samples.removeAll { $0.date < cutoff }
            historyLog[item.id] = samples
        }
    }

    private func replaceDemo(_ item: Thermostat) {
        if let index = demos.firstIndex(where: { $0.id == item.id }) { demos[index] = item }
    }

    private func replaceLive(_ item: Thermostat) {
        if let index = live.firstIndex(where: { $0.id == item.id }) { live[index] = item }
    }

    private func backend(for source: Thermostat.Source) -> (any ThermostatBackend)? {
        switch source {
        case .noLongerEvil: nle
        case .homebridge: homebridge
        case .demo: nil
        }
    }

    private func send(
        id: String,
        delay: Duration,
        _ operation: @escaping @Sendable (any ThermostatBackend, Thermostat) async throws -> Void
    ) {
        guard let item = thermostat(id: id), let backend = backend(for: item.source) else { return }
        sendTasks[id]?.cancel()
        sendTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if Task.isCancelled { return }
            do {
                try await operation(backend, item)
                self?.problem = nil
            } catch {
                self?.problem = "Couldn't send that change: \(error.localizedDescription)"
                self?.pending[id] = nil
                await self?.refresh()
            }
        }
    }

    // MARK: Demo

    private func tickDemo() {
        guard !demos.isEmpty else { return }
        for index in demos.indices {
            var item = demos[index]
            guard item.isOnline else { continue }
            switch item.activity {
            case .heating: item.ambient += 1
            case .cooling: item.ambient -= 1
            case .idle, .off:
                let outdoor = item.outdoor ?? 62
                if item.ambient > outdoor { item.ambient -= 1 } else if item.ambient < outdoor { item.ambient += 1 }
            }
            Self.updateDemoActivity(&item)
            demos[index] = item
        }
        rebuild()
    }

    private static func updateDemoActivity(_ item: inout Thermostat) {
        switch item.mode {
        case .heat:
            item.isHeating = item.ambient < item.target
            item.isCooling = false
        case .cool:
            item.isCooling = item.ambient > item.target
            item.isHeating = false
        case .range:
            item.isHeating = item.ambient < (item.low ?? item.target)
            item.isCooling = item.ambient > (item.high ?? item.target)
        case .off:
            item.isHeating = false
            item.isCooling = false
        }
    }

    // MARK: Debug house

    private static func debugHouseThermostats() -> [Thermostat] {
        func make(_ n: Int, _ name: String, _ mode: Thermostat.Mode, ambient: Int, target: Int,
                  low: Int? = nil, high: Int? = nil, humidity: Int, eco: Bool = false,
                  fan: Bool = false, online: Bool = true) -> Thermostat {
            var item = Thermostat(id: "debug-\(n)", name: name, source: .demo, scale: .fahrenheit,
                                  mode: mode, ambient: ambient, target: target)
            item.low = low
            item.high = high
            item.humidity = humidity
            item.outdoor = 41
            item.isEco = eco
            item.fanOn = fan
            item.isOnline = online
            updateDemoActivity(&item)
            return item
        }
        return [
            make(1, "Living Room", .heat, ambient: 66, target: 72, humidity: 36),
            make(2, "Upstairs", .cool, ambient: 79, target: 74, humidity: 52, fan: true),
            make(3, "Bedroom", .range, ambient: 70, target: 70, low: 68, high: 75, humidity: 41),
            make(4, "Nursery", .heat, ambient: 70, target: 70, humidity: 44, eco: true),
            make(5, "Garage", .off, ambient: 52, target: 60, humidity: 58),
            make(6, "Basement", .heat, ambient: 61, target: 65, humidity: 47, online: false),
        ]
    }

    /// A believable day of readings so History has a curve to draw straight away.
    private static func syntheticHistory(for item: Thermostat) -> [HistorySample] {
        let now = Date()
        return (0..<96).map { step in
            let date = now.addingTimeInterval(-Double(95 - step) * 900)
            let wave = sin(Double(step) / 96 * 2 * .pi * 2) * 3
            let ambient = item.target - 2 + Int(wave.rounded())
            return HistorySample(date: date, ambient: ambient, target: item.target,
                                 heating: item.mode == .heat && ambient < item.target,
                                 cooling: item.mode == .cool && ambient > item.target)
        }
    }
}

// MARK: - Look

extension Thermostat {
    /// Flat screen color, like the old app: orange while heating, blue while cooling,
    /// dark gray otherwise.
    var color: Color {
        switch activity {
        case .heating: NestTheme.heat
        case .cooling: NestTheme.cool
        case .idle, .off: NestTheme.idle
        }
    }
}
