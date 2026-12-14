//
//  SettingsView.swift
//  reNest
//

import SwiftUI

struct SettingsView: View {
    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showAddProduct = false
    @AppStorage("setupComplete") private var setupComplete = false
    @State private var pendingDisconnect: Disconnect?

    private enum Disconnect: Identifiable {
        case noLongerEvil, homebridge, homeKit, nestAccount, secure
        var id: Self { self }

        var title: String {
            switch self {
            case .noLongerEvil: "Disconnect NoLongerEvil?"
            case .homebridge: "Disconnect Homebridge?"
            case .homeKit: "Stop using Apple Home?"
            case .nestAccount: "Disconnect your Nest account?"
            case .secure: "Disconnect Nest Secure?"
            }
        }

        var message: String {
            switch self {
            case .noLongerEvil: "reNest forgets this server and its API key. Your thermostat itself isn't changed."
            case .homebridge: "reNest forgets this Homebridge address and password. Homebridge itself isn't changed."
            case .homeKit: "reNest stops reading cameras, Protect and thermostats from Apple Home. Your Home setup isn't changed."
            case .nestAccount: "reNest deletes the saved Google Home refresh token from this phone. Your Google account isn't changed."
            case .secure: "reNest forgets this server and its access key. Your Nest Guard itself isn't changed."
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Products") {
                    if let address = store.nleAddress {
                        LabeledContent("NoLongerEvil", value: address)
                        Button("Disconnect NoLongerEvil", role: .destructive) { pendingDisconnect = .noLongerEvil }
                    }
                    if let address = store.homebridgeAddress {
                        LabeledContent("Homebridge", value: address)
                        Button("Disconnect Homebridge", role: .destructive) { pendingDisconnect = .homebridge }
                    }
                    if store.homeKit.isEnabled {
                        let kit = store.homeKit
                        LabeledContent("Apple Home", value: kit.status == .ready
                            ? "\(kit.thermostats.count) thermostats, \(kit.protects.count) Protect, \(kit.cameras.count) cameras"
                            : (kit.status == .denied ? "Access not allowed" : "Waiting…"))
                        Button("Stop using Apple Home", role: .destructive) { pendingDisconnect = .homeKit }
                    }
                    if store.nestCloud.isEnabled {
                        let cloud = store.nestCloud
                        LabeledContent("Nest account", value: {
                            switch cloud.status {
                            case .ready: "\(cloud.cameras.count) cameras"
                            case .connecting: "Connecting…"
                            case .failed(let message): message
                            case .off: ""
                            }
                        }())
                        Button("Disconnect Nest account", role: .destructive) { pendingDisconnect = .nestAccount }
                    }
                    if let config = secure.config {
                        LabeledContent("Nest Secure", value: config.homeName)
                        LabeledContent("Server", value: config.baseURL)
                        LabeledContent("Status", value: secure.connectionText)
                        Button("Disconnect Nest Secure", role: .destructive) { pendingDisconnect = .secure }
                    }
                    if store.demoEnabled {
                        Toggle("Demo thermostat", isOn: Binding(get: { store.demoEnabled }, set: { store.setDemo($0) }))
                    }
                    if store.nleAddress == nil, store.homebridgeAddress == nil, !store.homeKit.isEnabled, !store.nestCloud.isEnabled, secure.config == nil, !store.demoEnabled {
                        Text("Nothing added yet.").foregroundStyle(.secondary)
                    }
                    Button("Add a product") { showAddProduct = true }
                    Button("Run setup again") {
                        setupComplete = false
                        dismiss()
                    }
                }

                if let problem = store.problem {
                    Section("Last problem") {
                        Text(problem).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section("About") {
                    Text("reNest is an unofficial app and isn't affiliated with Google or Nest. It controls your own hardware through servers you run: NoLongerEvil for Gen 1/2 thermostats, Homebridge with Nest Accfactory for Nest accounts, and nest-secure-resurrection for Nest Secure. Those are community projects with no warranty, and none of this is a certified alarm system. Keep working smoke and CO alarms.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("NoLongerEvil", destination: URL(string: "https://github.com/codykociemba/NoLongerEvil-Thermostat")!)
                    Link("Nest Accfactory", destination: URL(string: "https://github.com/n0rt0nthec4t/homebridge-nest-accfactory")!)
                    Link("nest-secure-resurrection", destination: URL(string: "https://github.com/osahum/nest-secure-resurrection")!)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showAddProduct) {
                SetupFlowView(startAtProducts: true) { showAddProduct = false }
            }
            .confirmationDialog(
                pendingDisconnect?.title ?? "",
                isPresented: Binding(get: { pendingDisconnect != nil }, set: { if !$0 { pendingDisconnect = nil } }),
                titleVisibility: .visible,
                presenting: pendingDisconnect
            ) { item in
                Button("Disconnect", role: .destructive) {
                    switch item {
                    case .noLongerEvil: store.disconnectNLE()
                    case .homebridge: store.disconnectHomebridge()
                    case .homeKit: store.disconnectHomeKit()
                    case .nestAccount: store.nestCloud.disconnect()
                    case .secure: secure.forget()
                    }
                }
            } message: { item in
                Text(item.message)
            }
        }
    }
}
