//
//  NestCloudStore.swift
//  reNest
//
//  The "Nest account" connection for cameras. The phone does what Nest Accfactory does:
//  it exchanges your Google Home refresh token for an access token, asks Google Home which
//  cameras you have, and (see LiveStream.swift) sets up live video itself. No server and no
//  HomeKit involved.
//
//  The refresh token and device id are kept in the Keychain.
//

import Foundation
import Observation

@Observable
final class NestCloudStore {
    enum Status: Equatable {
        case off
        case connecting
        case ready
        case failed(String)
    }

    private(set) var status: Status = .off
    private var realCameras: [NestCamera] = []
    private var debug = false
    private var debugExtra: [NestCamera] = []
    /// The cameras to show: your real ones, or a house of pretend ones in test mode.
    var cameras: [NestCamera] {
        debug ? Self.debugCameras + debugExtra : realCameras
    }
    @ObservationIgnored private(set) var foyer: FoyerClient?

    private enum Key {
        static let refresh = "nestcloud.refreshtoken"
        static let device = "nestcloud.deviceid"
    }

    var isEnabled: Bool { status != .off || debug }

    func setDebug(_ on: Bool) {
        debug = on
        if !on { debugExtra = [] }
    }

    /// Demo only: a camera or doorbell added through the pretend setup.
    func addDebugCamera(name: String, isDoorbell: Bool) {
        debugExtra.append(NestCamera(id: "debug-added-\(UUID().uuidString.prefix(6))", name: name, streamingID: "debug", isDoorbell: isDoorbell))
    }

    static let debugCameras: [NestCamera] = [
        NestCamera(id: "debug-cam-1", name: "Front Door", streamingID: "debug"),
        NestCamera(id: "debug-cam-2", name: "Living Room", streamingID: "debug"),
        NestCamera(id: "debug-cam-3", name: "Backyard", streamingID: "debug"),
        NestCamera(id: "debug-cam-4", name: "Garage", streamingID: "debug"),
        NestCamera(id: "debug-bell-1", name: "Front Doorbell", streamingID: "debug", isDoorbell: true),
        NestCamera(id: "debug-bell-2", name: "Side Door", streamingID: "debug", isDoorbell: true),
    ]

    init() {
        if let token = KeychainStore.load(Key.refresh), !token.isEmpty {
            let device = KeychainStore.load(Key.device) ?? UUID().uuidString
            foyer = Self.makeClient(token: token, device: device)
            status = .connecting
        }
    }

    private static func makeClient(token: String, device: String) -> FoyerClient {
        FoyerClient(auth: GoogleHomeAuth(credentials: GoogleHomeCredentials(refreshToken: token, deviceID: device)))
    }

    /// Signs in and looks for cameras. Returns an error message, or nil on success.
    func connect(refreshToken: String, deviceID: String) async -> String? {
        let token = refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return "Paste the refresh token first." }
        let trimmedDevice = deviceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let device = trimmedDevice.isEmpty ? UUID().uuidString : trimmedDevice

        let client = Self.makeClient(token: token, device: device)
        status = .connecting
        do {
            let found = try await client.cameras()
            KeychainStore.save(token, for: Key.refresh)
            KeychainStore.save(device, for: Key.device)
            foyer = client
            realCameras = found
            status = .ready
            return nil
        } catch {
            status = foyer == nil ? .off : .failed(error.localizedDescription)
            return error.localizedDescription
        }
    }

    /// Re-reads the camera list for an account that is already connected.
    func refresh() async {
        guard let foyer else { return }
        do {
            realCameras = try await foyer.cameras()
            status = .ready
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func disconnect() {
        KeychainStore.delete(Key.refresh)
        KeychainStore.delete(Key.device)
        foyer = nil
        realCameras = []
        status = .off
    }

    func camera(id: String) -> NestCamera? {
        cameras.first { $0.id == id }
    }
}
