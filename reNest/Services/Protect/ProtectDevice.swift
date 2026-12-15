//
//  ProtectDevice.swift
//  reNest
//
//  Nest Protect smoke and CO alarms. There is no live connection for these yet, so they only
//  exist in the demo home, where they are fully simulated (see ThermostatStore.protects).
//

import SwiftUI

nonisolated struct ProtectDevice: Identifiable, Equatable, Sendable {
    enum Level { case ok, headsUp, emergency }
    enum Alarm { case smoke, co }

    let id: String
    var name: String
    var wired: Bool
    var battery: Int?
    var batteryLow = false
    var wifiOnline = true
    var alarm: Alarm?
    var preAlarm = false       // the early "heads-up" warning before a full alarm
    var hushed = false
    var lastChecked: Date?

    var level: Level {
        if alarm != nil { return preAlarm ? .headsUp : .emergency }
        if !wifiOnline || batteryLow { return .headsUp }
        return .ok
    }

    var statusText: String {
        if let alarm {
            if hushed { return "Hushed" }
            if preAlarm { return alarm == .smoke ? "Heads-up: smoke" : "Heads-up: carbon monoxide" }
            return alarm == .smoke ? "Smoke detected" : "Carbon monoxide detected"
        }
        if !wifiOnline { return "Offline" }
        if batteryLow { return "Replace batteries soon" }
        return "All clear"
    }

    @MainActor var color: Color {
        switch level {
        case .ok: Color(hex: 0x3FAE49)
        case .headsUp: Color(hex: 0xF2B21B)
        case .emergency: Color(hex: 0xE53935)
        }
    }

    static let demo: [ProtectDevice] = [
        ProtectDevice(id: "demo-protect-1", name: "Hallway", wired: true, battery: 100),
        ProtectDevice(id: "demo-protect-2", name: "Kitchen", wired: false, battery: 88),
        ProtectDevice(id: "demo-protect-3", name: "Basement", wired: false, battery: 14, batteryLow: true),
    ]
}
