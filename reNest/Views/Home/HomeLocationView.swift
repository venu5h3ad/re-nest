//
//  HomeLocationView.swift
//  reNest
//
//  Name your home and pick the city it is in. The name and the weather for that city flip
//  back and forth under the big circle on the home screen.
//

import SwiftUI

struct HomeLocationView: View {
    @Environment(WeatherStore.self) private var weather
    @Environment(\.dismiss) private var dismiss
    @AppStorage("homeName") private var homeName = ""

    @State private var query = ""
    @State private var results: [SavedLocation] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            List {
                Section("Home name") {
                    TextField("My Home", text: $homeName)
                        .font(.nest(17))
                        .submitLabel(.done)
                }

                Section("Location") {
                    if let location = weather.location {
                        LabeledContent("City", value: location.name)
                        if let summary = weather.summary {
                            LabeledContent("Right now", value: summary)
                        }
                        Button("Remove location", role: .destructive) { weather.setLocation(nil) }
                    }
                    TextField("Search for a city", text: $query)
                        .font(.nest(17))
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                }

                if !results.isEmpty {
                    Section("Results") {
                        ForEach(results) { result in
                            Button(result.name) {
                                weather.setLocation(result)
                                dismiss()
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                } else if searching {
                    Section { ProgressView() }
                }
            }
            .navigationTitle("Home location")
            .navigationBarTitleDisplayMode(.inline)
            .nestBlueBar()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: query) {
                let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard text.count >= 2 else { results = []; searching = false; return }
                searching = true
                try? await Task.sleep(for: .milliseconds(350))   // wait for a pause in typing
                if Task.isCancelled { return }
                let found = await weather.search(text)
                if Task.isCancelled { return }
                results = found
                searching = false
            }
        }
    }
}
