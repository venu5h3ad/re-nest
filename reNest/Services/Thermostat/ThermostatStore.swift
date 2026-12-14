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
    private(set) var nleAddress: String?
    private(set) var homebridgeAddress: String?
    private(set) var demoEnabled: Bool
    /// Cameras, Nest Protect and any thermostat that Apple Home knows about.
    let homeKit = HomeKitStore()
    /// Cameras found directly through your Google Home / Nest account.
    let nestCloud = NestCloudStore()

    @ObservationIgnored private var nle: NLEBackend?
    @ObservationIgnored private var homebridge: HomebridgeBackend?
    @ObservationIgnored private var demo: Thermostat?
    @ObservationIgnored private var live: [Thermostat] = []
    /// Values the person just set, held for a while so a slow device doesn't flick them back.
    @ObservationIgnored private var pending: [String: Pending] = [:]
    @ObservationIgnored private var sendTasks: [String: Task<Void, Never>] = [:]

    private struct Pending {
        var target: Int?
        var mode: Thermostat.Mode?
        var until: Date
    }

    private enum Key {
        static let nleURL = "thermostat.nle.url"
        static let hbURL = "thermostat.homebridge.url"
        static let hbUser = "thermostat.homebridge.user"
        static let demo = "thermostat.demo"
        static let nleKey = "nle.apikey"
        static let hbPassword = "homebridge.password"
    }

    var hasLiveSource: Bool { nle != nil || homebridge != nil || homeKit.isEnabled }

    init() {
        let defaults = UserDefaults.standard
        demoEnabled = defaults.object(forKey: Key.demo) as? Bool ?? true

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
        applyDemoSetting()
        homeKit.onChange = { [weak self] in
            Task { await self?.refresh() }
        }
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

    func connectHomeKit() {
        homeKit.enable()
        setDemo(false)
        Task { await refresh() }
    }

    func disconnectHomeKit() {
        homeKit.disable()
        live.removeAll { $0.source == .homeKit }
        rebuild()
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

    func setDemo(_ enabled: Bool) {
        demoEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Key.demo)
        applyDemoSetting()
        rebuild()
    }

    private func applyDemoSetting() {
        if demoEnabled, demo == nil {
            var thermostat = Thermostat(
                id: "demo", name: "Demo", source: .demo, scale: .fahrenheit,
                mode: .heat, ambient: 69, target: 72
            )
            thermostat.humidity = 38
            thermostat.outdoor = 62
            Self.updateDemoActivity(&thermostat)
            demo = thermostat
        } else if !demoEnabled {
            demo = nil
        }
        rebuild()
    }

    // MARK: Refreshing

    /// Runs while the home screen is on screen: polls real sources and steps the demo.
    func run() async {
        if nestCloud.isEnabled { Task { await nestCloud.refresh() } }
        await refresh()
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

        if homeKit.isEnabled {
            await homeKit.refresh()
            found += homeKit.thermostats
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
        if let demo { merged.append(demo) }
        for var item in live {
            if let hold = pending[item.id] {
                if let target = hold.target { item.target = target }
                if let mode = hold.mode { item.mode = mode }
            }
            merged.append(item)
        }
        thermostats = merged
    }

    // MARK: Changing things

    func setTarget(id: String, to value: Int) {
        guard var item = thermostat(id: id), !item.isDialLocked else { return }
        let clamped = min(max(value, item.scale.range.lowerBound), item.scale.range.upperBound)
        guard clamped != item.target else { return }
        item.target = clamped

        if item.source == .demo {
            Self.updateDemoActivity(&item)
            demo = item
            rebuild()
            return
        }

        pending[id] = Pending(target: clamped, mode: pending[id]?.mode, until: Date().addingTimeInterval(25))
        replaceLive(item)
        rebuild()

        // Wait for the person to stop dragging before sending.
        if item.source == .homeKit {
            let celsius = item.scale.celsius(fromDisplay: clamped)
            sendHomeKit(id: id, delay: .milliseconds(600)) { homeKit in
                try await homeKit.setTarget(id: id, celsius: celsius)
            }
        } else {
            send(id: id, delay: .milliseconds(600)) { backend, thermostat in
                try await backend.setTarget(thermostat, to: clamped)
            }
        }
    }

    func setMode(id: String, to mode: Thermostat.Mode) {
        guard var item = thermostat(id: id), item.mode != mode else { return }
        item.mode = mode

        if item.source == .demo {
            Self.updateDemoActivity(&item)
            demo = item
            rebuild()
            return
        }

        pending[id] = Pending(target: pending[id]?.target, mode: mode, until: Date().addingTimeInterval(25))
        replaceLive(item)
        rebuild()

        if item.source == .homeKit {
            sendHomeKit(id: id, delay: .milliseconds(100)) { homeKit in
                try await homeKit.setMode(id: id, to: mode)
            }
        } else {
            send(id: id, delay: .milliseconds(100)) { backend, thermostat in
                try await backend.setMode(thermostat, to: mode)
            }
        }
    }

    private func replaceLive(_ item: Thermostat) {
        if let index = live.firstIndex(where: { $0.id == item.id }) { live[index] = item }
    }

    private func backend(for source: Thermostat.Source) -> (any ThermostatBackend)? {
        switch source {
        case .noLongerEvil: nle
        case .homebridge: homebridge
        case .demo, .homeKit: nil
        }
    }

    private func sendHomeKit(id: String, delay: Duration, _ operation: @escaping (HomeKitStore) async throws -> Void) {
        sendTasks[id]?.cancel()
        sendTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if Task.isCancelled { return }
            guard let self else { return }
            do {
                try await operation(self.homeKit)
                self.problem = nil
            } catch {
                self.problem = "Couldn't send that change: \(error.localizedDescription)"
                self.pending[id] = nil
                await self.refresh()
            }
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
        guard var item = demo else { return }
        switch item.activity {
        case .heating: item.ambient += 1
        case .cooling: item.ambient -= 1
        case .idle, .off:
            let outdoor = item.outdoor ?? 62
            if item.ambient > outdoor { item.ambient -= 1 } else if item.ambient < outdoor { item.ambient += 1 }
        }
        Self.updateDemoActivity(&item)
        demo = item
        rebuild()
    }

    private static func updateDemoActivity(_ item: inout Thermostat) {
        item.isHeating = item.mode == .heat && item.ambient < item.target
        item.isCooling = item.mode == .cool && item.ambient > item.target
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
