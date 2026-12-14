//
//  NestLoadingView.swift
//  reNest
//
//  The classic Nest loading screen: the blue gradient, the logo at top center, and a green arc
//  spinning around the middle. Here the middle holds "re" and the top holds the reNest logo.
//  With Reduce Motion turned on the arc holds still instead of spinning.
//

import SwiftUI

struct NestLoadingView: View {
    var caption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let diameter: CGFloat = 184
    private let lineWidth: CGFloat = 6
    /// One full turn every 1.2 seconds, like the original.
    private let secondsPerTurn = 1.2

    var body: some View {
        ZStack {
            SkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Image("renest-logo-white")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 40)
                    .padding(.top, 36)
                    .accessibilityHidden(true)
                Spacer()
            }

            VStack(spacing: 28) {
                ZStack {
                    Circle()
                        .fill(.white.opacity(0.14))
                        .frame(width: diameter - lineWidth * 2, height: diameter - lineWidth * 2)

                    Circle()
                        .stroke(.white.opacity(0.28), lineWidth: lineWidth)
                        .frame(width: diameter, height: diameter)

                    arc

                    Text("re")
                        .font(.nest(72, .medium))
                        .foregroundStyle(.white)
                        .offset(y: -4)
                }
                .frame(width: diameter + lineWidth, height: diameter + lineWidth)

                if let caption {
                    Text(caption)
                        .font(.nest(17))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption ?? "Loading")
    }

    @ViewBuilder
    private var arc: some View {
        if reduceMotion {
            arcShape(degrees: -90)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let turn = t.truncatingRemainder(dividingBy: secondsPerTurn) / secondsPerTurn
                arcShape(degrees: turn * 360 - 90)
            }
        }
    }

    private func arcShape(degrees: Double) -> some View {
        Circle()
            .trim(from: 0, to: 0.27)
            .stroke(NestTheme.armedGreen, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(degrees))
    }
}

#Preview {
    NestLoadingView(caption: "Connecting…")
}
