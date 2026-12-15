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
        case nestCamera(String)
        case protect(String)
        case menu
        case messages
    }

    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store
    @State private var showDrawer = false
    @State private var path: [Route] = []
    @State private var showAddProduct = false
    @State private var showLocation = false
    @State private var showPicker = false
    @State private var tab: ProductTab = .thermostats
    @State private var showSupport = false
    @State private var showAddHome = false
    @State private var heroMessage: String?
    @AppStorage("presence") private var presence = "home"
    @AppStorage("homeName") private var homeName = ""
    @Environment(WeatherStore.self) private var weather
    @AppStorage("setupComplete") private var setupComplete = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                SkyBackground(gradient: weather.skyGradient)

                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        header.opacity(showPicker ? 0 : 1)
                        if showDrawer { drawer.transition(.move(edge: .top).combined(with: .opacity)) }
                    }
                    .background {
                        if showDrawer {
                            LinearGradient(colors: [Color(hex: 0x293036), Color(hex: 0x454F59)], startPoint: .top, endPoint: .bottom)
                                .ignoresSafeArea(edges: .top)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if showDrawer { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
                    }
                    .shadow(color: .black.opacity(showDrawer ? 0.25 : 0), radius: 8, y: 4)
                    .zIndex(1)
                    ScrollView {
                        VStack(spacing: 40) {
                            secureHero
                            productTabs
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
                case .nestCamera(let id): NestCameraView(id: id)
                case .protect(let id):
                    if let device = ProtectDevice.demo.first(where: { $0.id == id }) { ProtectDetailView(device: device) }
                case .menu: HomeMenuView()
                case .messages: MessagesView()
                }
            }
            .fullScreenCover(isPresented: $showAddProduct) {
                SetupFlowView(startAtProducts: true) { showAddProduct = false }
            }
            .sheet(isPresented: $showLocation) { HomeLocationView() }
            .fullScreenCover(isPresented: $showSupport) { SupportView { showSupport = false } }
            .fullScreenCover(isPresented: $showAddHome) { AddHomeView { showAddHome = false } }
        }
        .overlay {
            if showPicker {
                PresenceOverlay(
                    isAway: secure.isConfigured ? secure.visual == .away : presence == "away",
                    hasSecure: secure.isConfigured,
                    onPick: { choosePresence($0 == .away ? .away : .home) },
                    onOpenSecure: { path.append(.secure) },
                    onClose: { showPicker = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: showPicker)
        .task { await store.run() }
        .task { await weather.run() }
    }

    // MARK: Pieces

    private var header: some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showDrawer.toggle() }
            } label: {
                Image(systemName: showDrawer ? "chevron.up" : "line.3.horizontal")
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(showDrawer ? "Close menu" : "Menu")

            Spacer()
            Image("renest-logo-white")
                .resizable()
                .scaledToFit()
                .frame(height: 26)
                .accessibilityLabel("reNest")
            Spacer()

            Button {
                if showDrawer { showAddHome = true } else { path.append(.menu) }
            } label: {
                Image(systemName: showDrawer ? "plus" : "gearshape")
                    .font(.system(size: 21))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(showDrawer ? "Add home" : "Settings")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
    }

    /// The pull-down area from the old app: who you are, plus Messages and Support.
    private var drawer: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                Text("re")
                    .font(.nest(44, .medium))
                    .foregroundStyle(.white)
                    .frame(width: 80, height: 80)
                    .background(Circle().fill(NestTheme.iconDisc))
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                Text(displayHomeName)
                    .font(.nest(18))
                    .foregroundStyle(.white)
            }

            HStack(spacing: 56) {
                Button {
                    withAnimation { showDrawer = false }
                    path.append(.messages)
                } label: {
                    drawerCircle("menu-circle-blue", "menu-glyph-message", "Messages")
                }
                Button {
                    showSupport = true
                } label: {
                    drawerCircle("menu-circle-orange", "menu-glyph-support", "Support")
                }
            }
            .buttonStyle(.plain)

            Text("Looking for a home from the Google Home app? Tap the + icon.")
                .font(.nest(15))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .padding(.top, 8)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
    }

    private func drawerCircle(_ disc: String, _ glyph: String, _ title: String) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Image(disc).resizable().scaledToFit()
                Image(glyph).resizable().scaledToFit().frame(width: 26, height: 26)
            }
            .frame(width: 60, height: 60)
            Text(title)
                .font(.nest(16))
                .foregroundStyle(.white)
        }
    }

    /// The big circle at the top. It is always there. With a Nest Secure it shows Home / Away /
    /// Off and opens the alarm screen; without one it is simply your home. Underneath, the
    /// home's name and its weather flip back and forth.
    private var secureHero: some View {
        let configured = secure.isConfigured
        let away = configured ? secure.visual == .away : presence == "away"
        let ring: Color = configured ? secure.visual.ringColor : .white.opacity(0.35)
        let symbol = configured ? secure.visual.heroSymbol : (away ? "figure.walk.departure" : "house.fill")
        let word = configured ? secure.visual.word : (away ? "Away" : "Home")

        return VStack(spacing: 8) {
            Button {
                showPicker = true
            } label: {
                VStack(spacing: 8) {
                    HeroCircle(symbol: symbol, ring: ring, away: away)

                    Text(word)
                        .font(.nest(54))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Choose Home or Away")
            .alert("Couldn't change that", isPresented: Binding(get: { heroMessage != nil }, set: { if !$0 { heroMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(heroMessage ?? "")
            }

            Button {
                showLocation = true
            } label: {
                FlipText(lines: subtitleLines)
                    .font(.nest(18))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(height: 26)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(subtitleLines.joined(separator: ", "))
            .accessibilityHint("Sets the home name and location")

            if let warning = secure.connectionWarning {
                Text(warning)
                    .font(.nest(13))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
    }

    private enum Presence { case home, away }

    private func choosePresence(_ choice: Presence) {
        presence = choice == .away ? "away" : "home"
        store.setAway(choice == .away)
        if secure.isConfigured {
            Task { heroMessage = await secure.arm(choice == .away ? .away : .home) }
        }
    }

    private var displayHomeName: String {
        if let name = secure.config?.homeName, !name.isEmpty { return name }
        return homeName.isEmpty ? "My Home" : homeName
    }

    /// What flips under the circle: the home's name, then its weather (or an invitation to add a location).
    private var subtitleLines: [String] {
        [displayHomeName, weather.summary ?? (weather.location == nil ? "Add home location" : "Weather unavailable")]
    }

    // MARK: Products, one tab per kind

    private enum ProductTab: String, CaseIterable, Identifiable {
        case thermostats = "Thermostats"
        case cameras = "Cameras"
        case secure = "Secure"
        case protects = "Protects"
        var id: String { rawValue }
    }

    private var protects: [ProtectDevice] { store.debugHouse ? ProtectDevice.demo : [] }

    private func count(_ item: ProductTab) -> Int {
        switch item {
        case .thermostats: store.thermostats.count
        case .cameras: store.nestCloud.cameras.count
        case .secure: secure.isConfigured ? 1 : 0
        case .protects: protects.count
        }
    }

    private var productTabs: some View {
        let columns = [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 24, alignment: .top)]

        return VStack(spacing: 26) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(ProductTab.allCases) { item in
                            let n = count(item)
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) { tab = item }
                            } label: {
                                Text(n > 0 ? "\(item.rawValue)  \(n)" : item.rawValue)
                                    .font(.nest(15, .medium))
                                    .foregroundStyle(tab == item ? Color(hex: 0x3F4150) : .white)
                                    .padding(.horizontal, 16)
                                    .frame(height: 34)
                                    .background(Capsule().fill(tab == item ? Color.white : .clear))
                            }
                            .buttonStyle(.plain)
                            .id(item)
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(.black.opacity(0.18)))
                    .padding(.horizontal, 16)
                }
                .onChange(of: tab) { _, new in withAnimation { proxy.scrollTo(new, anchor: .center) } }
            }
            .onAppear {
                if count(.thermostats) == 0, let first = ProductTab.allCases.first(where: { count($0) > 0 }) { tab = first }
            }

            LazyVGrid(columns: columns, spacing: 28) {
                switch tab {
                case .thermostats:
                    ForEach(store.thermostats) { thermostat in
                        NavigationLink(value: Route.thermostat(thermostat.id)) {
                            ThermostatCircle(thermostat: thermostat)
                        }
                        .buttonStyle(.plain)
                    }
                case .cameras:
                    ForEach(store.nestCloud.cameras) { camera in
                        NavigationLink(value: Route.nestCamera(camera.id)) {
                            CameraCircle(name: camera.name, demo: camera.id.hasPrefix("debug-"))
                        }
                        .buttonStyle(.plain)
                    }
                case .secure:
                    if secure.isConfigured {
                        NavigationLink(value: Route.secure) {
                            SecureCircle(name: displayHomeName, visual: secure.visual)
                        }
                        .buttonStyle(.plain)
                    }
                case .protects:
                    ForEach(protects) { device in
                        NavigationLink(value: Route.protect(device.id)) {
                            ProtectCircle(device: device)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !(tab == .secure && secure.isConfigured), tab != .protects || protects.isEmpty {
                    Button {
                        showAddProduct = true
                    } label: {
                        AddCircle(title: addTitle)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 28)

            if tab == .protects, protects.isEmpty {
                Text("Nest Protect can't be connected yet. Turn on Demo home in Settings to see how Protects will look.")
                    .font(.nest(13))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
    }

    private var addTitle: String {
        switch tab {
        case .thermostats: "Add thermostat"
        case .cameras: "Add camera"
        case .secure: "Add Nest Secure"
        case .protects: "Add Protect"
        }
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
            .overlay(alignment: .topTrailing) {
                if thermostat.isEco {
                    Image("eco-leaf-green")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                        .padding(5)
                        .background(Circle().fill(.white))
                        .offset(x: 4, y: -2)
                }
            }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            VStack(spacing: 2) {
                Text(thermostat.name)
                    .font(.nest(16))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(status)
                    .font(.nest(12))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(thermostat.name), \(thermostat.summary)")
    }

    private var status: String {
        if !thermostat.isOnline { return "Offline" }
        switch thermostat.activity {
        case .heating: return "Heating · now \(thermostat.ambient)°"
        case .cooling: return "Cooling · now \(thermostat.ambient)°"
        case .idle: return "Now \(thermostat.ambient)°"
        case .off: return "Off · now \(thermostat.ambient)°"
        }
    }

    private var label: String {
        if !thermostat.isOnline { return "—" }
        if thermostat.mode == .off { return "Off" }
        if let text = thermostat.centerText { return text }
        return "\(thermostat.target)"
    }
}

private struct CameraCircle: View {
    let name: String
    var demo = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(hex: 0x2B3036))
                if demo {
                    SimulatedFeed(name: "")
                        .scaleEffect(1.6)
                        .clipShape(Circle())
                        .allowsHitTesting(false)
                } else {
                    Image("product-camera")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 62, height: 78)
                }
                Circle().stroke(Color(hex: 0x1B8CE0), lineWidth: 3)
            }
            .overlay(alignment: .bottom) {
                Text(demo ? "LIVE" : "CAMERA")
                    .font(.nest(9, .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .frame(height: 16)
                    .background(Capsule().fill(demo ? Color(hex: 0xE53935) : Color(hex: 0x1B8CE0)))
                    .offset(y: 7)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            VStack(spacing: 2) {
                Text(name)
                    .font(.nest(16))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(demo ? "Streaming" : "Tap to watch")
                    .font(.nest(12))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name), camera")
        .accessibilityHint("Opens live view")
    }
}

private struct SecureCircle: View {
    let name: String
    let visual: SecureStore.Visual

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(.black.opacity(0.3))
                Circle().stroke(visual.ringColor, lineWidth: 3)
                Image(systemName: visual.heroSymbol)
                    .font(.system(size: 44))
                    .foregroundStyle(.white)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            VStack(spacing: 2) {
                Text("Nest Secure").font(.nest(16)).foregroundStyle(.white)
                Text(visual.word).font(.nest(12)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nest Secure, \(visual.word)")
    }
}

private struct ProtectCircle: View {
    let device: ProtectDevice

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(hex: 0xEDEFF1))
                Circle().stroke(device.color, lineWidth: 4)
                Circle().fill(device.color.opacity(0.18)).padding(18)
                Image(systemName: device.level == .ok ? "checkmark" : "exclamationmark")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(device.color)
            }
            .frame(width: 108, height: 108)
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)

            VStack(spacing: 2) {
                Text(device.name).font(.nest(16)).foregroundStyle(.white).lineLimit(1)
                Text(device.statusText).font(.nest(12)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(device.name), Protect, \(device.statusText)")
    }
}

private struct AddCircle: View {
    var title = "Add a product"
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

            Text(title)
                .font(.nest(16))
                .foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Two (or more) lines of text that take turns, pushing each other out like the old app's
/// name-and-weather caption.
private struct FlipText: View {
    let lines: [String]
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(lines[min(index, lines.count - 1)])
            .id(index)
            .transition(reduceMotion ? .opacity : .push(from: .bottom))
            .task(id: lines) {
                index = 0
                guard lines.count > 1 else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(4))
                    if Task.isCancelled { break }
                    withAnimation(.easeInOut(duration: 0.45)) { index = (index + 1) % lines.count }
                }
            }
            .clipped()
    }
}

/// The big round "button" at the top of the home screen, drawn like the old app's: a thin
/// darker outer ring, a lighter band, and a slightly darker disc with a big white icon. All of
/// it is translucent, so the sky shows through. Measured from a screenshot of the real app.
private struct HeroCircle: View {
    let symbol: String
    /// Tint for the outer ring. Plain translucent black when there's nothing to report.
    let ring: Color
    /// Away shows the thin cyan arc the old app drew around the circle.
    var away = false

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.07))
            Circle().strokeBorder(ring == .white.opacity(0.35) ? Color.black.opacity(0.16) : ring, lineWidth: 3)
            Circle().fill(.black.opacity(0.11)).padding(8)
            if away {
                Circle()
                    .trim(from: 0, to: 0.78)
                    .stroke(NestTheme.spinner, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-60))
                    .padding(1.5)
            }
            if away {
                AwayGlyph(size: 60)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 60))
                    .foregroundStyle(.white)
                    .offset(y: -2)
            }
        }
        .frame(width: 114, height: 114)
        .accessibilityHidden(true)
    }
}

/// A house with a person walking out of it, drawn from two system symbols.
private struct AwayGlyph: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Image(systemName: "house.fill")
                .font(.system(size: size))
                .foregroundStyle(.white)
            Image(systemName: "figure.walk")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(Color(hex: 0x2A3340))
                .offset(y: size * 0.1)
        }
        .offset(y: -2)
    }
}

/// The Home / Away chooser. Like the old app, the screen dims and the two choices stack up the
/// middle. Picking one spins a cyan ring around it while the change goes through, then closes.
private struct PresenceOverlay: View {
    enum Choice { case home, away }

    let isAway: Bool
    let hasSecure: Bool
    let onPick: (Choice) -> Void
    let onOpenSecure: () -> Void
    let onClose: () -> Void

    @State private var picked: Choice?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(hex: 0x16191D).opacity(0.94)
                .ignoresSafeArea()
                .onTapGesture { if picked == nil { onClose() } }

            VStack(spacing: 34) {
                option(.home, "Home", note: "No recent activity")
                option(.away, "Away", note: nil)

                if hasSecure, picked == nil {
                    Button("Open Nest Secure") {
                        onClose()
                        onOpenSecure()
                    }
                    .font(.nest(16))
                    .foregroundStyle(NestTheme.spinner)
                    .padding(.top, 6)
                }
            }
            .offset(y: -10)
        }
        .foregroundStyle(.white)
    }

    private func option(_ choice: Choice, _ title: String, note: String?) -> some View {
        let current = (choice == .away) == isAway
        let busy = picked == choice
        let hidden = picked != nil && !busy

        return Button {
            guard picked == nil else { return }
            picked = choice
            onPick(choice)
            Task {
                try? await Task.sleep(for: .seconds(1.1))
                onClose()
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(.black.opacity(0.35))
                    if busy { spinner }
                    if choice == .home {
                        Image(systemName: "house.fill").font(.system(size: 52)).offset(y: -2)
                    } else {
                        AwayGlyph(size: 52)
                    }
                }
                .frame(width: 104, height: 104)

                Text(title)
                    .font(.nest(26))
                if let note {
                    Text(note)
                        .font(.nest(13))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .opacity(hidden ? 0 : (current || busy ? 1 : 0.6))
            .animation(.easeInOut(duration: 0.3), value: hidden)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    @ViewBuilder
    private var spinner: some View {
        if reduceMotion {
            ring(degrees: -60)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ring(degrees: (t.truncatingRemainder(dividingBy: 1.0)) * 360 - 60)
            }
        }
    }

    private func ring(degrees: Double) -> some View {
        Circle()
            .trim(from: 0, to: 0.6)
            .stroke(
                AngularGradient(
                    stops: [.init(color: NestTheme.spinner.opacity(0), location: 0), .init(color: NestTheme.spinner, location: 0.6)],
                    center: .center
                ),
                style: StrokeStyle(lineWidth: 3, lineCap: .round)
            )
            .rotationEffect(.degrees(degrees))
    }
}
