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
