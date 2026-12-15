//
//  AddHomeView.swift
//  reNest
//
//  "Add home" from the old app: first a name, then an address. reNest keeps one home, so this
//  sets the name and uses the city to find the weather for the caption under the big circle.
//

import SwiftUI

struct AddHomeView: View {
    let onDone: () -> Void

    @AppStorage("homeName") private var homeName = ""
    @State private var name = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("What do you want to call your home?")
                    .font(.nest(18))
                    .foregroundStyle(Color(hex: 0x3F4150))
                Text("Choose a name that will be useful to you, like “Main St.” or “Vacation Home.”")
                    .font(.nest(15))
                    .foregroundStyle(Color(hex: 0x6B7280))
                    .multilineTextAlignment(.center)

                TextField("Enter home name", text: $name)
                    .font(.nest(17))
                    .padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(NestTheme.addBar, lineWidth: 1.5))

                NavigationLink {
                    AddHomeAddressView(name: name, onDone: onDone)
                } label: {
                    Text("Next")
                        .font(.nest(18))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(NestTheme.addBar.opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1),
                                    in: RoundedRectangle(cornerRadius: 6))
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)

                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(NestTheme.listBackground.ignoresSafeArea())
            .nestScreen("Add home", color: NestTheme.addBar)
            .onAppear { name = homeName }
        }
    }
}

private struct AddHomeAddressView: View {
    let name: String
    let onDone: () -> Void

    @Environment(WeatherStore.self) private var weather
    @AppStorage("homeName") private var homeName = ""

    @State private var address1 = ""
    @State private var address2 = ""
    @State private var city = ""
    @State private var state = ""
    @State private var zip = ""
    @State private var saving = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Enter your home address.")
                .font(.nest(18))
                .foregroundStyle(Color(hex: 0x3F4150))

            field("Address 1", $address1)
            field("Address 2", $address2)
            field("City", $city)
            HStack(spacing: 12) {
                field("State", $state)
                field("ZIP Code", $zip)
            }
            Text("Only the city and state are used, to look up the weather. The address stays on this phone.")
                .font(.nest(13))
                .foregroundStyle(Color(hex: 0x6B7280))
                .multilineTextAlignment(.center)

            Button {
                save()
            } label: {
                Group {
                    if saving { ProgressView().tint(.white) } else { Text("Next") }
                }
                .font(.nest(18))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(NestTheme.addBar, in: RoundedRectangle(cornerRadius: 6))
            }
            .disabled(saving)

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NestTheme.listBackground.ignoresSafeArea())
        .nestScreen("Add home", color: NestTheme.addBar)
    }

    private func field(_ placeholder: String, _ text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.nest(17))
            .padding(12)
            .background(.white, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0xD5D9DE), lineWidth: 1))
    }

    private func save() {
        homeName = name.trimmingCharacters(in: .whitespaces)
        let place = [city, state].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !place.isEmpty else { onDone(); return }
        saving = true
        Task {
            // The geocoder searches by city name, so try "City" and keep the result in the right state if we can.
            let results = await weather.search(city.trimmingCharacters(in: .whitespaces))
            let wanted = state.trimmingCharacters(in: .whitespaces).lowercased()
            let match = results.first { !wanted.isEmpty && $0.name.lowercased().contains(wanted) } ?? results.first
            if let match { weather.setLocation(match) }
            saving = false
            onDone()
        }
    }
}
