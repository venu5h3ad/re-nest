//
//  MessagesView.swift
//  reNest
//
//  The Messages screen from the old app: a blue bar, and an empty state. reNest has nothing
//  to say yet, so this is the empty state, as in the original when there was nothing new.
//

import SwiftUI

struct MessagesView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("No Messages")
                .font(.nest(22))
                .foregroundStyle(Color(hex: 0x3F4150))
            Text("You have no messages")
                .font(.nest(17))
                .foregroundStyle(Color(hex: 0xB0B0B8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white)
        .navigationTitle("Messages")
        .navigationBarTitleDisplayMode(.inline)
        .nestBlueBar()
    }
}

extension View {
    /// The colored navigation bar the old app used on its inner screens (blue, or gray on the home menu).
    func nestBlueBar(_ color: Color = NestTheme.navBlue) -> some View {
        self
            .toolbarBackground(color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

#Preview {
    NavigationStack { MessagesView() }
}
