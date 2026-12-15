//
//  SecureModels.swift
//  reNest
//
//  Wire models for the nest-secure-resurrection REST/SSE API
//  (https://github.com/osahum/nest-secure-resurrection).
//
//  Every field is decoded leniently, so a newer or older server never breaks
//  the whole screen. Types are `nonisolated` because this project defaults to
//  main-actor isolation and these are decoded off the UI path.
//

import Foundation

nonisolated enum ArmMode: String, CaseIterable, Identifiable, Sendable {
    case disarmed = "DISARMED"
    case home = "HOME_AND_GUARDING"
    case away = "AWAY_AND_GUARDING"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .disarmed: "Off"
        case .home: "Home & Guarding"
        case .away: "Away & Guarding"
        }
    }

    var shortTitle: String {
        switch self {
        case .disarmed: "Off"
        case .home: "Home"
        case .away: "Away"
        }
    }

    var symbol: String {
        switch self {
        case .disarmed: "lock.open"
        case .home: "house"
        case .away: "figure.walk"
        }
    }

    static func fromWire(_ value: String?) -> ArmMode {
        guard let value, let mode = ArmMode(rawValue: value.uppercased()) else { return .disarmed }
        return mode
    }
}

nonisolated enum ArmState: String, Sendable {
    case disarmed = "DISARMED"
    case arming = "ARMING"
    case armed = "ARMED"

    static func fromWire(_ value: String?) -> ArmState {
        guard let value, let state = ArmState(rawValue: value.uppercased()) else { return .disarmed }
        return state
    }
}

nonisolated enum AlarmState: String, Sendable {
    case notAlarming = "NOT_ALARMING"
    case prealarming = "PREALARMING"
    case alarming = "ALARMING"

    var urgency: Int {
        switch self {
        case .notAlarming: 0
        case .prealarming: 1
        case .alarming: 2
        }
    }

    static func fromWire(_ value: String?) -> AlarmState {
        guard let value, let state = AlarmState(rawValue: value.uppercased()) else { return .notAlarming }
        return state
    }
}

// MARK: - Lenient decoding helpers

/// Decodes to `nil` instead of throwing, so one odd array element can't fail the whole status.
nonisolated private struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

nonisolated private struct Labeled: Decodable {
    var label = ""

    private enum CodingKeys: String, CodingKey { case label }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
    }
}

// MARK: - Status

nonisolated struct DetectSensor: Decodable, Equatable, Identifiable, Sendable {
    var nodeId = ""
    var placement = "DOOR"
    var whereLabel = ""
    var fixtureLabel = ""
    var online = true
    var openCloseState = ""
    var motionDetected = false
    var batteryStatus = ""
    var batteryDegraded = false
    var isTampered = false

    var id: String { nodeId }

    init() {}

    var displayName: String {
        if !fixtureLabel.isEmpty { return fixtureLabel }
        if !whereLabel.isEmpty { return whereLabel }
        return "Nest Detect"
    }

    var isOpen: Bool { openCloseState.uppercased() == "OPEN" }

    var batteryNeedsAttention: Bool {
        batteryDegraded || ["LOW", "VERY_LOW", "CRITICAL", "DEPLETED"].contains(batteryStatus.uppercased())
    }

    private enum CodingKeys: String, CodingKey {
        case placement, online
        case nodeId = "node_id"
        case whereLabel = "where_label"
        case fixtureLabel = "fixture_label"
        case openCloseState = "open_close_state"
        case motionDetected = "motion_detected"
        case batteryStatus = "battery_status"
        case batteryDegraded = "battery_degraded"
        case tamperState = "tamper_state"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nodeId = try c.decodeIfPresent(String.self, forKey: .nodeId) ?? ""
        placement = (try c.decodeIfPresent(String.self, forKey: .placement) ?? "DOOR").uppercased()
        whereLabel = try c.decodeIfPresent(String.self, forKey: .whereLabel) ?? ""
        fixtureLabel = try c.decodeIfPresent(String.self, forKey: .fixtureLabel) ?? ""
        online = try c.decodeIfPresent(Bool.self, forKey: .online) ?? true
        openCloseState = try c.decodeIfPresent(String.self, forKey: .openCloseState) ?? ""
        motionDetected = try c.decodeIfPresent(Bool.self, forKey: .motionDetected) ?? false
        batteryStatus = try c.decodeIfPresent(String.self, forKey: .batteryStatus) ?? ""
        batteryDegraded = try c.decodeIfPresent(Bool.self, forKey: .batteryDegraded) ?? false
        isTampered = (try c.decodeIfPresent(String.self, forKey: .tamperState))?.uppercased() == "TAMPERED"
    }
}

nonisolated struct GuardStatus: Decodable, Equatable, Sendable {
    var online = false
    var armMode: ArmMode = .disarmed
    var armState: ArmState = .disarmed
    var alarmState: AlarmState = .notAlarming
    var exitAllowanceSec = 60
    var expectedArmTimeMs: Int64?
    var triggerSummary: String?
    var isTampered = false
    var blockingIssues: [String] = []
    var acPresent = true
    var batteryPercent: Int?
    var detects: [DetectSensor] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case online, power, detects
        case armMode = "arm_mode"
        case armState = "arm_state"
        case alarmState = "alarm_state"
        case panicState = "panic_state"
        case combinedAlarmState = "combined_alarm_state"
        case exitAllowanceSec = "exit_allowance_sec"
        case expectedArmTimeMs = "expected_arm_time_ms"
        case triggerSummary = "trigger_summary"
        case tamperState = "tamper_state"
        case blockingIssues = "blocking_issues"
    }

    private enum PowerKeys: String, CodingKey {
        case acPresent = "ac_present"
        case batteryPercent = "battery_pct"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        online = try c.decodeIfPresent(Bool.self, forKey: .online) ?? false
        armMode = ArmMode.fromWire(try c.decodeIfPresent(String.self, forKey: .armMode))
        armState = ArmState.fromWire(try c.decodeIfPresent(String.self, forKey: .armState))

        // The server reports intrusion and panic alarms separately; show whichever is worse.
        let alarm = AlarmState.fromWire(try c.decodeIfPresent(String.self, forKey: .alarmState))
        let panic = AlarmState.fromWire(try c.decodeIfPresent(String.self, forKey: .panicState))
        if let combined = try c.decodeIfPresent(String.self, forKey: .combinedAlarmState), !combined.isEmpty {
            alarmState = AlarmState.fromWire(combined)
        } else {
            alarmState = panic.urgency > alarm.urgency ? panic : alarm
        }

        exitAllowanceSec = try c.decodeIfPresent(Int.self, forKey: .exitAllowanceSec) ?? 60
        expectedArmTimeMs = try c.decodeIfPresent(Int64.self, forKey: .expectedArmTimeMs)
        triggerSummary = try c.decodeIfPresent(String.self, forKey: .triggerSummary)
        isTampered = (try c.decodeIfPresent(String.self, forKey: .tamperState))?.uppercased() == "TAMPERED"
        blockingIssues = (try c.decodeIfPresent([Lossy<Labeled>].self, forKey: .blockingIssues) ?? [])
            .compactMap { $0.value?.label }
            .filter { !$0.isEmpty }

        if let power = try? c.nestedContainer(keyedBy: PowerKeys.self, forKey: .power) {
            acPresent = (try? power.decodeIfPresent(Bool.self, forKey: .acPresent)) ?? true
            batteryPercent = try? power.decodeIfPresent(Int.self, forKey: .batteryPercent)
        }

        detects = (try c.decodeIfPresent([Lossy<DetectSensor>].self, forKey: .detects) ?? [])
            .compactMap { $0.value }
    }
}

// MARK: - Other responses

nonisolated struct AlarmPayload: Decodable, Equatable, Sendable {
    var level = "ALARMING"
    var source = "Nest Guard"

    private enum CodingKeys: String, CodingKey { case level, source }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decodeIfPresent(String.self, forKey: .level) ?? "ALARMING"
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "Nest Guard"
    }
}

nonisolated struct HealthResponse: Decodable, Sendable {
    var ok = false
    var guardConnected = false
    var product = "Nest Guard"

    private enum CodingKeys: String, CodingKey {
        case ok, product
        case guardConnected = "guard_connected"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = try c.decodeIfPresent(Bool.self, forKey: .ok) ?? false
        guardConnected = try c.decodeIfPresent(Bool.self, forKey: .guardConnected) ?? false
        product = try c.decodeIfPresent(String.self, forKey: .product) ?? "Nest Guard"
    }
}

nonisolated struct CommandResult: Decodable, Sendable {
    var ok = false
    var outcome = ""
    var detail = ""
    var error: String?
    var blockingIssues: [String] = []

    private enum CodingKeys: String, CodingKey {
        case ok, outcome, detail, error
        case blockingIssues = "blocking_issues"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = try c.decodeIfPresent(Bool.self, forKey: .ok) ?? false
        outcome = try c.decodeIfPresent(String.self, forKey: .outcome) ?? ""
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        error = try c.decodeIfPresent(String.self, forKey: .error)
        blockingIssues = (try c.decodeIfPresent([Lossy<Labeled>].self, forKey: .blockingIssues) ?? [])
            .compactMap { $0.value?.label }
            .filter { !$0.isEmpty }
    }

    /// Something a person can read when the Guard refuses a command.
    var userMessage: String {
        if let error, !error.isEmpty { return error }
        if !blockingIssues.isEmpty { return "Can't arm yet: " + blockingIssues.joined(separator: ", ") + "." }
        if !detail.isEmpty { return detail }
        if !outcome.isEmpty { return outcome.replacingOccurrences(of: "_", with: " ").capitalized }
        return "Nest Guard didn't accept that command."
    }
}
