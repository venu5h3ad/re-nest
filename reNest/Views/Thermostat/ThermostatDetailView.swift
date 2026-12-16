//
//  ThermostatDetailView.swift
//  reNest
//
//  The thermostat screen from the old Nest app: one flat, full-bleed color (orange
//  while heating, blue while cooling, dark gray otherwise), the dial, a couple of
//  readings, and a bar of functions along the bottom.
//
//  MODE opens a picker, ECO and FAN toggle, SCHEDULE and HISTORY open panels.
//

import SwiftUI

struct ThermostatDetailView: View {
    let id: String

    @Environment(ThermostatStore.self) private var store
    @State private var showSettings = false
    @State private var showModes = false
    @State private var showSchedule = false
    @State private var showHistory = false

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
                        activity: thermostat.activity,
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
        .sheet(isPresented: $showModes) {
            ModeSheet(thermostat: thermostat) { store.setMode(id: thermostat.id, to: $0) }
        }
        .sheet(isPresented: $showSchedule) { ScheduleSheet(thermostat: thermostat) }
        .sheet(isPresented: $showHistory) { HistorySheet(id: thermostat.id) }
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
            Rectangle().fill(NestTheme.divider(for: thermostat.activity)).frame(height: 1)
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
            Button { showModes = true } label: { barItem(symbol(for: thermostat.mode), "MODE") }
                .frame(maxWidth: .infinity)
            Button { store.setEco(id: thermostat.id, to: !thermostat.isEco) } label: {
                barItem(thermostat.isEco ? "eco-leaf-green" : "tool-eco", "ECO")
                    .opacity(thermostat.isEco ? 1 : 0.7)
            }
            .frame(maxWidth: .infinity)
            .accessibilityValue(thermostat.isEco ? "On" : "Off")
            Button { store.setFan(id: thermostat.id, on: !thermostat.fanOn) } label: {
                barItem("tool-fan", "FAN")
                    .opacity(thermostat.fanOn ? 1 : 0.7)
                    .overlay(alignment: .topTrailing) {
                        if thermostat.fanOn { Circle().fill(.white).frame(width: 7, height: 7).offset(x: 6, y: 2) }
                    }
            }
            .frame(maxWidth: .infinity)
            .accessibilityValue(thermostat.fanOn ? "On" : "Off")
            Button { showSchedule = true } label: { barItem("tool-schedule", "SCHEDULE") }
                .frame(maxWidth: .infinity)
            Button { showHistory = true } label: { barItem("tool-history", "HISTORY") }
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(thermostat.color.overlay(Color.black.opacity(0.10)).ignoresSafeArea(edges: .bottom))
        .foregroundStyle(.white)
    }

    private func symbol(for mode: Thermostat.Mode) -> String {
        switch mode {
        case .heat: "mode-heat"
        case .cool: "mode-cool"
        case .range: "mode-range"
        case .off: "power"
        }
    }

    /// A bar image from the asset catalog (names starting "tool-"), or an SF Symbol.
    @ViewBuilder
    private func barIcon(_ name: String) -> some View {
        if let mode = Thermostat.Mode.allCases.first(where: { symbol(for: $0) == name }), mode != .off {
            ModeBadge(mode: mode, size: 28)
        } else if name.hasPrefix("tool-") || name.hasPrefix("mode-") || name.hasPrefix("eco-") {
            Image(name)
                .resizable()
                .renderingMode(name.hasPrefix("mode-") ? .template : .original)
                .scaledToFit()
                .frame(width: 24, height: 24)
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
