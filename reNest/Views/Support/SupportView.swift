//
//  SupportView.swift
//  reNest
//
//  The Support screen: an orange bar with a close button over a web page. In the old app it
//  showed Nest's help center; here it shows this project's issue tracker.
//

import SwiftUI
import WebKit

struct SupportView: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Support")
                    .font(.nest(21))
                    .foregroundStyle(.white)
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 8)
            }
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .background(NestTheme.supportBar.ignoresSafeArea(edges: .top))

            SupportWebView(url: URL(string: "https://github.com/venu5h3ad/re-nest/issues")!)
        }
        .background(.white)
    }
}

private struct SupportWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
