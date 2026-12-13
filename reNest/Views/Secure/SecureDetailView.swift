//
//  SecureDetailView.swift
//  reNest
//
//  The Nest Secure screen: one big status, Off / Home / Away, then your sensors.
//  The background color follows the alarm state. Turning the alarm off asks for
//  your passcode; arming doesn't.
//

import SwiftUI

struct SecureDetailView: View {
    @Environment(SecureStore.self) private var secure
    @State private var showPin = false
    @State private var message: String?

    private var status: GuardStatus? { secure.status }

    var body: some View {
        ZStack {
            secure.visual.gradient
                .ignoresSafeArea()
                .id(secure.visual)
                .transition(.opacity)

            ScrollView {
                VStack(spacing: 24) {
                    hero

                    if secure.connection == .rejected {
                        notice("Your server didn't accept the access key. Run setup again from Settings.")
                    }
                    if case .reconnecting = secure.connection {
                        notice("Can't reach your server right now. Retrying…")
                    }

                    modePicker

                    if let message {
                        notice(message)
                    }

                    sensors

                    if status != nil {
                        guardHealth
                    }

                    Text("Controlled through your own nest-secure-resurrection server. This is an unofficial community project, not a certified alarm system.")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .opacity(0.75)
                        .padding(.horizontal)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .refreshable { await secure.refresh() }
        }
        .foregroundStyle(.white)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .animation(.easeInOut(duration: 0.4), value: secure.visual)
        .sheet(isPresented: $showPin) {
            PinPadSheet(title: "Enter your passcode", actionTitle: "Turn off alarm") { pin in
                await secure.disarm(pin: pin)
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(.white.opacity(0.12))
                Circle().stroke(.white.opacity(0.35), lineWidth: 1.5)
                Image(systemName: secure.visual.symbol)
                    .font(.system(size: 64, weight: .ultraLight))
            }
            .frame(width: 168, height: 168)

            Text(secure.visual.title)
                .font(.system(size: 34, weight: .light))
                .multilineTextAlignment(.center)

            subtitle
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .opacity(0.9)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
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

    // MARK: Mode picker

    private var canControl: Bool {
        !secure.isBusy && secure.visual != .offline && secure.visual != .unknown
    }

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(ArmMode.allCases) { mode in
                let selected = secure.armMode == mode && canControl
                Button {
                    select(mode)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 22, weight: .light))
                        Text(mode.shortTitle)
                            .font(.footnote)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        selected ? Color.white.opacity(0.25) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canControl)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(canControl ? 1 : 0.6)
        .overlay {
            if secure.isBusy { ProgressView().tint(.white) }
        }
    }

    private func select(_ mode: ArmMode) {
        message = nil
        if mode == .disarmed {
            if secure.armMode != .disarmed || secure.visual == .arming { showPin = true }
            return
        }
        guard mode != secure.armMode || secure.visual == .arming else { return }
        Task {
            message = await secure.arm(mode)
        }
    }

    // MARK: Panels

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .opacity(0.8)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var sensors: some View {
        panel("Sensors") {
            let detects = status?.detects ?? []
            if detects.isEmpty {
                Text("No Nest Detect sensors yet. Pair them from your server's setup page.")
                    .font(.footnote)
                    .opacity(0.85)
            } else {
                ForEach(detects) { sensor in
                    SensorRow(sensor: sensor)
                }
            }
        }
    }

    private var guardHealth: some View {
        panel("Nest Guard") {
            let onBattery = status?.acPresent == false
            healthRow("Power", onBattery ? "Running on backup battery" : "Plugged in", warn: onBattery)
            if let percent = status?.batteryPercent {
                healthRow("Backup battery", "\(percent)%", warn: percent < 20)
            }
            let tampered = status?.isTampered ?? false
            healthRow("Tamper", tampered ? "Tampered" : "Secure", warn: tampered)
            if let issues = status?.blockingIssues, !issues.isEmpty {
                healthRow("Needs attention", issues.joined(separator: ", "), warn: true)
            }
        }
    }

    private func healthRow(_ label: String, _ value: String, warn: Bool) -> some View {
        HStack(alignment: .top) {
            Text(label)
            Spacer(minLength: 16)
            Text(value)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(warn ? Color.yellow : Color.white)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Rows

private struct SensorRow: View {
    let sensor: DetectSensor

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .light))
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(sensor.displayName)
                Text(statusText)
                    .font(.footnote)
                    .opacity(0.85)
            }
            Spacer()
            if sensor.batteryNeedsAttention {
                Image(systemName: "battery.25percent")
                    .foregroundStyle(.yellow)
                    .accessibilityLabel("Low battery")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch sensor.placement {
        case "DOOR": sensor.isOpen ? "door.left.hand.open" : "door.left.hand.closed"
        case "WINDOW": sensor.isOpen ? "window.vertical.open" : "window.vertical.closed"
        default: "sensor"
        }
    }

    private var statusText: String {
        if !sensor.online { return "Offline" }
        if sensor.isTampered { return "Tampered" }
        if sensor.placement == "WALL" { return sensor.motionDetected ? "Motion detected" : "No motion" }
        switch sensor.openCloseState.uppercased() {
        case "OPEN": return "Open"
        case "CLOSED": return "Closed"
        case "": return "—"
        default: return sensor.openCloseState.capitalized
        }
    }
}

private struct ArmingCountdown: View {
    let status: GuardStatus

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(label(at: context.date))
        }
    }

    private func label(at date: Date) -> String {
        guard let ms = status.expectedArmTimeMs else {
            return "Leave now — arming in about \(status.exitAllowanceSec)s"
        }
        let remaining = Int(Date(timeIntervalSince1970: Double(ms) / 1000).timeIntervalSince(date))
        guard (0...600).contains(remaining) else { return "Arming…" }
        return "Armed in \(remaining)s — time to head out"
    }
}
