//
//  ProductCards.swift
//  reNest
//
//  The home screen in the old app's layout: one scrolling page of cards, no tabs. Each card has a
//  title bar (the room or product) and a body. Cameras show their picture, thermostats a round
//  dial, and Nest Secure has everything inline: Off / Home / Away, your sensors and the Guard.
//

import SwiftUI

// MARK: - Card shell

struct RoomCard<Trailing: View, Content: View>: View {
    let title: String
    let trailing: Trailing
    let content: Content

    init(title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.nest(22))
                    .lineLimit(1)
                Spacer(minLength: 12)
                trailing
                    .font(.nest(16))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 58)
            .background(.white.opacity(0.22))

            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.14))
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Camera

struct CameraCard: View {
    let name: String
    let demo: Bool
    var isDoorbell = false

    var body: some View {
        RoomCard(title: name) {
            if isDoorbell {
                HStack(spacing: 6) {
                    Image(systemName: "bell.fill").font(.system(size: 14))
                    Text("Doorbell").font(.nest(15))
                }
            }
        } content: {
            ZStack {
                if demo {
                    SimulatedFeed(name: "")
                } else {
                    Color(hex: 0x20252B)
                    VStack(spacing: 8) {
                        Image("product-camera")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 90)
                        Text("Tap to watch live")
                            .font(.nest(14))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .clipped()
            .padding(.bottom, 8)
            .padding(.horizontal, 0)
            .allowsHitTesting(false)
        }
        .accessibilityLabel("\(name), \(isDoorbell ? "doorbell" : "camera")")
        .accessibilityHint("Opens live view and history")
    }
}

// MARK: - Thermostat

struct ThermostatCard: View {
    let thermostat: Thermostat

    var body: some View {
        RoomCard(title: thermostat.name) {
            if thermostat.isOnline { Text("\(thermostat.ambient)°") }
        } content: {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(colored ? thermostat.color : Color(hex: 0x30363B).opacity(0.88))
                        if colored {
                            Text(label)
                                .font(.nest(46))
                                .foregroundStyle(.white)
                        } else if thermostat.isOnline && thermostat.mode != .off {
                            // Resting: the old app shows waves, not a number.
                            Image(systemName: "water.waves")
                                .font(.system(size: 42, weight: .light))
                                .foregroundStyle(.white.opacity(0.9))
                        } else {
                            Text(thermostat.isOnline ? "Off" : "—")
                                .font(.nest(24))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .frame(width: 112, height: 112)
                    .overlay(alignment: .bottom) {
                        if thermostat.isEco {
                            Image("eco-leaf-green")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .offset(y: -12)
                        }
                    }
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

                    Text("Thermostat")
                        .font(.nest(18))
                        .foregroundStyle(.white)
                }
                Text(status)
                    .font(.nest(14))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .accessibilityLabel("\(thermostat.name), \(thermostat.summary)")
    }

    private var colored: Bool {
        thermostat.isOnline && (thermostat.activity == .heating || thermostat.activity == .cooling)
    }

    private var status: String {
        if !thermostat.isOnline { return "Offline" }
        switch thermostat.activity {
        case .heating: return "Heating to \(thermostat.target)°"
        case .cooling: return "Cooling to \(thermostat.target)°"
        case .idle: return "Set to \(thermostat.target)°"
        case .off: return "Off"
        }
    }

    private var label: String {
        if !thermostat.isOnline { return "—" }
        if thermostat.mode == .off { return "Off" }
        if let text = thermostat.centerText { return text }
        return "\(thermostat.target)"
    }
}

// MARK: - Temperature sensor

struct TempSensorCard: View {
    let sensor: TempSensor
    let scale: TemperatureScale

    var body: some View {
        RoomCard(title: sensor.name) {
            Text("\(sensor.display(in: scale))°")
        } content: {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Color(hex: 0x30363B).opacity(0.88))
                        Image(systemName: "thermometer.medium")
                            .font(.system(size: 42, weight: .light))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .frame(width: 112, height: 112)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    Text("Temperature Sensor")
                        .font(.nest(16))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(sensor.display(in: scale))\(scale.symbol)")
                    if let battery = sensor.battery { Text("Battery \(battery)%") }
                }
                .font(.nest(14))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .accessibilityLabel("\(sensor.name), temperature sensor, \(sensor.display(in: scale)) degrees")
    }
}

// MARK: - Lock (demo only)

struct LockCard: View {
    let lock: NestLock
    let onToggle: () -> Void

    var body: some View {
        RoomCard(title: lock.name) {
            Text(lock.statusText)
        } content: {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Color(hex: 0x30363B).opacity(0.88))
                        if lock.isMoving {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: lock.isLocked ? "lock.fill" : "lock.open.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 112, height: 112)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    Text("Lock")
                        .font(.nest(18))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Battery \(lock.battery)%")
                        .font(.nest(14))
                        .foregroundStyle(.white.opacity(0.8))
                    Button(action: onToggle) {
                        Text(lock.isLocked ? "Unlock" : "Lock")
                            .font(.nest(16, .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(height: 38)
                            .background(Capsule().fill(Color(hex: 0x1A73E8)))
                    }
                    .buttonStyle(.plain)
                    .disabled(lock.isMoving)
                }
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Protect

struct ProtectCard: View {
    let device: ProtectDevice

    var body: some View {
        RoomCard(title: device.name) {
            EmptyView()
        } content: {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    puck
                        .frame(width: 112, height: 112)
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    Text("Protect")
                        .font(.nest(17))
                        .foregroundStyle(.white)
                }
                Text(device.statusText)
                    .font(.nest(14))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .accessibilityLabel("\(device.name), Protect, \(device.statusText)")
    }

    @ViewBuilder
    private var puck: some View {
        switch device.level {
        case .ok:
            Image("protect-puck-ok").resizable().scaledToFit()
        case .emergency:
            Image("protect-puck-emergency").resizable().scaledToFit()
        case .headsUp:
            ZStack {
                Circle().fill(Color(hex: 0xF7F7F7))
                Circle().stroke(device.color, lineWidth: 7).padding(14)
            }
        }
    }
}

// MARK: - Nest Secure, all inline

struct SecureCard: View {
    @Environment(SecureStore.self) private var secure
    @State private var showPin = false
    @State private var message: String?

    private var status: GuardStatus? { secure.status }

    private var canControl: Bool {
        !secure.isBusy && secure.visual != .offline && secure.visual != .unknown
    }

    var body: some View {
        RoomCard(title: "Nest Secure") {
            NavigationLink(value: HomeView.Route.secure) {
                HStack(spacing: 4) {
                    Text(secure.visual.word)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                }
            }
            .buttonStyle(.plain)
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(.black.opacity(0.3))
                        Circle().stroke(secure.visual.ringColor, lineWidth: 3)
                        if secure.visual == .off {
                            Image("lock-white").resizable().scaledToFit().frame(width: 38).opacity(0.5)
                        } else {
                            Image(systemName: secure.visual.heroSymbol)
                                .font(.system(size: 36))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 96, height: 96)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(secure.visual.title)
                            .font(.nest(20))
                        subtitle
                            .font(.nest(14))
                            .opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    Spacer(minLength: 0)
                }

                if secure.connection == .rejected {
                    notice("Your server didn't accept the access key. Run setup again from Settings.")
                }
                if case .reconnecting = secure.connection {
                    notice("Can't reach your server right now. Retrying…")
                }

                modePicker

                if let message { notice(message) }

                let detects = status?.detects ?? []
                if !detects.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(detects) { sensor in
                            if secure.demo {
                                Button { secure.demoToggle(sensor.id) } label: { SensorRow(sensor: sensor) }
                                    .buttonStyle(.plain)
                            } else {
                                SensorRow(sensor: sensor)
                            }
                        }
                        if secure.demo {
                            Text("Demo: tap a sensor to open or close it. While armed, that sets off the alarm.")
                                .font(.nest(12))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .foregroundStyle(.white)
                    .font(.nest(16))
                    .padding(.top, 4)
                }

                if let status {
                    guardLine(status)
                }
            }
            .padding(14)
        }
        .sheet(isPresented: $showPin) {
            PinPadSheet(title: "Enter your passcode", actionTitle: "Turn off alarm") { pin in
                await secure.disarm(pin: pin)
            }
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        switch secure.visual {
        case .arming:
            if let status { ArmingCountdown(status: status) }
        case .alarm:
            Text(status?.triggerSummary ?? secure.lastAlarm?.source ?? "Alarm triggered")
        case .prealarm:
            Text("Enter your passcode to stop the alarm")
        case .offline:
            Text("Press the ⓘ button on top of Nest Guard to wake it")
        case .unknown:
            Text(secure.connectionText)
        case .off, .home, .away:
            Text(openSummary)
        }
    }

    private var openSummary: String {
        let detects = status?.detects ?? []
        if detects.isEmpty { return "No sensors paired yet" }
        let open = detects.filter(\.isOpen)
        if open.isEmpty { return "All doors and windows closed" }
        if open.count == 1 { return "\(open[0].displayName) is open" }
        return "\(open.count) sensors are open"
    }

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(ArmMode.allCases) { mode in
                let selected = secure.armMode == mode && canControl
                Button { select(mode) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 21, weight: .light))
                        Text(mode.shortTitle)
                            .font(.nest(13))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selected ? Color.white.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                .disabled(!canControl)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
        .opacity(canControl ? 1 : 0.6)
        .overlay { if secure.isBusy { ProgressView().tint(.white) } }
    }

    private func select(_ mode: ArmMode) {
        message = nil
        if mode == .disarmed {
            if secure.armMode != .disarmed || secure.visual == .arming { showPin = true }
            return
        }
        guard mode != secure.armMode || secure.visual == .arming else { return }
        Task { message = await secure.arm(mode) }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.nest(14))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 3))
    }

    private func guardLine(_ status: GuardStatus) -> some View {
        var parts: [String] = [status.acPresent ? "Plugged in" : "On backup battery"]
        if let percent = status.batteryPercent { parts.append("battery \(percent)%") }
        parts.append(status.isTampered ? "tampered" : "no tamper")
        if !status.blockingIssues.isEmpty { parts.append(status.blockingIssues.joined(separator: ", ")) }
        return Text("Nest Guard · " + parts.joined(separator: " · "))
            .font(.nest(12))
            .foregroundStyle(.white.opacity(0.65))
    }
}
