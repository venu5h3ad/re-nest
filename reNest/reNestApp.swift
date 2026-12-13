//
//  reNestApp.swift
//  reNest
//
//  Created by Oli Souliere on 12/12/26.
//

import SwiftUI

@main
struct reNestApp: App {
    @State private var secure = SecureStore()
    @State private var thermostats = ThermostatStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FontRegistration.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(secure)
                .environment(thermostats)
        }
        .onChange(of: scenePhase) { _, phase in
            // iOS drops the live connection while the app is in the background.
            if phase == .active { secure.resume() }
        }
    }
}
