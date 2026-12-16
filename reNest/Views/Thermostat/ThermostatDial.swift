//
//  ThermostatDial.swift
//  reNest
//
//  The dial from the old Nest app: a full ring of fine tick marks with a lighter disc
//  inside, a bold white tick for the target and a pale-yellow tick (with its number)
//  for the current temperature. The big number in the middle is the target. The scale
//  starts and ends at the bottom, where a darker wedge holds the down/up chevrons.
//

import SwiftUI

struct ThermostatDial: View {
    let ambient: Int
    let target: Int
    let caption: String
    let isOff: Bool
    var isLocked = false
    var centerText: String?
    var activity: Thermostat.Activity = .heating
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void

    /// Half the angle of the bottom wedge, in degrees.
    private let wedgeHalf = 17.0
    private let ticksPerDegree = 6

    private var interactionDisabled: Bool { isOff || isLocked }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                Canvas { context, canvasSize in
                    draw(in: &context, size: canvasSize)
                }
                if !isOff {
                    ambientNumber(size: size)
                }
                center(size: size)
                chevrons(size: size)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    guard !interactionDisabled, let value = temperature(at: value.location, size: size) else { return }
                    onChange(value)
                }
            )
            .sensoryFeedback(.selection, trigger: target)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Target temperature")
        .accessibilityValue(isOff ? "Off" : (centerText ?? "\(target) degrees"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if !interactionDisabled { onChange(target + 1) }
            case .decrement: if !interactionDisabled { onChange(target - 1) }
            @unknown default: break
            }
        }
    }

    // MARK: Pieces

    private func center(size: CGFloat) -> some View {
        VStack(spacing: size * 0.005) {
            Text(caption)
                .font(.nest(size * 0.042, .regular))
                .tracking(1.5)
                .opacity(0.9)
            Text(isOff ? "OFF" : (centerText ?? "\(target)"))
                .font(.nest(size * (isOff ? 0.17 : (centerText == nil ? 0.30 : 0.17)), .medium))
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .foregroundStyle(.white)
        .offset(y: -size * 0.03)
        .animation(.snappy(duration: 0.15), value: target)
    }

    private func ambientNumber(size: CGFloat) -> some View {
        let angle = canvasAngle(for: Double(ambient)) * .pi / 180
        let radius = size / 2 * 0.72
        return Text("\(ambient)")
            .font(.nest(size * 0.05, .medium))
            .foregroundStyle(NestTheme.tick(for: activity))
            .position(
                x: size / 2 + cos(angle) * radius,
                y: size / 2 + sin(angle) * radius
            )
    }

    private func chevrons(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            chevron("chevron.down", label: "Lower temperature", size: size, delta: -1)
            Rectangle()
                .fill(.white.opacity(0.35))
                .frame(width: 1, height: size * 0.06)
            chevron("chevron.up", label: "Raise temperature", size: size, delta: 1)
        }
        .position(x: size / 2, y: size / 2 + size / 2 * 0.82)
        .opacity(interactionDisabled ? 0.4 : 1)
    }

    private func chevron(_ name: String, label: String, size: CGFloat, delta: Int) -> some View {
        Button {
            onChange(target + delta)
        } label: {
            Image(systemName: name)
                .font(.system(size: size * 0.045, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 0.12, height: size * 0.12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(interactionDisabled)
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2

        // Lighter inner disc.
        let discRadius = radius * 0.80
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - discRadius, y: center.y - discRadius, width: discRadius * 2, height: discRadius * 2)),
            with: .color(NestTheme.disc(for: activity))
        )

        // Darker wedge at the bottom of the ring.
        var wedge = Path()
        wedge.addArc(center: center, radius: radius, startAngle: .degrees(90 - wedgeHalf), endAngle: .degrees(90 + wedgeHalf), clockwise: false)
        wedge.addArc(center: center, radius: radius * 0.64, startAngle: .degrees(90 + wedgeHalf), endAngle: .degrees(90 - wedgeHalf), clockwise: true)
        wedge.closeSubpath()
        context.fill(wedge, with: .color(.black.opacity(0.12)))

        let low = Double(range.lowerBound)
        let total = (range.upperBound - range.lowerBound) * ticksPerDegree
        let lower = Double(min(ambient, target))
        let upper = Double(max(ambient, target))

        for index in 0..<total {
            let degrees = low + Double(index) / Double(ticksPerDegree)
            let angleDegrees = canvasAngle(for: degrees)
            if isInsideWedge(angleDegrees) { continue }
            let angle = angleDegrees * .pi / 180

            let isActive = !isOff && degrees >= lower && degrees <= upper
            let length = radius * 0.07
            let outer = radius * 0.99
            let inner = outer - length

            var path = Path()
            path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            context.stroke(
                path,
                with: .color(NestTheme.tick(for: activity).opacity(isActive ? 0.95 : 0.45)),
                lineWidth: 1.2
            )
        }

        guard !isOff else { return }

        // Ambient: thick pale-yellow tick.
        strokeTick(&context, center: center, radius: radius, degrees: Double(ambient), length: 0.13, width: 4, color: NestTheme.tick(for: activity))
        // Target: bold white tick, drawn last so it wins when they coincide.
        guard !isLocked else { return }
        strokeTick(&context, center: center, radius: radius, degrees: Double(target), length: 0.17, width: 3.5, color: .white)

    }

    private func strokeTick(_ context: inout GraphicsContext, center: CGPoint, radius: CGFloat, degrees: Double, length: CGFloat, width: CGFloat, color: Color) {
        let angleDegrees = canvasAngle(for: degrees)
        guard !isInsideWedge(angleDegrees) else { return }
        let angle = angleDegrees * .pi / 180
        let outer = radius * 0.99
        let inner = outer - radius * length
        var path = Path()
        path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
        path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    // MARK: Math

    /// Angle on screen (0° = right, clockwise) for a temperature. The scale is a full
    /// turn that starts and ends at the bottom (90°).
    private func canvasAngle(for degrees: Double) -> Double {
        let low = Double(range.lowerBound)
        let high = Double(range.upperBound)
        let f = (min(max(degrees, low), high) - low) / (high - low)
        return (90 + f * 360).truncatingRemainder(dividingBy: 360)
    }

    private func isInsideWedge(_ canvasDegrees: Double) -> Bool {
        abs(canvasDegrees - 90) < wedgeHalf
    }

    /// The temperature under a touch, or nil when the touch is on the wedge or center.
    private func temperature(at point: CGPoint, size: CGFloat) -> Int? {
        let dx = point.x - size / 2
        let dy = point.y - size / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance > size * 0.2 else { return nil }

        var degrees = atan2(dy, dx) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        if isInsideWedge(degrees) { return nil }

        var relative = degrees - 90
        if relative < 0 { relative += 360 }
        let f = relative / 360
        let low = Double(range.lowerBound)
        let high = Double(range.upperBound)
        return Int((low + f * (high - low)).rounded())
    }
}
