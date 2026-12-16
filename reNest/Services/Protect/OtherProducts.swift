//
//  OtherProducts.swift
//  reNest
//
//  Nest Temperature Sensors and Nest x Yale locks. Sensors are read from your Nest account along
//  with Protects. Locks have no live connection, so they exist only in the demo home.
//

import Foundation

nonisolated struct TempSensor: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var celsius: Double
    var battery: Int?

    func display(in scale: TemperatureScale) -> Int { scale.display(fromCelsius: celsius) }

    static let demo: [TempSensor] = [
        TempSensor(id: "demo-sensor-1", name: "Bedroom", celsius: 21.1, battery: 92),
        TempSensor(id: "demo-sensor-2", name: "Office", celsius: 22.2, battery: 64),
    ]
}

nonisolated struct NestLock: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable { case locked, unlocked, locking, unlocking }

    let id: String
    var name: String
    var state: State = .locked
    var battery: Int = 80

    var isLocked: Bool { state == .locked || state == .locking }
    var isMoving: Bool { state == .locking || state == .unlocking }

    var statusText: String {
        switch state {
        case .locked: "Locked"
        case .unlocked: "Unlocked"
        case .locking: "Locking…"
        case .unlocking: "Unlocking…"
        }
    }

    static let demo: [NestLock] = [
        NestLock(id: "demo-lock-1", name: "Front Door"),
        NestLock(id: "demo-lock-2", name: "Back Door", state: .unlocked, battery: 55),
    ]
}

/// A pretend product added through the demo setup, saved so it is still there next launch.
nonisolated struct AddedDemoProduct: Codable, Equatable, Sendable {
    var kind: String
    var name: String
    var id: String
}
