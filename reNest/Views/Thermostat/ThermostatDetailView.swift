//
//  ThermostatDetailView.swift
//  reNest
//
//  Full-bleed thermostat screen. The whole background changes color with what the
//  system is doing: orange when heating, blue when cooling, gray when idle or off.
//

import SwiftUI

struct ThermostatDetailView: View {
    @Environment(ThermostatModel.self) private var thermostat

    var body: some View {
        ZStack {
            thermostat.gradient
                .ignoresSafeArea()
                .id(thermostat.activity)
                .transition(.opacity)

            VStack(spacing: 28) {
                ThermostatDial(
                    ambient: thermostat.ambient,
                    target: thermostat.target,
                    label: thermostat.dialLabel,
                    isOff: thermostat.mode == .off,
                    range: ThermostatModel.range
                ) { newValue in
                    thermostat.setTarget(newValue)
                }
                .padding(.horizontal, 28)
                .padding(.top, 8)

                HStack(spacing: 44) {
                    stepButton(systemName: "minus", label: "Lower temperature", delta: -1)
                    stepButton(systemName: "plus", label: "Raise temperature", delta: 1)
                }

                modePicker

                Text("Demo thermostat — not connected to any hardware yet.")
                    .font(.footnote)
                    .opacity(0.75)

                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(.white)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .animation(.easeInOut(duration: 0.5), value: thermostat.activity)
    }

    private func stepButton(systemName: String, label: String, delta: Int) -> some View {
        Button {
            thermostat.setTarget(thermostat.target + delta)
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 26, weight: .light))
                .frame(width: 64, height: 64)
                .background(.white.opacity(0.15), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1))
        }
        .disabled(thermostat.mode == .off)
        .opacity(thermostat.mode == .off ? 0.4 : 1)
        .accessibilityLabel(label)
    }

    private var modePicker: some View {
        HStack(spacing: 10) {
            ForEach(ThermostatModel.Mode.allCases) { mode in
                Button {
                    thermostat.mode = mode
                } label: {
                    Text(mode.rawValue)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(
                            thermostat.mode == mode ? Color.white.opacity(0.28) : Color.white.opacity(0.10),
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(.white.opacity(thermostat.mode == mode ? 0.8 : 0.3), lineWidth: 1))
                }
                .accessibilityAddTraits(thermostat.mode == mode ? .isSelected : [])
            }
        }
    }
}
