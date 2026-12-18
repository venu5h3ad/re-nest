//
//  SetupFlowView.swift
//  reNest
//
//  "Add a product", styled after the old Nest setup screens: a bright blue header with
//  the product name, a light page, concentric circles behind a status icon, and wide
//  blue buttons. Each product (a NoLongerEvil thermostat, Homebridge thermostats, Nest
//  Secure) is one choice among equals, and each ends with a live connection test.
//

import SwiftUI

private let installCommand = """
git clone https://github.com/osahum/nest-secure-resurrection.git
cd nest-secure-resurrection
sudo ./install.sh
"""

private enum Links {
    static let noLongerEvil = URL(string: "https://docs.nolongerevil.com")!
    static let homebridge = URL(string: "https://github.com/n0rt0nthec4t/homebridge-nest-accfactory")!
    static let secure = URL(string: "https://github.com/osahum/nest-secure-resurrection")!
}

struct SetupFlowView: View {
    private enum Product {
        case noLongerEvil, homebridge, nestCloud, secure, protect

        var title: String {
            switch self {
            case .nestCloud: "Nest cameras (direct)"
            case .noLongerEvil: "Nest Learning Thermostat"
            case .homebridge: "Homebridge thermostats"
            case .secure: "Nest Secure"
            case .protect: "Nest Protect"
            }
        }

        var learnMore: URL {
            switch self {
            case .noLongerEvil: Links.noLongerEvil
            case .homebridge, .nestCloud: Links.homebridge
            case .secure: Links.secure
            case .protect: URL(string: "https://github.com/iMicknl/ha-nest-protect")!
            }
        }
    }

    private enum Step: Equatable {
        case welcome, products, demoPair
        case nleForm, homebridgeForm, nestCloudForm, secureHelp, secureForm, protectForm
        case testing
        case success(String)
        case failure(String)
    }

    var startAtProducts = false
    var startAtSecure = false
    var onClose: () -> Void

    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store
    @Environment(NestProtectStore.self) private var protect

    @State private var step: Step
    @State private var product: Product?

    @State private var nleAddress = ""
    @State private var nleKey = ""
    @State private var hbAddress = ""
    @State private var hbUser = ""
    @State private var hbPassword = ""
    @State private var cloudToken = ""
    @State private var cloudDevice = ""
    @State private var secureAddress = ""
    @State private var demoProduct: DemoProduct?
    @State private var protectIssue = ""
    @State private var protectCookie = ""
    @State private var protectKey = ""
    @State private var secureToken = ""
    @State private var homeName = "Home"
    @State private var pasteNote: String?

    @State private var thermoTester = ThermostatTester()
    @State private var secureTester = ConnectionTester()

    init(startAtProducts: Bool = false, startAtSecure: Bool = false, onClose: @escaping () -> Void) {
        self.startAtProducts = startAtProducts
        self.startAtSecure = startAtSecure
        self.onClose = onClose
        _step = State(initialValue: startAtSecure ? .secureHelp : (startAtProducts ? .products : .welcome))
        _product = State(initialValue: startAtSecure ? .secure : nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ZStack {
                pageBackground.ignoresSafeArea()
                ScrollView {
                    page
                        .padding(.horizontal, 24)
                        .padding(.vertical, 28)
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)

                if step == .testing {
                    NestLoadingView(caption: "Connecting…")
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: step)
    }

    @ViewBuilder
    private var pageBackground: some View {
        switch step {
        case .welcome: SkyBackground()
        case .success: NestTheme.successBackground
        case .products: Color(hex: 0xF9F9F9)
        default: NestTheme.setupPage
        }
    }

    // MARK: Header

    private var header: some View {
        ZStack {
            VStack(spacing: 2) {
                Text(step == .products ? "Add product" : "Setup").font(.nest(19, .medium))
                if let subtitle = product?.title, step != .welcome, step != .products {
                    Text(subtitle).font(.nest(13)).opacity(0.8)
                }
            }
            .frame(maxWidth: .infinity)

            HStack {
                if canGoBack {
                    Button(action: goBack) {
                        Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold))
                    }
                    .accessibilityLabel("Back")
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("Close setup")
            }
            .padding(.horizontal, 20)
        }
        .foregroundStyle(.white)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(step == .products ? AnyShapeStyle(NestTheme.addBar) : AnyShapeStyle(NestTheme.sky))
                .ignoresSafeArea(edges: .top)
        }
    }

    private var canGoBack: Bool {
        switch step {
        case .welcome, .products, .testing, .success: false
        default: true
        }
    }

    private func goBack() {
        switch step {
        case .nleForm, .homebridgeForm, .nestCloudForm, .secureHelp, .protectForm, .demoPair: step = .products
        case .secureForm: step = .secureHelp
        case .failure:
            switch product {
            case .noLongerEvil: step = .nleForm
            case .homebridge: step = .homebridgeForm
            case .nestCloud: step = .nestCloudForm
            case .secure: step = .secureForm
            case .protect: step = .protectForm
            case nil: step = .products
            }
        default: break
        }
    }

    // MARK: Pages

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome: welcome
        case .products: products
        case .demoPair: demoPair
        case .nleForm: nleForm
        case .homebridgeForm: homebridgeForm
        case .nestCloudForm: nestCloudForm
        case .secureHelp: secureHelp
        case .secureForm: secureForm
        case .protectForm: protectForm
        case .testing: testing
        case .success(let message): success(message)
        case .failure(let message): failure(message)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.nest(28, .medium))
            .foregroundStyle(NestTheme.titleText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.nest(16))
            .foregroundStyle(NestTheme.bodyText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ label: String, _ placeholder: String, text: Binding<String>, secure isSecret: Bool = false, url: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.nest(13, .medium)).foregroundStyle(NestTheme.bodyText)
            Group {
                if isSecret {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                        .keyboardType(url ? .URL : .default)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.nest(17))
            .padding(14)
            .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xDADDE0), lineWidth: 1))
        }
    }

    // MARK: Welcome and product list

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image("renest-logo-white")
                .resizable()
                .scaledToFit()
                .frame(height: 48)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .accessibilityLabel("reNest")
            Text("Welcome")
                .font(.nest(30, .medium))
                .foregroundStyle(.white)
            Text("reNest brings the classic Nest look to Nest hardware that still works after Google's cloud went away. Add the products you have, one at a time.")
                .font(.nest(17))
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
            Button("Add a product") { step = .products }
                .buttonStyle(NestButtonStyle(onGradient: true))
                .padding(.top, 12)
            Button("Skip for now", action: onClose)
                .buttonStyle(NestButtonStyle(filled: false, onGradient: true))
        }
    }

    private var products: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Choose the product you're setting up.")
                .font(.nest(16))
                .foregroundStyle(Color(hex: 0x3F4150))

            if store.debugHouse {
                Text("Demo home is on, so each group also has a pretend product that walks through setup and then appears in your demo house.")
                    .font(.nest(13))
                    .foregroundStyle(NestTheme.bodyText)
            }

            category("Doorbells", banner: nil) {
                productRow("pair-doorbell", "Nest Hello and Nest Doorbell", "Sign in with a Google Home token, same as cameras") {
                    product = .nestCloud
                    step = .nestCloudForm
                }
                demoRow(.doorbell)
            }

            category("Cameras", banner: nil) {
                productRow("product-camera", "Nest cameras (direct)", "Sign in with a Google Home token, no Homebridge") {
                    product = .nestCloud
                    step = .nestCloudForm
                }
                demoRow(.camera)
            }

            category("Thermostats", banner: nil) {
                productRow("product-thermostat-d3", "Nest Learning Thermostat", "Gen 1 or 2 running NoLongerEvil firmware") {
                    product = .noLongerEvil
                    step = .nleForm
                }
                Divider()
                productRow("product-thermostat-e", "Homebridge thermostats", "Nest Accfactory or any Homebridge thermostat") {
                    product = .homebridge
                    step = .homebridgeForm
                }
                Divider()
                productRow("sparkles", "Try the demo thermostat", "A simulated thermostat, no hardware needed") {
                    product = nil
                    store.setDemo(true)
                    step = .success("A demo thermostat is on your home screen. It isn't connected to anything, but it's a good way to try the dial.")
                }
                demoRow(.thermostat)
            }

            category("Nest Secure", banner: nil) {
                productRow("product-secure", "Nest Secure", "Guard, Detect and Tag, through your own server") {
                    product = .secure
                    step = .secureHelp
                }
                demoRow(.detect)
            }

            category("Nest Protect", banner: nil) {
                productRow("protect-puck-ok", "Nest Protect", "Smoke and CO alarms, read from your Nest account") {
                    product = .protect
                    step = .protectForm
                }
                demoRow(.protect)
            }

            category("Temperature Sensors", banner: nil) {
                productRow("puck-sensor-idle", "Nest Temperature Sensor", "Room sensors, read from your Nest account") {
                    product = .protect
                    step = .protectForm
                }
                demoRow(.sensor)
            }

            category("Locks", banner: nil) {
                productRow("lock.fill", "Nest x Yale Lock", "Lock and unlock from your Nest account") {
                    product = .protect
                    step = .protectForm
                }
                demoRow(.lock)
            }
        }
    }

    /// A group of setup choices under a heading, like the old Add product list.
    private func category<Rows: View>(_ title: String, banner: String?, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.nest(20, .medium))
                .foregroundStyle(NestTheme.titleText)
            VStack(spacing: 0) {
                rows()
            }
            .background(.white)
            .overlay(alignment: .top) { Rectangle().fill(Color(hex: 0xE3E5E8)).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0xE3E5E8)).frame(height: 1) }
            .padding(.horizontal, -24)   // rows run edge to edge, like the original
        }
    }

    @ViewBuilder
    private func demoRow(_ item: DemoProduct) -> some View {
        if store.debugHouse {
            Divider()
            productRow(item.rowImage, "Demo: \(item.title)", item.subtitle) {
                demoProduct = item
                step = .demoPair
            }
        }
    }

    @ViewBuilder
    private var demoPair: some View {
        if let demoProduct {
            DemoPairView(product: demoProduct) { name in
                store.addDemoProduct(demoProduct, name: name)
                if demoProduct == .detect { secure.demoAddSensor(name: name) }
                step = .success("\(name) was added to your demo house. It's on your home screen.")
            }
            .id(demoProduct)
        }
    }

    /// A photo across the top of a setup page.
    private func heroImage(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }

    /// Setup rows use plain icons, not product photos.
    static func rowSymbol(_ name: String) -> String {
        switch name {
        case "product-camera", "pair-camera-hero": return "video.fill"
        case "pair-doorbell": return "bell.fill"
        case "product-thermostat-d3", "product-thermostat-e", "pair-thermo-d3": return "thermometer.medium"
        case "product-secure", "pair-detect": return "shield.fill"
        case "protect-puck-ok", "pair-protect-key": return "smoke.fill"
        case "puck-sensor-idle", "pair-sensor-hero": return "sensor.fill"
        default: return name.contains(".") || name == "sparkles" ? name : "square.grid.2x2.fill"
        }
    }

    private func productRow(_ symbol: String, _ title: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: Self.rowSymbol(symbol))
                    .font(.system(size: 22))
                    .foregroundStyle(NestTheme.blue)
                    .frame(width: 46, height: 46)
                    .background(Color(hex: 0xEEF4FA), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nest(17, .medium)).foregroundStyle(NestTheme.titleText)
                    Text(subtitle).font(.nest(14)).foregroundStyle(NestTheme.bodyText)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: NoLongerEvil

    private var nleForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            heroImage("hero-thermostat")
            title("Connect your thermostat")
            paragraph("Gen 1 and Gen 2 Learning Thermostats can check in to a NoLongerEvil server instead of Nest's retired cloud. Enter the address of that server's control panel. It's the one on port 8082.")
            field("Server address", "192.168.1.50:8082", text: $nleAddress, url: true)
            field("API key (only if you turned on the control login)", "Optional", text: $nleKey, secure: true)
            Link("How NoLongerEvil works", destination: Links.noLongerEvil)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)
            Button("Connect") { connectNLE() }
                .buttonStyle(NestButtonStyle())
                .disabled(nleAddress.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func connectNLE() {
        product = .noLongerEvil
        step = .testing
        Task {
            if await thermoTester.runNoLongerEvil(address: nleAddress, key: nleKey) {
                store.connectNLE(address: nleAddress, apiKey: nleKey)
                let count = thermoTester.count
                step = .success(count > 0
                    ? "reNest found \(count == 1 ? "1 thermostat" : "\(count) thermostats") on your NoLongerEvil server."
                    : "Connected to your NoLongerEvil server, but no thermostat has checked in yet. Reboot the thermostat and it will show up here.")
            } else {
                step = .failure(thermoTester.failure ?? "Something unexpected happened.")
            }
        }
    }

    // MARK: Homebridge

    private var homebridgeForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Connect Homebridge")
            paragraph("reNest signs in to Homebridge's web interface and picks up its thermostats. Nest devices show up there through the Nest Accfactory plugin, which handles your Google or Nest account. Homebridge needs to be running in insecure mode (-I) so that accessories can be controlled.")
            field("Homebridge address", "homebridge.local:8581", text: $hbAddress, url: true)
            field("Username (leave empty if login is off)", "admin", text: $hbUser)
            field("Password", "Password", text: $hbPassword, secure: true)
            Link("About Nest Accfactory", destination: Links.homebridge)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)
            Button("Connect") { connectHomebridge() }
                .buttonStyle(NestButtonStyle())
                .disabled(hbAddress.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func connectHomebridge() {
        product = .homebridge
        step = .testing
        Task {
            if await thermoTester.runHomebridge(address: hbAddress, user: hbUser, password: hbPassword) {
                store.connectHomebridge(address: hbAddress, username: hbUser, password: hbPassword)
                let count = thermoTester.count
                step = .success(count > 0
                    ? "reNest found \(count == 1 ? "1 thermostat" : "\(count) thermostats") in Homebridge."
                    : "Connected to Homebridge, but it isn't showing any thermostats yet. Check that the Nest Accfactory plugin is running.")
            } else {
                step = .failure(thermoTester.failure ?? "Something unexpected happened.")
            }
        }
    }

    // MARK: Nest cameras, directly from your Google Home account

    private var nestCloudForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            heroImage("hero-camera")
            title("Nest cameras (direct)")
            paragraph("reNest can sign in to your Google Home account itself and show live video from your Nest cameras. No Homebridge needed. It does what Nest Accfactory does, using Google's internal Google Home service, which isn't an official API and could stop working.")

            numbered(1, "On a Mac, download the Nest Accfactory sign-in helper (a DMG from the plugin's GitHub releases) and run it in Terminal.")
            numbered(2, "Sign in with the Google account that has your cameras.")
            numbered(3, "Copy the Refresh token and Device ID it prints into the boxes below.")

            Link("Sign-in helper instructions", destination: URL(string: "https://github.com/n0rt0nthec4t/homebridge-nest-accfactory/blob/main/tools/macos-sign-in/README.md")!)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)

            paragraph("The refresh token works like a password for your Google Home data. reNest keeps it in the iPhone Keychain and sends it only to Google. You can delete it any time in Settings.")

            field("Refresh token", "Paste the refresh token", text: $cloudToken, secure: true)
            field("Device ID (keep the one the helper printed)", "Optional", text: $cloudDevice)

            Button("Connect") { connectNestCloud() }
                .buttonStyle(NestButtonStyle())
                .disabled(cloudToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func connectNestCloud() {
        product = .nestCloud
        step = .testing
        Task {
            if let error = await store.nestCloud.connect(refreshToken: cloudToken, deviceID: cloudDevice) {
                step = .failure(error)
            } else {
                cloudToken = ""
                let count = store.nestCloud.cameras.count
                step = .success(count > 0
                    ? "Found \(count == 1 ? "1 camera" : "\(count) cameras") on your Google Home account. Tap a camera on the home screen for live video."
                    : "Signed in, but Google Home shows no cameras on this account.")
            }
        }
    }

    // MARK: Nest Protect

    private var protectForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Your Nest account")
            paragraph("reNest can read your Protects (smoke and CO status, batteries) and Temperature Sensors from your Nest account, and lock or unlock a Nest x Yale lock, the way the Home Assistant Nest Protect and Nest x Yale integrations do. It uses Nest's own web services, which aren't official APIs and could stop working. Protects and sensors are read-only, so reNest can't hush or test an alarm, and it doesn't replace the Nest or Google Home app's alerts. The lock part is new and unproven, so don't rely on it to secure your home.")

            numbered(1, "On a computer, install the \"Nest Auth Helper\" browser extension, or open Chrome's developer tools on home.nest.com.")
            numbered(2, "Sign in to your Google account. Copy the issue_token address (it starts with https://accounts.google.com), the cookie, and the API key.")
            numbered(3, "Paste them below.")

            Link("Where to find them", destination: URL(string: "https://github.com/iMicknl/ha-nest-protect")!)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)

            paragraph("The cookie works like being signed in to your Google account in that browser. reNest keeps all three in the iPhone Keychain and sends them only to Google and Nest. You can delete them any time in Settings.")

            field("issue_token", "https://accounts.google.com/o/oauth2/iframerpc?…", text: $protectIssue, url: true)
            field("Cookie", "Paste the cookie", text: $protectCookie, secure: true)
            field("API key", "AIza…", text: $protectKey, secure: true)

            Button("Connect") { connectProtect() }
                .buttonStyle(NestButtonStyle())
                .disabled(protectIssue.isEmpty || protectCookie.isEmpty || protectKey.isEmpty)
        }
    }

    private func connectProtect() {
        product = .protect
        step = .testing
        Task {
            if let error = await protect.connect(issueToken: protectIssue, cookie: protectCookie, apiKey: protectKey) {
                step = .failure(error)
            } else {
                protectIssue = ""; protectCookie = ""; protectKey = ""
                await protect.refreshLocks()
                let protects = protect.devices.count
                let sensors = protect.sensors.count
                let locks = protect.locks.count
                var parts: [String] = []
                if locks > 0 { parts.append(locks == 1 ? "1 Lock" : "\(locks) Locks") }
                if protects > 0 { parts.append(protects == 1 ? "1 Protect" : "\(protects) Protects") }
                if sensors > 0 { parts.append(sensors == 1 ? "1 Temperature Sensor" : "\(sensors) Temperature Sensors") }
                step = .success(parts.isEmpty
                    ? "Signed in, but this Nest account shows no Protects, Temperature Sensors or Locks."
                    : "Found \(parts.joined(separator: ", ")) on your Nest account. They're on your home screen.")
            }
        }
    }

    // MARK: Nest Secure

    private func numbered(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.nest(14, .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(NestTheme.blue))
            Text(text)
                .font(.nest(16))
                .foregroundStyle(NestTheme.titleText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var secureHelp: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Before you connect")
            paragraph("Nest Secure talks to a small server you run at home, using the open-source nest-secure-resurrection project. Your Nest Guard connects to that server instead of Google's retired cloud.")

            numbered(1, "On a Linux computer that stays on at home (a Raspberry Pi works), get the project and run its installer:")

            VStack(alignment: .leading, spacing: 8) {
                Text(installCommand)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    UIPasteboard.general.string = installCommand
                } label: {
                    Label("Copy commands", systemImage: "doc.on.doc").font(.nest(14))
                }
            }
            .padding(12)
            .background(Color(hex: 0xEDEFF1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            numbered(2, "Open the setup page it prints in a browser, and pair your Nest Guard using the 6-character Entry Key on its bottom label.")
            numbered(3, "On that page, copy the phone pairing link (it starts with nsr://) or the access key.")

            Link("Read the full guide on GitHub", destination: Links.secure)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)

            paragraph("This is an experimental community project with no warranty. Don't rely on it as your only alarm.")

            Button("I'm ready") { product = .secure; step = .secureForm }
                .buttonStyle(NestButtonStyle())
        }
    }

    private var secureForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Connect Nest Secure")
            paragraph("Paste the pairing link from your server's setup page, or type the address and access key yourself.")

            HStack {
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first, let pairing = ServerURL.parsePairing(text) else {
                        pasteNote = "That doesn't look like a pairing link."
                        return
                    }
                    secureAddress = pairing.address
                    secureToken = pairing.token
                    homeName = pairing.name
                    pasteNote = "Pairing link filled in."
                }
                if let pasteNote {
                    Text(pasteNote).font(.nest(14)).foregroundStyle(NestTheme.bodyText)
                }
            }

            field("Server address", "192.168.1.50:8420", text: $secureAddress, url: true)
            field("Access key", "Access key", text: $secureToken, secure: true)
            field("Home name", "Home", text: $homeName)

            Button("Connect") { connectSecure() }
                .buttonStyle(NestButtonStyle())
                .disabled(secureAddress.trimmingCharacters(in: .whitespaces).isEmpty
                          || secureToken.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func connectSecure() {
        product = .secure
        step = .testing
        Task {
            await secureTester.run(address: secureAddress, token: secureToken, homeName: homeName)
            if let verified = secureTester.verified {
                secure.connect(verified)
                var message = "reNest is connected to \(verified.homeName). You can turn Nest Secure to Home or Away, and turn it off with your passcode, from the home screen."
                if case .warning(let note) = secureTester.guardOnline { message += "\n\n" + note }
                step = .success(message)
            } else {
                let phases = [secureTester.reachable, secureTester.accepted, secureTester.guardOnline]
                step = .failure(firstFailure(in: phases))
            }
        }
    }

    private func firstFailure(in phases: [ConnectionTester.Phase]) -> String {
        for phase in phases {
            if case .failed(let text) = phase { return text }
        }
        return "Something unexpected happened."
    }

    // MARK: Testing, success, failure

    private var testing: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("Connecting…")
            if product == .nestCloud || product == .protect {
                HStack(spacing: 12) {
                    ProgressView()
                    paragraph(product == .protect ? "Signing in to your Nest account and looking for Protects…" : "Signing in to Google Home and looking for cameras…")
                }
            } else if product == .secure {
                StatusRow(title: "Server reachable", phase: secureTester.reachable)
                StatusRow(title: "Access key accepted", phase: secureTester.accepted)
                StatusRow(title: "Nest Guard online", phase: secureTester.guardOnline)
            } else {
                StatusRow(title: "Server reachable", phase: thermoTester.reachable)
                StatusRow(title: "Sign-in accepted", phase: thermoTester.accepted)
                StatusRow(title: "Thermostats found", phase: thermoTester.found)
            }
        }
    }

    private func success(_ message: String) -> some View {
        VStack(spacing: 20) {
            Illustration(outer: Color(hex: 0xE3F3DB), inner: Color(hex: 0xD2EDC6))
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(NestTheme.armedGreen)
            Text(demoProduct != nil && product == nil ? "Added" : "Connected")
                .font(.nest(30, .medium))
                .foregroundStyle(NestTheme.titleText)
            Text(message)
                .font(.nest(16))
                .foregroundStyle(NestTheme.bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                Button("Add another product") { product = nil; demoProduct = nil; step = .products }
                    .buttonStyle(NestButtonStyle())
                Button("Continue", action: onClose)
                    .buttonStyle(NestButtonStyle())
            }
            .padding(.top, 8)
        }
    }

    private func failure(_ message: String) -> some View {
        VStack(spacing: 20) {
            Illustration(outer: Color(hex: 0xF9F6EA), inner: Color(hex: 0xF9EFC9))
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color(hex: 0xF5C400))
            Text("Something went wrong")
                .font(.nest(30, .medium))
                .foregroundStyle(NestTheme.titleText)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.nest(16))
                .foregroundStyle(NestTheme.bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let product {
                Link(destination: product.learnMore) {
                    Text("Learn more ›").font(.nest(16, .medium)).foregroundStyle(NestTheme.blue)
                }
            }
            Button("Try again", action: goBack)
                .buttonStyle(NestButtonStyle())
                .padding(.top, 8)
        }
    }
}

/// Concentric pale circles with a dark disc and a house in the middle.
private struct Illustration: View {
    let outer: Color
    let inner: Color

    var body: some View {
        ZStack {
            Circle().fill(outer).frame(width: 290, height: 290)
            Circle().fill(inner).frame(width: 205, height: 205)
            Circle().fill(NestTheme.homeDisc).frame(width: 104, height: 104)
            Image(systemName: "house.fill")
                .font(.system(size: 42))
                .foregroundStyle(.white)
        }
        .frame(height: 290)
        .accessibilityHidden(true)
    }
}

// MARK: - Thermostat connection test

@Observable
final class ThermostatTester {
    private(set) var reachable: ConnectionTester.Phase = .idle
    private(set) var accepted: ConnectionTester.Phase = .idle
    private(set) var found: ConnectionTester.Phase = .idle
    private(set) var failure: String?
    private(set) var count = 0

    private func start() {
        reachable = .running
        accepted = .idle
        found = .idle
        failure = nil
        count = 0
    }

    func runNoLongerEvil(address: String, key: String) async -> Bool {
        start()
        let base = ServerURL.normalize(address, defaultPort: NLEBackend.defaultPort)
        guard !base.isEmpty, ServerURL.isAllowed(base) else {
            reachable = .failed(ConnectorError.insecureAddress.localizedDescription)
            return failed(ConnectorError.insecureAddress.localizedDescription)
        }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let backend = NLEBackend(baseURL: base, apiKey: trimmed.isEmpty ? nil : trimmed)

        do {
            try await backend.health()
        } catch ConnectorError.unreachable(let detail) {
            reachable = .failed(ConnectorError.unreachable(detail).localizedDescription)
            return failed(ConnectorError.unreachable(detail).localizedDescription)
        } catch {
            // The server answered, even if not happily. The next step says more.
        }
        reachable = .ok("Server found")

        accepted = .running
        do {
            let devices = try await backend.thermostats()
            accepted = .ok("Connected")
            report(count: devices.count, empty: "None yet. Reboot your thermostat so it checks in.")
            return true
        } catch {
            accepted = .failed(error.localizedDescription)
            return failed(error.localizedDescription)
        }
    }

    func runHomebridge(address: String, user: String, password: String) async -> Bool {
        start()
        let base = ServerURL.normalize(address, defaultPort: 8581)
        guard !base.isEmpty, ServerURL.isAllowed(base) else {
            reachable = .failed(ConnectorError.insecureAddress.localizedDescription)
            return failed(ConnectorError.insecureAddress.localizedDescription)
        }
        let backend = HomebridgeBackend(baseURL: base, username: user.trimmingCharacters(in: .whitespaces), password: password)

        do {
            let devices = try await backend.thermostats()
            reachable = .ok("Homebridge found")
            accepted = .ok("Signed in")
            report(count: devices.count, empty: "None yet. Check that Nest Accfactory is running.")
            return true
        } catch ConnectorError.unreachable(let detail) {
            reachable = .failed(ConnectorError.unreachable(detail).localizedDescription)
            return failed(ConnectorError.unreachable(detail).localizedDescription)
        } catch {
            reachable = .ok("Homebridge found")
            accepted = .failed(error.localizedDescription)
            return failed(error.localizedDescription)
        }
    }

    private func report(count: Int, empty: String) {
        self.count = count
        found = count > 0 ? .ok(count == 1 ? "1 thermostat" : "\(count) thermostats") : .warning(empty)
    }

    private func failed(_ message: String) -> Bool {
        failure = message
        return false
    }
}

// MARK: - Connection test

@Observable
final class ConnectionTester {
    enum Phase: Equatable {
        case idle
        case running
        case ok(String)
        case warning(String)
        case failed(String)
    }

    private(set) var reachable: Phase = .idle
    private(set) var accepted: Phase = .idle
    private(set) var guardOnline: Phase = .idle
    private(set) var verified: ServerConfig?
    private(set) var isRunning = false

    @ObservationIgnored private let api = SecureAPI()

    func reset() {
        guard !isRunning else { return }
        reachable = .idle
        accepted = .idle
        guardOnline = .idle
        verified = nil
    }

    func run(address: String, token: String, homeName: String) async {
        isRunning = true
        defer { isRunning = false }
        verified = nil
        accepted = .idle
        guardOnline = .idle
        reachable = .running

        let base = ServerURL.normalize(address)
        do {
            let health = try await api.health(baseURL: base)
            guard health.ok else {
                reachable = .failed("The server answered, but says it isn't healthy.")
                return
            }
            reachable = .ok(health.product)
        } catch {
            reachable = .failed(error.localizedDescription)
            return
        }

        accepted = .running
        let name = homeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let config = ServerConfig(
            baseURL: base,
            token: token.trimmingCharacters(in: .whitespacesAndNewlines),
            homeName: name.isEmpty ? "Home" : name
        )
        do {
            let status = try await api.status(config)
            accepted = .ok("Access key accepted")
            verified = config
            if status.online {
                let count = status.detects.count
                guardOnline = .ok(count == 1 ? "1 sensor paired" : "\(count) sensors paired")
            } else {
                guardOnline = .warning("Nest Guard isn't online yet. Press the ⓘ button on top of it to wake it, or finish pairing on the server's setup page. You can continue anyway.")
            }
        } catch {
            accepted = .failed(error.localizedDescription)
        }
    }
}

private struct StatusRow: View {
    let title: String
    let phase: ConnectionTester.Phase

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon.frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(tint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        switch phase {
        case .idle: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .running: ProgressView()
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .failed: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }

    private var detail: String? {
        switch phase {
        case .idle, .running: nil
        case .ok(let text), .warning(let text), .failed(let text): text
        }
    }

    private var tint: Color {
        switch phase {
        case .failed: .red
        case .warning: .orange
        default: .secondary
        }
    }
}

// MARK: - Demo pairing (pretend setup for every product, Demo home only)

enum DemoProduct: String, CaseIterable, Identifiable {
    case thermostat, camera, doorbell, detect, protect, sensor, lock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thermostat: "Nest Learning Thermostat"
        case .camera: "Nest Cam"
        case .doorbell: "Nest Hello doorbell"
        case .detect: "Nest Detect (Secure)"
        case .protect: "Nest Protect"
        case .sensor: "Nest Temperature Sensor"
        case .lock: "Nest x Yale Lock"
        }
    }

    var subtitle: String {
        switch self {
        case .thermostat: "Pretend pairing, adds a working thermostat"
        case .camera: "Pretend pairing, adds a camera with a simulated picture"
        case .doorbell: "Pretend pairing, adds a doorbell you can ring"
        case .detect: "Pretend pairing, adds a sensor to your Secure"
        case .protect: "Pretend pairing, adds a smoke and CO alarm"
        case .sensor: "Pretend pairing, adds a room sensor"
        case .lock: "Pretend pairing, adds a lock you can lock and unlock"
        }
    }

    /// An asset shown on the product list.
    var rowImage: String {
        switch self {
        case .thermostat: "product-thermostat-d3"
        case .camera, .doorbell: "product-camera"
        case .detect: "pair-door-sensor"
        case .protect: "protect-puck-ok"
        case .sensor: "puck-sensor-idle"
        case .lock: "lock.fill"
        }
    }

    var defaultName: String {
        switch self {
        case .thermostat: "Hallway"
        case .camera: "Kitchen"
        case .doorbell: "Back Door"
        case .detect: "Garage Door"
        case .protect: "Garage"
        case .sensor: "Nursery"
        case .lock: "Garage Entry"
        }
    }

    // MARK: Pages

    var introImage: String? {
        switch self {
        case .thermostat: "pair-thermo-d3"
        case .camera: "pair-camera-hero"
        case .doorbell: "pair-doorbell"
        case .detect: "pair-detect"
        case .protect: nil
        case .sensor: "pair-sensor-hero"
        case .lock: nil
        }
    }

    var introText: String {
        switch self {
        case .thermostat: "Let's connect your thermostat. You'll turn off the power at the breaker, then put it on its base."
        case .camera: "Let's connect your camera. It needs power and your home Wi-Fi."
        case .doorbell: "Let's connect your doorbell. You'll turn off the power at the breaker first."
        case .detect: "Nest Detect senses motion and tells when a door or window opens. It works with your Nest Guard."
        case .protect: "Nest Protect watches for smoke and carbon monoxide, and tells you which room."
        case .sensor: "A Nest Temperature Sensor tells your thermostat how warm a room really is."
        case .lock: "Your lock locks and unlocks from your phone and keeps a history."
        }
    }

    var prepImage: String? {
        switch self {
        case .thermostat: "pair-thermo-cover"
        case .camera: "pair-outlet"
        case .doorbell: "pair-camera-body"
        case .detect: "pair-door-sensor"
        case .protect: "puck-protect-progress"
        case .sensor: "pair-sensor-wall"
        case .lock: nil
        }
    }

    var prepText: String {
        switch self {
        case .thermostat: "Take the cover off your old thermostat, label the wires, then remove it. Attach the Nest base and push the display on."
        case .camera: "Plug the camera in and wait for it to say it's ready to connect."
        case .doorbell: "Remove your old doorbell, connect the wires to the Nest doorbell and attach it."
        case .detect: "Peel the tab on the sensor. Its light turns on when it's ready."
        case .protect: "Press the button on Protect until the ring spins blue."
        case .sensor: "Pull the tab on the sensor. It powers on and looks for your thermostat."
        case .lock: "Fit the lock to your door, add the batteries and close the door."
        }
    }

    var codeImage: String? {
        switch self {
        case .thermostat: "pair-thermo-key-1"
        case .camera, .doorbell, .detect: "pair-qr"
        case .protect: "pair-protect-key"
        case .sensor: "pair-sensor-device"
        case .lock: nil
        }
    }

    var codeTitle: String {
        switch self {
        case .thermostat: "Enter the entry key"
        case .protect: "Enter the entry key"
        case .sensor: "Scan the code on the sensor"
        case .lock: "Enter the setup code"
        default: "Scan the QR code"
        }
    }

    var codeText: String {
        switch self {
        case .thermostat: "On the thermostat, open Settings, then Nest App, and it shows an entry key. (Pretend: tap Continue.)"
        case .protect: "The entry key is printed on the back of Protect. (Pretend: tap Continue.)"
        case .lock: "Enter the code on the keypad. (Pretend: tap Continue.)"
        default: "Point your phone's camera at the code. (Pretend: tap Scan.)"
        }
    }

    var codeButton: String {
        switch self {
        case .thermostat, .protect, .lock: "Continue"
        default: "Scan"
        }
    }

    var rooms: [String] {
        switch self {
        case .doorbell, .lock: ["Front Door", "Back Door", "Side Door", "Garage Entry"]
        default: ["Living Room", "Kitchen", "Bedroom", "Hallway", "Garage", "Office"]
        }
    }
}

struct DemoPairView: View {
    let product: DemoProduct
    var onFinish: (String) -> Void

    private enum Page { case intro, prep, code, connecting, name }

    @State private var page: Page = .intro
    @State private var name = ""
    @State private var progress = 0

    private let stages = ["Finding your device", "Connecting to Wi-Fi", "Checking for updates", "Almost done"]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch page {
            case .intro: intro
            case .prep: prep
            case .code: code
            case .connecting: connecting
            case .name: nameStep
            }
        }
        .animation(.easeInOut(duration: 0.2), value: page)
        .onAppear { if name.isEmpty { name = product.defaultName } }
    }

    // MARK: Pages

    private var intro: some View {
        VStack(alignment: .leading, spacing: 18) {
            picture(product.introImage, fallback: product == .lock ? "lock.fill" : "smoke.fill")
            heading(product.title)
            body(product.introText)
            Button("Get started") { page = .prep }.buttonStyle(NestButtonStyle())
            Text("Demo: this is a pretend setup. Nothing is connected.")
                .font(.nest(12)).foregroundStyle(NestTheme.bodyText.opacity(0.7))
        }
    }

    private var prep: some View {
        VStack(alignment: .leading, spacing: 18) {
            picture(product.prepImage, fallback: "wrench.and.screwdriver.fill")
            heading("Get it ready")
            body(product.prepText)
            Button("It's ready") { page = .code }.buttonStyle(NestButtonStyle())
        }
    }

    private var code: some View {
        VStack(alignment: .leading, spacing: 18) {
            picture(product.codeImage, fallback: "number.square.fill", small: product.codeImage == "pair-qr")
            heading(product.codeTitle)
            body(product.codeText)
            Button(product.codeButton) { startConnecting() }.buttonStyle(NestButtonStyle())
        }
    }

    private var connecting: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image("wifi-4").resizable().scaledToFit().frame(width: 30)
                heading("Connecting…")
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(stages.enumerated()), id: \.offset) { index, text in
                    HStack(spacing: 12) {
                        if index < progress {
                            Image("pair-check").resizable().scaledToFit().frame(width: 22)
                        } else if index == progress {
                            ProgressView().frame(width: 22)
                        } else {
                            Circle().stroke(NestTheme.bodyText.opacity(0.3), lineWidth: 1.5).frame(width: 18)
                                .frame(width: 22)
                        }
                        Text(text)
                            .font(.nest(17))
                            .foregroundStyle(index <= progress ? NestTheme.titleText : NestTheme.bodyText.opacity(0.6))
                    }
                }
            }
            .padding(.top, 6)
        }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            picture(product.introImage ?? product.prepImage, fallback: "checkmark.circle.fill")
            heading("Where is it?")
            body("Pick a room or type a name. You can change it later.")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(product.rooms, id: \.self) { room in
                        Button { name = room } label: {
                            Text(room)
                                .font(.nest(15))
                                .foregroundStyle(name == room ? .white : NestTheme.blue)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(Capsule().fill(name == room ? NestTheme.blue : NestTheme.blue.opacity(0.1)))
                        }
                    }
                }
            }
            TextField("Name", text: $name)
                .font(.nest(17))
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0xC9CDD2)))
            Button("Finish") {
                onFinish(name.trimmingCharacters(in: .whitespaces).isEmpty ? product.defaultName : name)
            }
            .buttonStyle(NestButtonStyle())
        }
    }

    // MARK: Pieces

    private func startConnecting() {
        progress = 0
        page = .connecting
        Task {
            for _ in stages.indices {
                try? await Task.sleep(for: .seconds(0.9))
                progress += 1
            }
            page = .name
        }
    }

    @ViewBuilder
    private func picture(_ asset: String?, fallback: String, small: Bool = false) -> some View {
        Group {
            if let asset {
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: small ? 150 : 200)
            } else {
                Image(systemName: fallback)
                    .font(.system(size: 64))
                    .foregroundStyle(NestTheme.blue)
                    .frame(height: 140)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.nest(26, .medium))
            .foregroundStyle(NestTheme.titleText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func body(_ text: String) -> some View {
        Text(text)
            .font(.nest(16))
            .foregroundStyle(NestTheme.bodyText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
