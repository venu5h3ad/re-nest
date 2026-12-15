//
//  SkyBackground.swift
//  reNest
//
//  The classic blue gradient with soft clouds drifting slowly across it. The cloud images
//  are the cloud images from the Android app (cloud-bg-*, cloud-base-*, cloud-puff-*).
//  With Reduce Motion turned on the clouds hold still.
//

import SwiftUI

struct SkyBackground: View {
    var gradient: LinearGradient = NestTheme.sky

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Cloud {
        let image: String
        /// Vertical position as a fraction of the screen height.
        let y: CGFloat
        let width: CGFloat
        let opacity: Double
        /// Seconds to cross the screen. Bigger, fainter clouds are "farther" and slower.
        let period: Double
        /// Where in its journey it starts, 0...1.
        let phase: Double
    }

    private static let clouds: [Cloud] = [
        Cloud(image: "cloud-bg-1", y: 0.02, width: 320, opacity: 0.55, period: 320, phase: 0.10),
        Cloud(image: "cloud-bg-3", y: 0.16, width: 280, opacity: 0.75, period: 240, phase: 0.55),
        Cloud(image: "cloud-bg-5", y: 0.30, width: 330, opacity: 0.45, period: 360, phase: 0.80),
        Cloud(image: "cloud-bg-2", y: 0.44, width: 260, opacity: 0.60, period: 280, phase: 0.30),
        Cloud(image: "cloud-bg-4", y: 0.58, width: 300, opacity: 0.40, period: 340, phase: 0.65),
        Cloud(image: "cloud-base-2", y: 0.08, width: 150, opacity: 0.85, period: 170, phase: 0.40),
        Cloud(image: "cloud-puff-7", y: 0.24, width: 100, opacity: 0.70, period: 150, phase: 0.90),
        Cloud(image: "cloud-base-5", y: 0.38, width: 140, opacity: 0.80, period: 190, phase: 0.05),
        Cloud(image: "cloud-puff-9", y: 0.52, width: 100, opacity: 0.65, period: 160, phase: 0.70),
        Cloud(image: "cloud-puff-4", y: 0.70, width: 120, opacity: 0.50, period: 210, phase: 0.25),
    ]

    var body: some View {
        ZStack {
            gradient
            GeometryReader { proxy in
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { timeline in
                    let seconds = timeline.date.timeIntervalSinceReferenceDate
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.clouds.indices, id: \.self) { index in
                            let cloud = Self.clouds[index]
                            let travel = proxy.size.width + cloud.width * 2
                            let progress = reduceMotion
                                ? cloud.phase
                                : (seconds / cloud.period + cloud.phase).truncatingRemainder(dividingBy: 1)
                            Image(cloud.image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: cloud.width)
                                .opacity(cloud.opacity)
                                .offset(x: -cloud.width + progress * travel, y: cloud.y * proxy.size.height)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .clipped()
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
