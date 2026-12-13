//
//  HomeView.swift
//  reNest
//
//  The home screen in the spirit of the old Nest app: the logo up top, then one soft
//  card per device. Each card previews the device's color and state.
//

import SwiftUI

struct HomeView: View {
    enum Route: Hashable {
        case thermostat
        case secure
    }

    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatModel.self) private var thermostat
    @AppStorage("setupComplete") private var setupComplete = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    NavigationLink(value: Route.thermostat) {
                        ThermostatTile()
                    }
                    .buttonStyle(.plain)

                    if secure.isConfigured {
                        NavigationLink(value: Route.secure) {
                            SecureTile()
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            setupComplete = false
                        } label: {
                            AddSecureTile()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Image("renest-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 24)
                        .accessibilityLabel("reNest")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .thermostat: ThermostatDetailView()
                case .secure: SecureDetailView()
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
        .task { await thermostat.runSimulation() }
    }
}

// MARK: - Tiles

private struct ThermostatTile: View {
    @Environment(ThermostatModel.self) private var thermostat

    var body: some View {
        NestCard {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(thermostat.gradient)
                    Text(thermostat.mode == .off ? "OFF" : "\(thermostat.target)°")
                        .font(.system(size: thermostat.mode == .off ? 20 : 28, weight: .light))
                        .foregroundStyle(.white)
                }
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Thermostat")
                        .font(.headline)
                    Text(thermostat.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Demo")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(NestTheme.logoGray)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SecureTile: View {
    @Environment(SecureStore.self) private var secure

    var body: some View {
        NestCard {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(secure.visual.gradient)
                    Image(systemName: secure.visual.symbol)
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(.white)
                }
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Nest Secure")
                        .font(.headline)
                    Text(secure.visual.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let warning = secure.connectionWarning {
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AddSecureTile: View {
    var body: some View {
        NestCard {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(NestTheme.logoGray.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(NestTheme.logoGray)
                }
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Add Nest Secure")
                        .font(.headline)
                    Text("Connect your Nest Guard through your own server")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
