//
//  SecureVisual.swift
//  reNest
//
//  Words, symbols and colors for each state the Nest Secure can be in.
//

import SwiftUI

extension SecureStore.Visual {
    var title: String {
        switch self {
        case .unknown: "Connecting…"
        case .offline: "Nest Guard offline"
        case .off: "Off"
        case .home: "Home & Guarding"
        case .away: "Away & Guarding"
        case .arming: "Arming…"
        case .prealarm: "Disarm now"
        case .alarm: "Alarm"
        }
    }

    var symbol: String {
        switch self {
        case .unknown: "shield.slash"
        case .offline: "wifi.slash"
        case .off: "shield"
        case .home: "shield.lefthalf.filled"
        case .away: "shield.fill"
        case .arming: "shield.lefthalf.filled"
        case .prealarm, .alarm: "exclamationmark.shield.fill"
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .unknown, .offline: NestTheme.secureOffline
        case .off: NestTheme.secureOff
        case .home: NestTheme.secureHome
        case .away: NestTheme.secureAway
        case .arming: NestTheme.secureArming
        case .prealarm, .alarm: NestTheme.secureAlarm
        }
    }
}

// MARK: - Home screen look

extension SecureStore.Visual {
    /// The one big word under the hero circle.
    var word: String {
        switch self {
        case .unknown: "…"
        case .offline: "Offline"
        case .off: "Off"
        case .home: "Home"
        case .away: "Away"
        case .arming: "Arming"
        case .prealarm: "Disarm"
        case .alarm: "Alarm"
        }
    }

    /// Green when the system is guarding, like the old app's home/away ring.
    var ringColor: Color {
        switch self {
        case .home, .away: NestTheme.armedGreen
        case .arming, .prealarm: NestTheme.warning
        case .alarm: NestTheme.alert
        case .off: .white.opacity(0.35)
        case .unknown, .offline: .white.opacity(0.2)
        }
    }

    var heroSymbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .prealarm, .alarm: "exclamationmark.triangle.fill"
        case .off: "house"
        case .away: "figure.walk.departure"
        default: "house.fill"
        }
    }
}
