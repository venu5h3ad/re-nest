//
//  ThermostatDetailView.swift
//  reNest
//
//  The thermostat screen from the old Nest app: one flat, full-bleed color (orange
//  while heating, blue while cooling, dark gray otherwise), the dial, a couple of
//  readings, and a bar of functions along the bottom.
//
//  Mode is wired up. ECO, FAN, SCHEDULE and HISTORY are drawn dimmed as placeholders.
//

import SwiftUI

struct ThermostatDetailView: View {
    let id: String

    @Environment(ThermostatStore.self) private var store
    @State private var showSettings = false

    var body: some View {
        if let thermostat = store.thermostat(id: id) {
            content(thermostat)
        } else {
            ContentUnavailableView("Thermostat not found", systemImage: "thermometer.slash")
        }
    }

    private func content(_ thermostat: Thermostat) -> some View {
        ZStack {
            thermostat.color
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    ThermostatDial(
                        ambient: thermostat.ambient,
                        target: thermostat.target,
                        caption: thermostat.caption,
                        isOff: thermostat.mode == .off,
                        isLocked: thermostat.isDialLocked,
                        centerText: thermostat.centerText,
                        range: thermostat.scale.range
                    ) { newValue in
                        store.setTarget(id: thermostat.id, to: newValue)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 20)

                    if let humidity = thermostat.humidity {
                        row("Inside Humidity", "\(humidity)%")
                    }
                    if let outdoor = thermostat.outdoor {
                        row("Outside Temp.", "\(outdoor)°")
                    }
                    row("Mode", thermostat.mode.rawValue)

                    footnote(for: thermostat)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(.white)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(thermostat) }
        .navigationTitle(thermostat.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .animation(.easeInOut(duration: 0.5), value: thermostat.activity)
    }

    @ViewBuilder
    private func footnote(for thermostat: Thermostat) -> some View {
        VStack(spacing: 6) {
            if thermostat.source == .demo {
                Text("Demo thermostat — not connected to any hardware.")
            }
            if !thermostat.isOnline {
                Text("This thermostat isn't reporting right now.")
            }
            if let problem = store.problem {
                Text(problem)
            }
        }
        .font(.nest(13))
        .multilineTextAlignment(.center)
        .opacity(0.8)
        .padding(.top, 24)
        .padding(.horizontal, 24)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(NestTheme.heatDivider).frame(height: 1)
            HStack {
                Text(title)
                Spacer()
                Text(value)
            }
            .font(.nest(17))
            .padding(.vertical, 18)
            .padding(.horizontal, 24)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Bottom bar

    private func bottomBar(_ thermostat: Thermostat) -> some View {
        HStack(spacing: 0) {
            modeMenu(thermostat)
            placeholder("tool-eco", "ECO")
            placeholder("tool-fan", "FAN")
            placeholder("tool-schedule", "SCHEDULE")
            placeholder("tool-history", "HISTORY")
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(thermostat.color.overlay(Color.black.opacity(0.10)).ignoresSafeArea(edges: .bottom))
        .foregroundStyle(.white)
    }

    private func modeMenu(_ thermostat: Thermostat) -> some View {
        Menu {
            ForEach(Thermostat.Mode.allCases) { mode in
                Button {
                    store.setMode(id: thermostat.id, to: mode)
                } label: {
                    if thermostat.mode == mode {
                        Label(mode.rawValue, systemImage: "checkmark")
                    } else {
                        Text(mode.rawValue)
                    }
                }
            }
        } label: {
            barItem(symbol(for: thermostat.mode), "MODE")
        }
        .frame(maxWidth: .infinity)
    }

    private func symbol(for mode: Thermostat.Mode) -> String {
        switch mode {
        case .heat: "flame.fill"
        case .cool: "snowflake"
        case .range: "thermometer.variable"
        case .off: "power"
        }
    }

    private func placeholder(_ symbol: String, _ title: String) -> some View {
        barItem(symbol, title)
            .opacity(0.45)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    /// A bar image from the asset catalog (names starting "tool-"), or an SF Symbol.
    @ViewBuilder
    private func barIcon(_ name: String) -> some View {
        if name.hasPrefix("tool-") {
            Image(name).resizable().scaledToFit().frame(width: 24, height: 24)
        } else {
            Image(systemName: name).font(.system(size: 22))
        }
    }

    private func barItem(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: 4) {
            barIcon(symbol)
                .frame(height: 26)
            Text(title)
                .font(.nest(10.5, .medium))
                .tracking(0.8)
        }
        .foregroundStyle(.white)
    }
}
