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
        case noLongerEvil, homebridge, homeKit, nestCloud, secure

        var title: String {
            switch self {
            case .nestCloud: "Nest cameras (direct)"
            case .noLongerEvil: "Nest Learning Thermostat"
            case .homebridge: "Homebridge thermostats"
            case .homeKit: "Cameras, Protect and more"
            case .secure: "Nest Secure"
            }
        }

        var learnMore: URL {
            switch self {
            case .noLongerEvil: Links.noLongerEvil
            case .homebridge, .homeKit, .nestCloud: Links.homebridge
            case .secure: Links.secure
            }
        }
    }

    private enum Step: Equatable {
        case welcome, products
        case nleForm, homebridgeForm, homeKitForm, nestCloudForm, secureHelp, secureForm
        case testing
        case success(String)
        case failure(String)
    }

    var startAtProducts = false
    var startAtSecure = false
    var onClose: () -> Void

    @Environment(SecureStore.self) private var secure
    @Environment(ThermostatStore.self) private var store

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
            }
        }
        .animation(.easeInOut(duration: 0.2), value: step)
    }

    @ViewBuilder
    private var pageBackground: some View {
        switch step {
        case .welcome: SkyBackground()
        case .success: NestTheme.successBackground
        default: NestTheme.pageBackground
        }
    }

    // MARK: Header

    private var header: some View {
        ZStack {
            VStack(spacing: 2) {
                Text("Setup").font(.nest(19, .medium))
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
        .background(NestTheme.blue.ignoresSafeArea(edges: .top))
    }

    private var canGoBack: Bool {
        switch step {
        case .welcome, .products, .testing, .success: false
        default: true
        }
    }

    private func goBack() {
        switch step {
        case .nleForm, .homebridgeForm, .homeKitForm, .nestCloudForm, .secureHelp: step = .products
        case .secureForm: step = .secureHelp
        case .failure:
            switch product {
            case .noLongerEvil: step = .nleForm
            case .homebridge: step = .homebridgeForm
            case .homeKit: step = .homeKitForm
            case .nestCloud: step = .nestCloudForm
            case .secure: step = .secureForm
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
        case .nleForm: nleForm
        case .homebridgeForm: homebridgeForm
        case .homeKitForm: homeKitForm
        case .nestCloudForm: nestCloudForm
        case .secureHelp: secureHelp
        case .secureForm: secureForm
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
        VStack(alignment: .leading, spacing: 16) {
            title("What would you like to add?")
            VStack(spacing: 0) {
                productRow("thermometer.medium", "Nest Learning Thermostat", "Gen 1 or 2 running NoLongerEvil firmware") {
                    product = .noLongerEvil
                    step = .nleForm
                }
                Divider()
                productRow("homekit", "Homebridge thermostats", "Nest Accfactory, or any HomeKit thermostat") {
                    product = .homebridge
                    step = .homebridgeForm
                }
                Divider()
                productRow("video.fill", "Cameras, Protect and more", "Nest devices through Apple Home") {
                    product = .homeKit
                    step = .homeKitForm
                }
                Divider()
                productRow("icloud.and.arrow.down", "Nest cameras (direct)", "Sign in with a Google Home token, no Homebridge") {
                    product = .nestCloud
                    step = .nestCloudForm
                }
                Divider()
                productRow("shield.lefthalf.filled", "Nest Secure", "Guard, Detect and Tag, through your own server") {
                    product = .secure
                    step = .secureHelp
                }
                Divider()
                productRow("sparkles", "Try the demo thermostat", "A simulated thermostat, no hardware needed") {
                    product = nil
                    store.setDemo(true)
                    step = .success("A demo thermostat is on your home screen. It isn't connected to anything, but it's a good way to try the dial.")
                }
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xE3E5E8), lineWidth: 1))
        }
    }

    private func productRow(_ symbol: String, _ title: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 22))
                    .foregroundStyle(NestTheme.blue)
                    .frame(width: 34)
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

    // MARK: Apple Home (cameras, Protect and anything else Nest Accfactory exposes)

    private var homeKitForm: some View {
        let kit = store.homeKit
        return VStack(alignment: .leading, spacing: 16) {
            title("Cameras, Protect and more")
            paragraph("Nest cameras, Nest Protect and newer thermostats can't talk to reNest directly. The Nest Accfactory plugin in Homebridge signs in to your Google or Nest account and shows each device in Apple's Home app. reNest then reads them from Apple Home, with live camera views included.")

            numbered(1, "Install the Nest Accfactory plugin in Homebridge and sign in to your account there.")
            numbered(2, "In the Home app, add the Homebridge bridge by scanning the QR code in Homebridge's web interface.")
            numbered(3, "Come back here and allow reNest to use Home.")

            Link("About Nest Accfactory", destination: Links.homebridge)
                .font(.nest(15))
                .foregroundStyle(NestTheme.blue)

            switch kit.status {
            case .off:
                Button("Allow Home access") {
                    product = .homeKit
                    store.connectHomeKit()
                }
                .buttonStyle(NestButtonStyle())
            case .waiting:
                HStack(spacing: 10) {
                    ProgressView()
                    paragraph("Waiting for Apple Home…")
                }
            case .denied:
                paragraph("reNest isn't allowed to use Home. Turn on Home for reNest in the Settings app, under Apps → reNest.")
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url)
                        .font(.nest(16, .medium))
                        .foregroundStyle(NestTheme.blue)
                }
            case .ready:
                paragraph("Found \(kit.thermostats.count) thermostat\(kit.thermostats.count == 1 ? "" : "s"), \(kit.protects.count) Protect and \(kit.cameras.count) camera\(kit.cameras.count == 1 ? "" : "s") in Apple Home.")
                Button("Done") {
                    let found = kit.thermostats.count + kit.protects.count + kit.cameras.count
                    step = .success(found > 0
                        ? "reNest is reading your devices from Apple Home. Cameras open to a live view when you tap them."
                        : "Connected to Apple Home, but none of your Nest devices are there yet. Check that Nest Accfactory is running and the bridge is added in the Home app.")
                }
                .buttonStyle(NestButtonStyle())
            }
        }
    }

    // MARK: Nest cameras, directly from your Google Home account

    private var nestCloudForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Nest cameras (direct)")
            paragraph("reNest can sign in to your Google Home account itself and show live video from your Nest cameras. No Homebridge and no HomeKit needed. It does what Nest Accfactory does, using Google's internal Google Home service, which isn't an official API and could stop working.")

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
            if product == .nestCloud {
                HStack(spacing: 12) {
                    ProgressView()
                    paragraph("Signing in to Google Home and looking for cameras…")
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
            Text("Connected")
                .font(.nest(30, .medium))
                .foregroundStyle(NestTheme.titleText)
            Text(message)
                .font(.nest(16))
                .foregroundStyle(NestTheme.bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                Button("Add another product") { product = nil; step = .products }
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
