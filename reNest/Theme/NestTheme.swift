//
//  NestTheme.swift
//  reNest
//
//  Colors, type (Google Sans) and buttons for the classic Nest look, sampled from screenshots of the
//  old app: flat full-bleed color on the thermostat, an overcast sky on the home
//  screen, and a bright blue header on the setup screens.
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

extension Font {
    /// Google Sans (SIL Open Font License, see reNest/Fonts). It has Regular, Medium,
    /// SemiBold and Bold, so the lightest weights map to Regular.
    static func nest(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let face: String
        switch weight {
        case .medium: face = "GoogleSans-Medium"
        case .semibold: face = "GoogleSans-SemiBold"
        case .bold, .heavy, .black: face = "GoogleSans-Bold"
        default: face = "GoogleSans-Regular"
        }
        return .custom(face, size: size, relativeTo: style)
    }
}

enum NestTheme {
    /// The wordmark gray.
    static let logoGray = Color(hex: 0x7B858E)

    // Shared blues (setup screens)
    static let blue = Color(hex: 0x30B5FF)
    static let button = Color(hex: 0x25B7FF)
    /// Soft sky-tinted page behind the setup forms, so it carries the same gradient as the header.
    static let setupPage = LinearGradient(
        colors: [Color(hex: 0xDCEEFD), Color(hex: 0xFAFAFA)],
        startPoint: .top,
        endPoint: .center
    )
    /// Inner screens of the old app: the blue bar, the light list background and the round row icons.
    static let navBlue = Color(hex: 0x1A73E8)
    static let navGray = Color(hex: 0x737578)
    static let listBackground = Color(hex: 0xF5F6F7)
    static let rowLine = Color(hex: 0xE6E8EB)
    static let iconDisc = LinearGradient(
        colors: [Color(hex: 0x5CBDFF), Color(hex: 0x3FB6FF)],
        startPoint: .top,
        endPoint: .bottom
    )
    static let pageBackground = Color(hex: 0xFAFAFA)
    static let successBackground = Color(hex: 0xF0F7EE)
    static let titleText = Color(hex: 0x454647)
    static let bodyText = Color(hex: 0x7C8084)

    /// The classic reNest sky: the blue gradient from the first version of the app.
    static let sky = LinearGradient(
        colors: [Color(hex: 0x2F80ED), Color(hex: 0x56CCF2)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The blue of the old Nest launch and sign-in screens, sampled from the real app.
    static let launch = LinearGradient(
        colors: [Color(hex: 0x3373CF), Color(hex: 0x4482CF), Color(hex: 0x4E92C9), Color(hex: 0x62A2C8), Color(hex: 0x79AECA), Color(hex: 0x8AB7CB)],
        startPoint: .top,
        endPoint: .bottom
    )
    /// The home screen after dark, sampled from the real app.
    static let night = LinearGradient(
        colors: [Color(hex: 0x192131), Color(hex: 0x1B2535), Color(hex: 0x263344), Color(hex: 0x2D3A4B), Color(hex: 0x343F50)],
        startPoint: .top,
        endPoint: .bottom
    )
    /// The orange bar on the Support screen.
    static let supportBar = Color(hex: 0xF9691B)
    /// The solid blue of the Add product bar.
    static let addBar = Color(hex: 0x1967E5)
    /// The cyan of the spinning arc on the launch screen.
    static let spinner = Color(hex: 0x0FD5FA)

    /// The overcast gray-blue of the old Nest home screen, kept in case you want it back.
    static let overcast = LinearGradient(
        colors: [Color(hex: 0x475C75), Color(hex: 0x596F85), Color(hex: 0x6B8499), Color(hex: 0x7F94A1), Color(hex: 0x8E9491), Color(hex: 0x989486)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Home screen background. Swap `sky` for `overcast` to get the gray look back.
    static let homeSky = sky
    static let homeDisc = LinearGradient(
        colors: [Color(hex: 0x3A3D44), Color(hex: 0x2B2D33)],
        startPoint: .top,
        endPoint: .bottom
    )

    // Thermostat: flat color, no gradient.
    static let heat = Color(hex: 0xEA6D00)
    static let heatDisc = Color(hex: 0xEB7800)
    static let heatDivider = Color(hex: 0xE26400)
    static let tick = Color(hex: 0xFEE4B6)
    static let cool = Color(hex: 0x1B8CE0)
    static let idle = Color(hex: 0x3A3D44)
    static let coolDisc = Color(hex: 0x2796E6)
    static let coolDivider = Color(hex: 0x1679BF)
    static let coolTick = Color(hex: 0xD3EBFC)
    static let idleDisc = Color(hex: 0x4B4F57)
    static let idleDivider = Color(hex: 0x2F3238)

    /// The lighter disc inside the thermostat dial, matching what the thermostat is doing.
    static func disc(for activity: Thermostat.Activity) -> Color {
        switch activity {
        case .heating: heatDisc
        case .cooling: coolDisc
        case .idle, .off: idleDisc
        }
    }

    static func divider(for activity: Thermostat.Activity) -> Color {
        switch activity {
        case .heating: heatDivider
        case .cooling: coolDivider
        case .idle, .off: idleDivider
        }
    }

    static func tick(for activity: Thermostat.Activity) -> Color {
        activity == .cooling ? coolTick : tick
    }

    // Nest Secure
    static let armedGreen = Color(hex: 0x6DD33F)
    static let alert = Color(hex: 0xE8505B)
    static let warning = Color(hex: 0xF3AE3D)

    /// Older gradients, still used by the Secure detail screen.
    static let secureOff = gradient(0x4C535C, 0x2D3238)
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

/// White rounded card with a soft shadow.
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

/// The full-width, slightly rounded button from the old setup screens.
struct NestButtonStyle: ButtonStyle {
    var filled = true
    /// For use on the blue gradient: white button with blue text, or a white outline.
    var onGradient = false
    @Environment(\.isEnabled) private var isEnabled

    init(filled: Bool = true, onGradient: Bool = false) {
        self.filled = filled
        self.onGradient = onGradient
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nest(17, .medium))
            .foregroundStyle(onGradient ? (filled ? NestTheme.blue : Color.white) : (filled ? Color.white : NestTheme.blue))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(filled ? (onGradient ? Color.white : NestTheme.button) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(onGradient ? Color.white : NestTheme.button, lineWidth: filled ? 0 : 1.5)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}
