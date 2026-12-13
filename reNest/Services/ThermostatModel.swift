//
//  ThermostatModel.swift
//  reNest
//
//  Demo thermostat. It isn't connected to any hardware: it just simulates a house
//  warming or cooling toward the target so the classic dial has something to do.
//  Replace this with real thermostat control when you have it.
//

import SwiftUI
import Observation

@Observable
final class ThermostatModel {
    enum Mode: String, CaseIterable, Identifiable {
        case heat = "Heat"
        case cool = "Cool"
        case off = "Off"

        var id: String { rawValue }
    }

    enum Activity {
        case heating, cooling, idle, off
    }

    static let range = 50...90

    var mode: Mode = .heat
    private(set) var target = 72
    private(set) var ambient = 69

    var activity: Activity {
        switch mode {
        case .off: .off
        case .heat: ambient < target ? .heating : .idle
        case .cool: ambient > target ? .cooling : .idle
        }
    }

    var gradient: LinearGradient {
        switch activity {
        case .heating: NestTheme.heat
        case .cooling: NestTheme.cool
        case .idle, .off: NestTheme.idle
        }
    }

    var dialLabel: String {
        switch activity {
        case .heating: "HEATING TO"
        case .cooling: "COOLING TO"
        case .idle: "SET TO"
        case .off: "THERMOSTAT"
        }
    }

    var summary: String {
        switch activity {
        case .heating: "Heating to \(target)° · now \(ambient)°"
        case .cooling: "Cooling to \(target)° · now \(ambient)°"
        case .idle: "Set to \(target)° · now \(ambient)°"
        case .off: "Off · now \(ambient)°"
        }
    }

    func setTarget(_ value: Int) {
        target = min(max(value, Self.range.lowerBound), Self.range.upperBound)
    }

    /// One simulated step: the house moves a degree toward the target while the system
    /// runs, and drifts toward the outdoor temperature otherwise.
    func tick() {
        switch activity {
        case .heating:
            ambient += 1
        case .cooling:
            ambient -= 1
        case .idle, .off:
            let outdoor = 64
            if ambient > outdoor {
                ambient -= 1
            } else if ambient < outdoor {
                ambient += 1
            }
        }
    }

    func runSimulation() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(6))
            tick()
        }
    }
}
