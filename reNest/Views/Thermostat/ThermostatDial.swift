//
//  ThermostatDial.swift
//  reNest
//
//  The classic Nest dial: a ring of tick marks, a big thin target temperature in the
//  middle, and the current temperature pinned to the ring. Drag around it to change
//  the target.
//

import SwiftUI

struct ThermostatDial: View {
    let ambient: Int
    let target: Int
    let label: String
    let isOff: Bool
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void

    /// The ring starts at the bottom-left (135°) and sweeps 270° clockwise to the bottom-right.
    private let startAngle = 135.0
    private let sweep = 270.0

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                Canvas { context, canvasSize in
                    drawTicks(in: &context, size: canvasSize)
                }
                if !isOff {
                    ambientMarker(size: size)
                }
                center(size: size)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    guard !isOff else { return }
                    onChange(temperature(at: value.location, size: size))
                }
            )
            .sensoryFeedback(.selection, trigger: target)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Target temperature")
        .accessibilityValue(isOff ? "Off" : "\(target) degrees")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(target + 1)
            case .decrement: onChange(target - 1)
            @unknown default: break
            }
        }
    }

    // MARK: Pieces

    private func center(size: CGFloat) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: size * 0.045, weight: .regular))
                .tracking(2.5)
                .opacity(0.85)
            if isOff {
                Text("OFF")
                    .font(.system(size: size * 0.22, weight: .ultraLight))
            } else {
                HStack(alignment: .top, spacing: 2) {
                    Text("\(target)")
                        .font(.system(size: size * 0.36, weight: .ultraLight))
                    Text("°")
                        .font(.system(size: size * 0.14, weight: .ultraLight))
                        .padding(.top, size * 0.04)
                }
            }
        }
        .foregroundStyle(.white)
    }

    private func ambientMarker(size: CGFloat) -> some View {
        let angle = (startAngle + sweep * fraction(of: ambient)) * .pi / 180
        let radius = size / 2 * 0.72
        return Text("\(ambient)")
            .font(.system(size: size * 0.05, weight: .regular))
            .foregroundStyle(.white)
            .position(
                x: size / 2 + cos(angle) * radius,
                y: size / 2 + sin(angle) * radius
            )
    }

    private func drawTicks(in context: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2
        let tickCount = (range.upperBound - range.lowerBound) * 2 + 1
        let low = Double(range.lowerBound)
        let high = Double(range.upperBound)
        let lower = Double(min(ambient, target))
        let upper = Double(max(ambient, target))

        for index in 0..<tickCount {
            let f = Double(index) / Double(tickCount - 1)
            let degrees = low + f * (high - low)
            let angle = (startAngle + sweep * f) * .pi / 180

            let isTarget = !isOff && abs(degrees - Double(target)) < 0.26
            let isActive = !isOff && degrees >= lower && degrees <= upper

            let length = radius * (isTarget ? 0.17 : (isActive ? 0.10 : 0.07))
            let outer = radius * 0.98
            let inner = outer - length

            var path = Path()
            path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            path.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))

            let opacity = isTarget ? 1.0 : (isActive ? 0.95 : 0.35)
            context.stroke(path, with: .color(.white.opacity(opacity)), lineWidth: isTarget ? 3 : 1.5)
        }
    }

    // MARK: Math

    private func fraction(of value: Int) -> Double {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return Double(clamped - range.lowerBound) / Double(range.upperBound - range.lowerBound)
    }

    private func temperature(at point: CGPoint, size: CGFloat) -> Int {
        let dx = point.x - size / 2
        let dy = point.y - size / 2
        var degrees = atan2(dy, dx) * 180 / .pi      // 0° = right, increasing clockwise (y is down)
        if degrees < 0 { degrees += 360 }

        var relative = degrees - startAngle
        if relative < 0 { relative += 360 }
        if relative > sweep {
            // In the gap at the bottom: snap to whichever end of the ring is closer.
            relative = relative > sweep + (360 - sweep) / 2 ? 0 : sweep
        }

        let f = relative / sweep
        let low = Double(range.lowerBound)
        let high = Double(range.upperBound)
        return Int((low + f * (high - low)).rounded())
    }
}
