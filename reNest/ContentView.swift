//
//  ContentView.swift
//  reNest
//
//  Created by Oli Souliere on 12/12/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        ZStack {
            LinearGradient.nestBackground
                .ignoresSafeArea()
        }
    }
}

extension LinearGradient {
    /// Classic blue sky-style gradient. Adjust the two colors to match the web app.
    static let nestBackground = LinearGradient(
        colors: [
            Color(red: 0x2F / 255, green: 0x80 / 255, blue: 0xED / 255), // #2F80ED (top)
            Color(red: 0x56 / 255, green: 0xCC / 255, blue: 0xF2 / 255)  // #56CCF2 (bottom)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

#Preview {
    ContentView()
}
