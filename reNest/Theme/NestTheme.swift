//
//  NestTheme.swift
//  reNest
//
//  Colors and small shared pieces for the classic Nest look: thin type, soft cards,
//  and full-bleed color that tells you what the device is doing.
//

import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum NestTheme {
    /// The wordmark gray.
    static let logoGray = Color(hex: 0x7B858E)

    /// Classic sky-blue gradient, used on the welcome and setup screens.
    static let sky = gradient(0x2F80ED, 0x56CCF2)

    // Thermostat
    static let heat = gradient(0xF5791F, 0xE0431A)
    static let cool = gradient(0x1E90F2, 0x0B5CC0)
    static let idle = gradient(0x4C535C, 0x2D3238)

    // Nest Secure
    static let secureOff = idle
    static let secureHome = gradient(0x2DB7A3, 0x147C78)
    static let secureAway = gradient(0x3F78E0, 0x23439B)
    static let secureArming = gradient(0xF3AE3D, 0xD97A25)
    static let secureAlarm = gradient(0xE8505B, 0xA11A24)
    static let secureOffline = gradient(0x8B949C, 0x5E666E)

    private static func gradient(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(
            colors: [Color(hex: top), Color(hex: bottom)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// White rounded card with a soft shadow, like the tiles on the old Nest home screen.
struct NestCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
}
