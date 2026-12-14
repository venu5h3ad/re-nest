//
//  NestLoadingView.swift
//  reNest
//
//  The old Nest launch screen: blue gradient, the logo at top center, and a thin cyan arc
//  with a fading tail circling the middle. The original circles the Nest house icon; here it
//  circles "re". Colors, sizes and positions were measured from a screenshot of the real app.
//  With Reduce Motion turned on the arc holds still instead of spinning.
//

import SwiftUI

struct NestLoadingView: View {
    var caption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Ring diameter, in points (about 84 on a 393-point-wide screen, as measured).
    private let diameter: CGFloat = 84
    private let lineWidth: CGFloat = 2
    /// Share of the ring the arc covers, head to the end of its fading tail.
    private let span = 0.56
    private let secondsPerTurn = 1.1

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                SkyBackground(gradient: NestTheme.launch)

                Image("renest-logo-white")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 26)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.096)
                    .accessibilityHidden(true)

                // The icon sits about a quarter of the way down the screen.
                ZStack {
                    arc
                    Text("re")
                        .font(.nest(58, .medium))
                        .foregroundStyle(.white)
                        .offset(y: -3)
                }
                .frame(width: diameter, height: diameter)
                .position(x: proxy.size.width / 2,
                          y: proxy.size.height * 0.243)

                if let caption {
                    Text(caption)
                        .font(.nest(17))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                        .position(x: proxy.size.width / 2,
                                  y: proxy.size.height * 0.243 + diameter / 2 + 48)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption ?? "Loading")
    }

    @ViewBuilder
    private var arc: some View {
        if reduceMotion {
            arcShape(degrees: -50)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let turn = t.truncatingRemainder(dividingBy: secondsPerTurn) / secondsPerTurn
                arcShape(degrees: turn * 360 - 50)
            }
        }
    }

    /// A thin cyan stroke that is transparent at the tail and solid at the leading end.
    private func arcShape(degrees: Double) -> some View {
        Circle()
            .trim(from: 0, to: span)
            .stroke(
                AngularGradient(
                    stops: [
                        .init(color: NestTheme.spinner.opacity(0), location: 0),
                        .init(color: NestTheme.spinner, location: span)
                    ],
                    center: .center
                ),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(degrees))
    }
}

#Preview {
    NestLoadingView(caption: "Connecting…")
}
