//
//  SimulatedFeed.swift
//  reNest
//
//  A pretend camera picture for test mode: a dim room, a window of light, and a shape that
//  wanders through. It stands in for live video so every camera screen can be tried with no
//  hardware and no Google account.
//

import SwiftUI

struct SimulatedFeed: View {
    let name: String

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                Canvas { gc, size in
                    let w = size.width, h = size.height

                    gc.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .linearGradient(
                            Gradient(colors: [Color(hex: 0x39414A), Color(hex: 0x14181C)]),
                            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)
                        )
                    )

                    // A window of daylight.
                    gc.fill(Path(CGRect(x: w * 0.62, y: h * 0.12, width: w * 0.26, height: h * 0.42)),
                            with: .color(Color(hex: 0xB9D2E6).opacity(0.55)))
                    // Floor.
                    gc.fill(Path(CGRect(x: 0, y: h * 0.7, width: w, height: h * 0.3)),
                            with: .color(.black.opacity(0.25)))

                    // Someone walking through, softly out of focus.
                    let x = (sin(t * 0.35) * 0.32 + 0.5) * w
                    gc.drawLayer { layer in
                        layer.addFilter(.blur(radius: 6))
                        layer.fill(Path(ellipseIn: CGRect(x: x - w * 0.05, y: h * 0.32, width: w * 0.1, height: h * 0.1)),
                                   with: .color(Color(hex: 0x0E1114)))
                        layer.fill(Path(roundedRect: CGRect(x: x - w * 0.07, y: h * 0.42, width: w * 0.14, height: h * 0.34),
                                        cornerRadius: w * 0.04),
                                   with: .color(Color(hex: 0x0E1114)))
                    }

                    // Faint scan lines, like a camera sensor.
                    var y: CGFloat = 0
                    while y < h {
                        gc.fill(Path(CGRect(x: 0, y: y, width: w, height: 1)), with: .color(.white.opacity(0.03)))
                        y += 3
                    }
                }

                HStack(spacing: 6) {
                    Circle().fill(.red).frame(width: 8, height: 8)
                    Text("LIVE").font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(.black.opacity(0.45)))
                .padding(10)

                VStack {
                    Spacer()
                    HStack {
                        Text(name)
                        Spacer()
                        Text(context.date, style: .time)
                    }
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(10)
                }

                VStack {
                    Spacer()
                    Text("Simulated picture")
                        .font(.nest(11))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 30)
                }
            }
        }
        .clipped()
        .accessibilityLabel("\(name), simulated camera picture")
    }
}
