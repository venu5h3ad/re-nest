//
//  ProtectDetailView.swift
//  reNest
//
//  A pretend Nest Protect: status ring, the sensors it reports and a Safety Check that runs
//  a short pretend test. Demo home only.
//

import SwiftUI

struct ProtectDetailView: View {
    let device: ProtectDevice
    @State private var testing = false
    @State private var done = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2F3A45), Color(hex: 0x1B2128)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    ZStack {
                        Circle().fill(.black.opacity(0.3))
                        Circle().stroke(device.color, lineWidth: 6)
                        VStack(spacing: 4) {
                            Image(systemName: "smoke.fill").font(.system(size: 44))
                            Text(device.level == .ok ? "OK" : "Heads-up").font(.nest(20, .medium))
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(width: 160, height: 160)
                    .padding(.top, 24)

                    VStack(spacing: 4) {
                        Text(done ? "Safety Check complete" : device.statusText).font(.nest(22))
                        Text(testing ? "Testing smoke, CO and sounder…" : "Demo Nest Protect")
                            .font(.nest(14)).foregroundStyle(.white.opacity(0.6))
                    }
                    .foregroundStyle(.white)

                    VStack(spacing: 0) {
                        row("Smoke", "Clear")
                        row("Carbon monoxide", "Clear")
                        row("Power", device.wired ? "Wired" : "Batteries")
                        if let battery = device.battery { row("Battery", "\(battery)%", warn: device.batteryLow) }
                        row("Wi-Fi", device.wifiOnline ? "Connected" : "Offline", warn: !device.wifiOnline)
                    }
                    .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.07)))
                    .padding(.horizontal, 20)

                    Button {
                        guard !testing else { return }
                        done = false
                        testing = true
                        Task {
                            try? await Task.sleep(for: .seconds(3))
                            testing = false
                            done = true
                        }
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
                    .disabled(testing)

                    Text("This is a pretend Protect. Nothing here is a real alarm.")
                        .font(.nest(12)).foregroundStyle(.white.opacity(0.45))
                }
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(device.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(hex: 0x2F3A45), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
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
