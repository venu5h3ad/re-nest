//
//  ContentView.swift
//  reNest
//
//  Created by Oli Souliere on 12/12/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store
    @State private var splashDone = false
    @AppStorage("setupComplete") private var setupComplete = false

    var body: some View {
        Group {
            if setupComplete {
                HomeView()
            } else {
                SetupFlowView { setupComplete = true }
            }
        }
        .overlay {
            if setupComplete, !splashDone {
                NestLoadingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: setupComplete)
        .animation(.easeInOut(duration: 0.4), value: splashDone)
        .task { secure.start() }
        .task {
            // Show the loading screen for at least a moment, and until the first refresh is
            // done, but never more than about 8 seconds.
            try? await Task.sleep(for: .seconds(1.2))
            for _ in 0..<68 where !store.hasLoaded {
                try? await Task.sleep(for: .milliseconds(100))
            }
            splashDone = true
        }
    }
}
