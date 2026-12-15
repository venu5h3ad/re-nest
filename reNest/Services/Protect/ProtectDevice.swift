//
//  ProtectDevice.swift
//  reNest
//
//  Nest Protect smoke and CO alarms. There is no live connection for these yet, so they only
//  appear in the demo home; the home screen explains that when you have none.
//

import SwiftUI

struct ProtectDevice: Identifiable, Equatable {
    enum Level { case ok, headsUp, emergency }

    let id: String
    var name: String
    var wired: Bool
    var battery: Int?          // nil when wired with no backup reading
    var batteryLow = false
    var wifiOnline = true

    var level: Level {
        if !wifiOnline || batteryLow { return .headsUp }
        return .ok
    }

    var statusText: String {
        if !wifiOnline { return "Offline" }
        if batteryLow { return "Replace batteries soon" }
        return "All clear"
    }

    var color: Color {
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
