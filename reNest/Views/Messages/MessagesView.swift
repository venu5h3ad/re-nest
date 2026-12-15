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
        .nestScreen("Messages")
    }
}

/// A solid colored top bar that runs all the way up through the status bar, with a back chevron
/// and a centered title. It replaces the system bar, which blurs and turns see-through.
private struct NestScreenBar: ViewModifier {
    let title: String
    let color: Color
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                ZStack {
                    Text(title)
                        .font(.nest(21))
                        .lineLimit(1)
                        .padding(.horizontal, 64)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 20, weight: .semibold))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Back")
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                }
                .foregroundStyle(.white)
                .frame(height: 52)
                .frame(maxWidth: .infinity)
                .background(color.ignoresSafeArea(edges: .top))
            }
    }
}

/// Keeps the swipe-from-the-edge back gesture working with the system bar hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

extension View {
    /// The solid colored bar the old app used on its inner screens (blue, or gray on the home menu).
    func nestScreen(_ title: String, color: Color = NestTheme.navBlue) -> some View {
        modifier(NestScreenBar(title: title, color: color))
    }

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
