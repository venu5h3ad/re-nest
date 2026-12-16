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
    @AppStorage("houseCreated") private var houseCreated = false

    /// People who finished setup in an earlier version already have a home.
    private var hasHouse: Bool { houseCreated || setupComplete }

    var body: some View {
        Group {
            if !hasHouse {
                CreateHomeView {
                    houseCreated = true
                    setupComplete = true
                }
            } else if setupComplete {
                HomeView()
            } else {
                SetupFlowView { setupComplete = true }
            }
        }
        .overlay {
            if hasHouse, setupComplete, !splashDone {
                NestLoadingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: setupComplete)
        .animation(.easeInOut(duration: 0.4), value: splashDone)
        .task {
            secure.start()
            // The demo thermostat used to be on by default. Keep it for people who already had a home.
            if setupComplete, !houseCreated {
                houseCreated = true
                if UserDefaults.standard.object(forKey: "thermostat.demo") == nil { store.setDemo(true) }
            }
        }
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


/// The very first screen: make an empty home with a name and a place, or open the demo house.
struct CreateHomeView: View {
    let onDone: () -> Void

    @Environment(WeatherStore.self) private var weather
    @Environment(ThermostatStore.self) private var store
    @Environment(SecureStore.self) private var secure
    @AppStorage("homeName") private var homeName = ""

    @State private var name = ""
    @State private var query = ""
    @State private var results: [SavedLocation] = []
    @State private var chosen: SavedLocation?
    @State private var searching = false
    @FocusState private var focus: Field?

    private enum Field { case name, place }

    private var canCreate: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ZStack {
            SkyBackground().ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    Text("Create your home")
                        .font(.nest(32, .medium))
                        .padding(.top, 48)
                    Text("Start with an empty home. You can add your Nest products, or look around the demo house first.")
                        .font(.nest(16))
                        .multilineTextAlignment(.center)
                        .opacity(0.9)

                    VStack(spacing: 12) {
                        field("Home name", "Main St., Vacation Home…", text: $name, focus: .name)

                        VStack(alignment: .leading, spacing: 6) {
                            field("Location (for the weather)", "Search for a city", text: $query, focus: .place)
                                .onChange(of: query) { _, new in search(new) }
                            if let chosen {
                                Label(chosen.name, systemImage: "mappin.circle.fill")
                                    .font(.nest(15))
                            }
                            ForEach(results.prefix(5), id: \.id) { place in
                                Button {
                                    chosen = place
                                    query = ""
                                    results = []
                                    focus = nil
                                } label: {
                                    Text(place.name)
                                        .font(.nest(16))
                                        .foregroundStyle(NestTheme.titleText)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(12)
                                        .background(.white, in: RoundedRectangle(cornerRadius: 6))
                                }
                            }
                            if searching { ProgressView().tint(.white) }
                        }
                    }
                    .padding(.top, 6)

                    Button("Create home", action: create)
                        .buttonStyle(NestButtonStyle(onGradient: true))
                        .disabled(!canCreate)
                        .padding(.top, 8)

                    Button("Try the demo house instead", action: useDemo)
                        .buttonStyle(NestButtonStyle(filled: false, onGradient: true))

                    Text("Your home, its location and anything you connect stay on this phone, and are still here next time you open reNest.")
                        .font(.nest(13))
                        .multilineTextAlignment(.center)
                        .opacity(0.8)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(.white)
    }

    private func field(_ label: String, _ placeholder: String, text: Binding<String>, focus which: Field) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.nest(13, .medium)).opacity(0.9)
            TextField(placeholder, text: text)
                .font(.nest(17))
                .foregroundStyle(NestTheme.titleText)
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 6))
                .focused($focus, equals: which)
        }
    }

    private func search(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { results = []; return }
        searching = true
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard trimmed == query.trimmingCharacters(in: .whitespaces) else { return }
            results = await weather.search(trimmed)
            searching = false
        }
    }

    private func create() {
        homeName = name.trimmingCharacters(in: .whitespaces)
        if let chosen { weather.setLocation(chosen) }
        onDone()
    }

    private func useDemo() {
        homeName = "Demo House"
        store.setDebugHouse(true)
        secure.setDemo(true)
        onDone()
    }
}
