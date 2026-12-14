//
//  HomeView.swift
//  reNest
//
//  The home screen from the old Nest app: an overcast sky with soft clouds, the logo up
//  top between a menu and a gear, and a round "button" for each thing in the house.
//  If you've added a Nest Secure it is the big circle at the top; every thermostat gets
//  its own circle underneath, colored by what it is doing.
//

import SwiftUI

struct HomeView: View {
    enum Route: Hashable {
        case thermostat(String)
        case secure
        case camera(String)
        case nestCamera(String)
    }

    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store
    @State private var showSettings = false
    @State private var showAddProduct = false
    @State private var showSecureSetup = false
    @AppStorage("setupComplete") private var setupComplete = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                SkyBackground(gradient: NestTheme.homeSky)

                VStack(spacing: 0) {
                    header
                    ScrollView {
                        VStack(spacing: 40) {
                            secureHero
                            circles
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 40)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .refreshable { await store.refresh() }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .thermostat(let id): ThermostatDetailView(id: id)
                case .secure: SecureDetailView()
                case .camera(let id): CameraDetailView(id: id)
                case .nestCamera(let id): NestCameraView(id: id)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .fullScreenCover(isPresented: $showAddProduct) {
                SetupFlowView(startAtProducts: true) { showAddProduct = false }
            }
            .fullScreenCover(isPresented: $showSecureSetup) {
                SetupFlowView(startAtSecure: true) { showSecureSetup = false }
            }
        }
        .task { await store.run() }
    }

    // MARK: Pieces

    private var header: some View {
        HStack {
            Menu {
                Button("Add a product", systemImage: "plus") { showAddProduct = true }
                Button("Run setup again", systemImage: "arrow.counterclockwise") { setupComplete = false }
                Button("Settings", systemImage: "gearshape") { showSettings = true }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Menu")

            Spacer()
            Image("renest-logo-white")
                .resizable()
                .scaledToFit()
                .frame(height: 26)
                .accessibilityLabel("reNest")
            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 21))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
    }

    /// The big circle at the top. With a Nest Secure it shows Home / Away / Off and opens the
    /// alarm screen; without one it invites you to set it up.
    @ViewBuilder
    private var secureHero: some View {
        if secure.isConfigured {
            NavigationLink(value: Route.secure) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(NestTheme.homeDisc)
                        Circle().stroke(secure.visual.ringColor, lineWidth: 6)
                        Image(systemName: secure.visual.heroSymbol)
                            .font(.system(size: 46))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 128, height: 128)
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)

                    Text(secure.visual.word)
                        .font(.nest(48))
                        .foregroundStyle(.white)
                    Text(secure.config?.homeName ?? "Home")
                        .font(.nest(18))
                        .foregroundStyle(.white.opacity(0.85))
                    if let warning = secure.connectionWarning {
                        Text(warning)
                            .font(.nest(13))
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Nest Secure")
        } else {
            Button {
                showSecureSetup = true
            } label: {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(NestTheme.homeDisc)
                        Circle().stroke(.white.opacity(0.35), lineWidth: 6)
                        Image(systemName: "house")
                            .font(.system(size: 46))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 128, height: 128)
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)

                    Text("Set up")
                        .font(.nest(48))
                        .foregroundStyle(.white)
                    Text("Nest Secure")
                        .font(.nest(18))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Starts Nest Secure setup")
        }
    }

    private var circles: some View {
        let columns = [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 24, alignment: .top)]
        return LazyVGrid(columns: columns, spacing: 28) {
            ForEach(store.thermostats) { thermostat in
                NavigationLink(value: Route.thermostat(thermostat.id)) {
                    ThermostatCircle(thermostat: thermostat)
                }
                .buttonStyle(.plain)
            }

            ForEach(store.homeKit.protects) { protect in
                ProtectCircle(protect: protect)
            }

            ForEach(store.homeKit.cameras) { camera in
                NavigationLink(value: Route.camera(camera.id)) {
                    CameraCircle(name: camera.name, reachable: camera.reachable)
                }
                .buttonStyle(.plain)
            }

            ForEach(store.nestCloud.cameras) { camera in
                NavigationLink(value: Route.nestCamera(camera.id)) {
                    CameraCircle(name: camera.name, reachable: true)
                }
                .buttonStyle(.plain)
            }

            Button {
                showAddProduct = true
            } label: {
                AddCircle()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 28)
    }
}

// MARK: - Circles

private struct ThermostatCircle: View {
    let thermostat: Thermostat

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(thermostat.isOnline ? thermostat.color : NestTheme.idle.opacity(0.7))
                Text(label)
                    .font(.nest(thermostat.mode == .off || !thermostat.isOnline ? 24 : 44, .light))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            Text(thermostat.name)
                .font(.nest(16))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(thermostat.name), \(thermostat.summary)")
    }

    private var label: String {
        if !thermostat.isOnline { return "—" }
        if thermostat.mode == .off { return "Off" }
        if let text = thermostat.centerText { return text }
        return "\(thermostat.target)"
    }
}

private struct ProtectCircle: View {
    let protect: HomeKitStore.Protect

    private var ring: Color {
        if !protect.reachable { return .white.opacity(0.2) }
        if protect.smoke || protect.carbonMonoxide { return NestTheme.alert }
        if protect.lowBattery { return NestTheme.warning }
        return NestTheme.armedGreen
    }

    private var word: String {
        if !protect.reachable { return "Offline" }
        if protect.smoke { return "Smoke" }
        if protect.carbonMonoxide { return "CO" }
        if protect.lowBattery { return "Battery" }
        return "OK"
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(NestTheme.homeDisc)
                Circle().stroke(ring, lineWidth: 5)
                Text(word)
                    .font(.nest(word.count > 4 ? 20 : 30))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            Text(protect.name)
                .font(.nest(16))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(protect.name), \(word)")
    }
}

private struct CameraCircle: View {
    let name: String
    let reachable: Bool

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(NestTheme.homeDisc)
                Circle().stroke(.white.opacity(reachable ? 0.35 : 0.15), lineWidth: 3)
                Image(systemName: reachable ? "video.fill" : "video.slash.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            Text(name)
                .font(.nest(16))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name), camera")
        .accessibilityHint("Opens live view")
    }
}

private struct AddCircle: View {
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                Image(systemName: "plus")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)

            Text("Add a product")
                .font(.nest(16))
                .foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine)
    }
}
