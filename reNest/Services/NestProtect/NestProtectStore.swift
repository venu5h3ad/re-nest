//
//  NestProtectStore.swift
//  reNest
//
//  Keeps the three sign-in pieces in the Keychain, reads your Protects now and then, and
//  exposes them to the home screen. Read-only: it can't hush or test an alarm.
//

import Foundation
import Observation

@Observable
final class NestProtectStore {
    enum Status: Equatable {
        case off, connecting, ready
        case failed(String)
    }

    private(set) var status: Status = .off
    private(set) var devices: [ProtectDevice] = []
    private(set) var sensors: [TempSensor] = []
    private(set) var locks: [NestLock] = []
    /// The last lock problem, shown on the home screen until the next success.
    private(set) var lockMessage: String?

    @ObservationIgnored private var client: NestProtectClient?
    @ObservationIgnored private var jwtCache: (token: String, date: Date)?
    @ObservationIgnored private var lockBusy = false
    @ObservationIgnored private var lockInterval: TimeInterval = 30
    /// Locks we just sent a command to, so the card keeps showing Locking/Unlocking until Nest catches up.
    @ObservationIgnored private var commanded: [String: (locked: Bool, until: Date)] = [:]

    private enum Key {
        static let issueToken = "nestprotect.issuetoken"
        static let cookie = "nestprotect.cookie"
        static let apiKey = "nestprotect.apikey"
    }

    init() {
        if let token = KeychainStore.load(Key.issueToken), let cookie = KeychainStore.load(Key.cookie),
           let key = KeychainStore.load(Key.apiKey), !token.isEmpty, !cookie.isEmpty {
            client = NestProtectClient(credentials: NestProtectCredentials(issueToken: token, cookie: cookie, apiKey: key))
            status = .connecting
        }
    }

    var isConnected: Bool { client != nil }

    /// Signs in and reads the Protects. Returns an error message, or nil on success.
    func connect(issueToken: String, cookie: String, apiKey: String) async -> String? {
        let credentials = NestProtectCredentials(issueToken: issueToken, cookie: cookie, apiKey: apiKey)
        guard !credentials.issueToken.isEmpty, !credentials.cookie.isEmpty, !credentials.apiKey.isEmpty else {
            return "Fill in all three boxes."
        }
        let candidate = NestProtectClient(credentials: credentials)
        status = .connecting
        do {
            let found = try await candidate.fetch()
            KeychainStore.save(credentials.issueToken, for: Key.issueToken)
            KeychainStore.save(credentials.cookie, for: Key.cookie)
            KeychainStore.save(credentials.apiKey, for: Key.apiKey)
            client = candidate
            devices = found.protects
            sensors = found.sensors
            status = .ready
            Task { await refreshLocks() }
            return nil
        } catch {
            status = client == nil ? .off : .failed(error.localizedDescription)
            return error.localizedDescription
        }
    }

    func refresh() async {
        guard let client else { return }
        do {
            let found = try await client.fetch()
            devices = found.protects
            sensors = found.sensors
            status = .ready
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    // MARK: Locks

    private func validJWT(_ client: NestProtectClient, forceNew: Bool = false) async throws -> String {
        if !forceNew, let cached = jwtCache, Date().timeIntervalSince(cached.date) < 50 * 60 { return cached.token }
        let token = try await client.lockJWT()
        jwtCache = (token, Date())
        return token
    }

    /// Reads the locks. Quietly does nothing if one read is already running.
    func refreshLocks() async {
        guard let client, !lockBusy else { return }
        lockBusy = true
        defer { lockBusy = false }
        do {
            var found: [NestLock]
            do {
                found = try await client.observeLocks(jwt: try await validJWT(client))
            } catch NestProtectError.http(let code, _) where code == 401 || code == 403 {
                found = try await client.observeLocks(jwt: try await validJWT(client, forceNew: true))
            }
            let now = Date()
            for index in found.indices {
                guard let pending = commanded[found[index].id] else { continue }
                let settled = found[index].isLocked == pending.locked && !found[index].isMoving
                if settled || now > pending.until {
                    commanded[found[index].id] = nil
                } else {
                    found[index].state = pending.locked ? .locking : .unlocking
                }
            }
            locks = found
            lockMessage = nil
            lockInterval = found.isEmpty ? 300 : 30
        } catch {
            jwtCache = nil
            lockMessage = "Locks: \(error.localizedDescription)"
        }
    }

    /// Locks or unlocks, then watches the lock until it settles.
    func setLock(_ id: String, locked: Bool) async {
        guard let client, let index = locks.firstIndex(where: { $0.id == id }), !locks[index].isMoving else { return }
        locks[index].state = locked ? .locking : .unlocking
        commanded[id] = (locked, Date().addingTimeInterval(30))
        lockMessage = nil
        do {
            do {
                try await client.sendLockCommand(jwt: try await validJWT(client), deviceID: id, lock: locked)
            } catch NestProtectError.http(let code, _) where code == 401 || code == 403 {
                try await client.sendLockCommand(jwt: try await validJWT(client, forceNew: true), deviceID: id, lock: locked)
            }
        } catch {
            commanded[id] = nil
            lockMessage = error.localizedDescription
            await refreshLocks()
            return
        }
        for delay in [3.0, 5.0, 8.0, 12.0] {
            try? await Task.sleep(for: .seconds(delay))
            await refreshLocks()
            if commanded[id] == nil { break }
        }
    }

    /// Checks the locks now and then while the home screen is showing.
    func runLocks() async {
        while !Task.isCancelled {
            await refreshLocks()
            try? await Task.sleep(for: .seconds(lockInterval))
        }
    }

    /// Checks again every 30 seconds while the home screen is showing.
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(30))
        }
    }

    func disconnect() {
        KeychainStore.delete(Key.issueToken)
        KeychainStore.delete(Key.cookie)
        KeychainStore.delete(Key.apiKey)
        client = nil
        devices = []
        sensors = []
        locks = []
        lockMessage = nil
        jwtCache = nil
        commanded = [:]
        status = .off
    }
}
