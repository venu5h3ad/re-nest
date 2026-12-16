//
//  ThermostatSheets.swift
//  reNest
//
//  The panels behind the bar at the bottom of a thermostat: Mode, Schedule and History.
//

import SwiftUI
import Charts

// MARK: - Mode

struct ModeSheet: View {
    let thermostat: Thermostat
    let onPick: (Thermostat.Mode) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text("Mode")
                .font(.nest(20, .medium))
                .padding(.vertical, 18)
            ForEach(Thermostat.Mode.allCases) { mode in
                Button {
                    onPick(mode)
                    dismiss()
                } label: {
                    HStack(spacing: 16) {
                        icon(for: mode)
                            .frame(width: 32, height: 32)
                        Text(mode.rawValue)
                            .font(.nest(18))
                        Spacer()
                        if thermostat.mode == mode {
                            Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(height: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rectangle().fill(.white.opacity(0.15)).frame(height: 1).padding(.leading, 72)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(thermostat.color.overlay(.black.opacity(0.1)).ignoresSafeArea())
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func icon(for mode: Thermostat.Mode) -> some View {
        if mode == .off {
            Image(systemName: "power").font(.system(size: 22))
        } else {
            ModeBadge(mode: mode)
        }
    }
}

/// A heat, cool or heat-cool icon in color on a white disc, so it reads on any screen color.
struct ModeBadge: View {
    let mode: Thermostat.Mode
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle().fill(.white)
            glyph
                .frame(width: size * 0.58, height: size * 0.58)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private var glyph: some View {
        switch mode {
        case .heat:
            Image("mode-heat").resizable().renderingMode(.template).scaledToFit().foregroundStyle(NestTheme.heat)
        case .cool:
            Image("mode-cool").resizable().renderingMode(.template).scaledToFit().foregroundStyle(NestTheme.cool)
        case .range:
            Image("mode-range").resizable().renderingMode(.template).scaledToFit()
                .foregroundStyle(LinearGradient(colors: [NestTheme.heat, NestTheme.cool], startPoint: .leading, endPoint: .trailing))
        case .off:
            Image(systemName: "power").foregroundStyle(.gray)
        }
    }
}

// MARK: - Schedule

struct ScheduleSheet: View {
    let thermostat: Thermostat

    private struct Entry: Identifiable {
        let id = UUID()
        let days: String
        let time: String
        let temp: Int
    }

    private let entries = [
        Entry(days: "Weekdays", time: "6:30 AM", temp: 70),
        Entry(days: "Weekdays", time: "8:30 AM", temp: 62),
        Entry(days: "Weekdays", time: "5:00 PM", temp: 70),
        Entry(days: "Weekdays", time: "10:30 PM", temp: 64),
        Entry(days: "Weekends", time: "8:00 AM", temp: 70),
        Entry(days: "Weekends", time: "11:00 PM", temp: 64),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if thermostat.source == .demo {
                    List {
                        Section("Example schedule") {
                            ForEach(entries) { entry in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(entry.time).font(.nest(17, .medium))
                                        Text(entry.days).font(.nest(13)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("\(entry.temp)°").font(.nest(22, .light))
                                }
                            }
                        }
                        Section {
                            Text("This is a made-up schedule for the demo thermostat.")
                                .font(.nest(13)).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "No schedule to show",
                        systemImage: "calendar.badge.clock",
                        description: Text("Your thermostat's server doesn't share its schedule with reNest, so it can't be shown or changed here.")
                    )
                }
            }
            .navigationTitle("Schedule")
            .navigationBarTitleDisplayMode(.inline)
            .nestBlueBar()
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - History

struct HistorySheet: View {
    let id: String
    @Environment(ThermostatStore.self) private var store

    var body: some View {
        NavigationStack {
            let samples = store.history(for: id)
            Group {
                if samples.count < 3 {
                    ContentUnavailableView(
                        "Not much to show yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("reNest records temperatures while it's open. Check back after it has been running a while.")
                    )
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Last \(hours(samples)) hours")
                            .font(.nest(15)).foregroundStyle(.secondary)
                        Chart {
                            ForEach(samples) { sample in
                                LineMark(x: .value("Time", sample.date), y: .value("Inside", sample.ambient), series: .value("Line", "Inside"))
                                    .foregroundStyle(NestTheme.blue)
                                LineMark(x: .value("Time", sample.date), y: .value("Set to", sample.target), series: .value("Line", "Set to"))
                                    .foregroundStyle(.gray)
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            }
                        }
                        .chartYScale(domain: range(samples))
                        .frame(height: 240)

                        HStack(spacing: 16) {
                            Label("Inside", systemImage: "circle.fill").foregroundStyle(NestTheme.blue)
                            Label("Set to", systemImage: "circle.dotted").foregroundStyle(.gray)
                        }
                        .font(.nest(13))
                        Spacer()
                    }
                    .padding(20)
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .nestBlueBar()
        }
        .presentationDetents([.medium, .large])
    }

    private func range(_ samples: [HistorySample]) -> ClosedRange<Int> {
        let values = samples.flatMap { [$0.ambient, $0.target] }
        let low = (values.min() ?? 60) - 2
        let high = (values.max() ?? 80) + 2
        return low...max(high, low + 1)
    }

    private func hours(_ samples: [HistorySample]) -> Int {
        guard let first = samples.first, let last = samples.last else { return 0 }
        return max(1, Int((last.date.timeIntervalSince(first.date) / 3600).rounded()))
    }
}
