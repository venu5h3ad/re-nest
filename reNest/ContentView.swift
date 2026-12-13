//
//  ContentView.swift
//  reNest
//
//  Created by Oli Souliere on 12/12/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(SecureStore.self) private var secure
    @AppStorage("setupComplete") private var setupComplete = false

    var body: some View {
        Group {
            if setupComplete {
                HomeView()
            } else {
                SetupFlowView { setupComplete = true }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: setupComplete)
        .task { secure.start() }
    }
}
