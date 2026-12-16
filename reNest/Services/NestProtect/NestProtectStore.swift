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

    @ObservationIgnored private var client: NestProtectClient?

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
        status = .off
    }
}
