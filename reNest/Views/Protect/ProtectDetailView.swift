//
//  ProtectDetailView.swift
//  reNest
//
//  A simulated Nest Protect (demo home only): status ring, the readings it reports, a Safety
//  Check that really runs and records the time, and buttons that raise and clear a smoke or CO
//  alarm so Hush and the alarm colors can be tried.
//

import SwiftUI

struct ProtectDetailView: View {
    let id: String

    @Environment(ThermostatStore.self) private var store
    @Environment(NestProtectStore.self) private var protect
    @State private var testing = false

    private var demo: Bool { store.debugHouse }
    private var device: ProtectDevice? { (demo ? store.protects : protect.devices).first { $0.id == id } }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: device?.alarm == nil ? [Color(hex: 0x2F3A45), Color(hex: 0x1B2128)] : [Color(hex: 0x8E2A28), Color(hex: 0x4A1514)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.3), value: device?.alarm)

            if let device {
                ScrollView {
                    VStack(spacing: 26) {
                        ring(device)
                        VStack(spacing: 4) {
                            Text(device.statusText).font(.nest(22))
                            Text(subtitle(device)).font(.nest(14)).foregroundStyle(.white.opacity(0.65))
                        }
                        .foregroundStyle(.white)

                        if demo, device.alarm != nil { alarmButtons(device) }

                        VStack(spacing: 0) {
                            row("Smoke", device.alarm == .smoke ? "Detected" : "Clear", warn: device.alarm == .smoke)
                            row("Carbon monoxide", device.alarm == .co ? "Detected" : "Clear", warn: device.alarm == .co)
                            row("Power", device.wired ? "Wired" : "Batteries")
                            if let battery = device.battery { row("Battery", "\(battery)%", warn: device.batteryLow) }
                            row("Wi-Fi", device.wifiOnline ? "Connected" : "Offline", warn: !device.wifiOnline)
                            row("Last Safety Check", device.lastChecked.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Never")
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.07)))
                        .padding(.horizontal, 20)

                        if demo { Button {
                            runCheck()
                        } label: {
                            HStack {
                                if testing { ProgressView().tint(.white) }
                                Text(testing ? "Testing…" : "Run Safety Check")
                            }
                            .font(.nest(17, .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(Color(hex: 0x1A73E8)))
                        }
                        .padding(.horizontal, 20)
                        .disabled(testing || device.alarm != nil) }

                        if demo, device.alarm == nil {
                            HStack(spacing: 12) {
                                simButton("Simulate smoke") { store.updateProtect(id) { $0.alarm = .smoke; $0.hushed = false } }
                                simButton("Simulate CO") { store.updateProtect(id) { $0.alarm = .co; $0.hushed = false } }
                            }
                            .padding(.horizontal, 20)
                        }

                        Text(demo ? "This is a pretend Protect. Nothing here is a real alarm." : "Read from your Nest account every 30 seconds. reNest can't hush or test this alarm, and it isn't a replacement for the Nest app's alerts.")
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .font(.nest(12)).foregroundStyle(.white.opacity(0.45))
                    }
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationTitle(device?.name ?? "Protect")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func subtitle(_ device: ProtectDevice) -> String {
        if testing { return "Testing smoke, CO and the sounder…" }
        if device.alarm != nil, !device.hushed { return "Move to fresh air and leave if you smell gas" }
        if device.hushed { return "Quiet for now. It will sound again if the air doesn't clear" }
        return demo ? "Demo Nest Protect" : "Nest Protect"
    }

    private func ring(_ device: ProtectDevice) -> some View {
        ZStack {
            Circle().fill(.black.opacity(0.3))
            Circle().stroke(device.color, lineWidth: 6)
            VStack(spacing: 4) {
                Image(systemName: device.alarm == nil ? "smoke.fill" : "exclamationmark.triangle.fill").font(.system(size: 44))
                Text(device.level == .ok ? "OK" : (device.level == .headsUp ? "Heads-up" : "Emergency"))
                    .font(.nest(20, .medium))
            }
            .foregroundStyle(.white)
        }
        .frame(width: 160, height: 160)
        .padding(.top, 24)
    }

    private func alarmButtons(_ device: ProtectDevice) -> some View {
        VStack(spacing: 12) {
            if !device.hushed {
                simButton("Hush") { store.updateProtect(id) { $0.hushed = true } }
            }
            simButton(device.alarm == .smoke ? "Smoke has cleared" : "CO has cleared") {
                store.updateProtect(id) { $0.alarm = nil; $0.hushed = false }
            }
        }
        .padding(.horizontal, 20)
    }

    private func simButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.nest(16, .medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Capsule().stroke(.white.opacity(0.6), lineWidth: 1.5))
        }
    }

    private func runCheck() {
        guard !testing else { return }
        testing = true
        Task {
            try? await Task.sleep(for: .seconds(3))
            store.updateProtect(id) { $0.lastChecked = .now }
            testing = false
        }
    }

    private func row(_ title: String, _ value: String, warn: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(warn ? Color(hex: 0xF2B21B) : .white.opacity(0.65))
        }
        .font(.nest(16))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 48)
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }
}
