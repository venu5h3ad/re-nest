//
//  PinPadSheet.swift
//  reNest
//
//  Passcode keypad, like the one on the Nest Guard itself. The passcode is only held
//  in memory while the sheet is open — it is never saved.
//

import SwiftUI

struct PinPadSheet: View {
    let title: String
    let actionTitle: String
    /// Returns nil on success, or a message to show if the Guard refused the passcode.
    let submit: (String) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var message: String?
    @State private var isWorking = false
    @State private var shakes = 0

    private let keys: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", "⌫"]
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text(title)
                    .font(.system(size: 24, weight: .light))

                HStack(spacing: 14) {
                    ForEach(0..<8, id: \.self) { index in
                        Circle()
                            .fill(index < pin.count ? Color.primary : Color.secondary.opacity(0.25))
                            .frame(width: 14, height: 14)
                    }
                }
                .modifier(Shake(animatableData: CGFloat(shakes)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(pin.count) digits entered")

                Text(message ?? " ")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 36)

                VStack(spacing: 14) {
                    ForEach(keys, id: \.self) { row in
                        HStack(spacing: 22) {
                            ForEach(row, id: \.self) { key in
                                keyButton(key)
                            }
                        }
                    }
                }

                Button {
                    send()
                } label: {
                    HStack {
                        if isWorking { ProgressView() }
                        Text(actionTitle)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(pin.count < 4 || isWorking)

                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
        .sensoryFeedback(.error, trigger: shakes)
    }

    @ViewBuilder
    private func keyButton(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(width: 76, height: 76)
        } else {
            Button {
                tap(key)
            } label: {
                Text(key)
                    .font(.system(size: key == "⌫" ? 26 : 32, weight: .light))
                    .frame(width: 76, height: 76)
                    .background(Color(uiColor: .secondarySystemFill), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key == "⌫" ? "Delete" : key)
        }
    }

    private func tap(_ key: String) {
        message = nil
        if key == "⌫" {
            if !pin.isEmpty { pin.removeLast() }
        } else if pin.count < 8 {
            pin.append(key)
        }
    }

    private func send() {
        guard pin.count >= 4, !isWorking else { return }
        isWorking = true
        let entered = pin
        Task {
            let result = await submit(entered)
            isWorking = false
            if let result {
                message = result
                pin = ""
                withAnimation(.linear(duration: 0.4)) { shakes += 1 }
            } else {
                dismiss()
            }
        }
    }
}

private struct Shake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 3), y: 0))
    }
}
