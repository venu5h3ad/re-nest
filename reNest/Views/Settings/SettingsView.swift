//
//  SettingsView.swift
//  reNest
//

import SwiftUI

struct SettingsView: View {
    @Environment(SecureStore.self) private var secure
    @Environment(\.dismiss) private var dismiss
    @AppStorage("setupComplete") private var setupComplete = false
    @State private var confirmDisconnect = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Nest Secure") {
                    if let config = secure.config {
                        LabeledContent("Home", value: config.homeName)
                        LabeledContent("Server", value: config.baseURL)
                        LabeledContent("Status", value: secure.connectionText)
                        Button("Disconnect Nest Secure", role: .destructive) {
                            confirmDisconnect = true
                        }
                    } else {
                        Text("Not connected.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Run setup again") {
                        setupComplete = false
                        dismiss()
                    }
                }

                Section("Thermostat") {
                    Text("The thermostat is a demo. It isn't connected to any hardware yet.")
                        .foregroundStyle(.secondary)
                }

                Section("About") {
                    Text("Nest Secure is controlled through your own nest-secure-resurrection server. It is an unofficial community project with no warranty, and it is not a certified alarm system. Keep working smoke and CO alarms.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("nest-secure-resurrection on GitHub", destination: URL(string: "https://github.com/osahum/nest-secure-resurrection")!)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Disconnect Nest Secure?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
                Button("Disconnect", role: .destructive) {
                    secure.forget()
                }
            } message: {
                Text("reNest forgets this server and its access key. Your Nest Guard itself isn't changed.")
            }
        }
    }
}
