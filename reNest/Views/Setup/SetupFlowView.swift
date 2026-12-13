//
//  SetupFlowView.swift
//  reNest
//
//  First-run setup: welcome -> what you need -> connect to your
//  nest-secure-resurrection server (with a live test) -> done.
//

import SwiftUI

private let installCommand = """
git clone https://github.com/osahum/nest-secure-resurrection.git
cd nest-secure-resurrection
sudo ./install.sh
"""

struct SetupFlowView: View {
    private enum Step {
        case welcome, prepare, connect, done
    }

    @Environment(SecureStore.self) private var secure
    @AppStorage("setupComplete") private var setupComplete = false

    @State private var step: Step = .welcome
    @State private var tester = ConnectionTester()
    @State private var address = ""
    @State private var token = ""
    @State private var homeName = "Home"
    @State private var pasteNote: String?

    var body: some View {
        ZStack {
            NestTheme.sky.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    logoCard

                    Group {
                        switch step {
                        case .welcome: welcome
                        case .prepare: prepare
                        case .connect: connect
                        case .done: done
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color(uiColor: .systemBackground),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                    )
                    .shadow(color: .black.opacity(0.15), radius: 20, y: 8)
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(.easeInOut(duration: 0.25), value: step)
    }

    // MARK: Pieces

    private var logoCard: some View {
        Image("renest-logo")
            .resizable()
            .scaledToFit()
            .frame(height: 40)
            .padding(.vertical, 18)
            .padding(.horizontal, 30)
            .background(Color(uiColor: .systemBackground), in: Capsule())
            .accessibilityLabel("reNest")
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 30, weight: .light))
    }

    private func numbered(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.semibold))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Welcome")
            Text("Bring your Nest back to life with the classic Nest look. Connect your Nest Secure alarm, or take the thermostat for a spin first.")
                .foregroundStyle(.secondary)

            Button {
                step = .prepare
            } label: {
                Text("Set up Nest Secure").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button {
                setupComplete = true
            } label: {
                Text("Skip for now").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private var prepare: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Before you connect")
            Text("reNest talks to a small server you run at home, using the open-source nest-secure-resurrection project. Your Nest Guard connects to that server instead of Google's retired cloud.")
                .foregroundStyle(.secondary)

            numbered(1, "On a Linux computer that stays on at home (a Raspberry Pi works), get the project and run its installer:")

            VStack(alignment: .leading, spacing: 8) {
                Text(installCommand)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    UIPasteboard.general.string = installCommand
                } label: {
                    Label("Copy commands", systemImage: "doc.on.doc")
                        .font(.footnote)
                }
            }
            .padding(12)
            .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            numbered(2, "Open the setup page it prints in a browser, and pair your Nest Guard using the 6-character Entry Key on its bottom label.")
            numbered(3, "On that page, copy the phone pairing link (it starts with nsr://) or the access key. You'll paste it on the next screen.")

            Link("Read the full guide on GitHub", destination: URL(string: "https://github.com/osahum/nest-secure-resurrection")!)
                .font(.subheadline)

            Text("This is an experimental community project with no warranty. Don't rely on it as your only alarm.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Back") { step = .welcome }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                Button {
                    step = .connect
                } label: {
                    Text("I'm ready").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private var canTest: Bool {
        !address.trimmingCharacters(in: .whitespaces).isEmpty
            && !token.trimmingCharacters(in: .whitespaces).isEmpty
            && !tester.isRunning
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Connect")
            Text("Paste the pairing link from your server's setup page, or type the address and access key yourself.")
                .foregroundStyle(.secondary)

            HStack {
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first, let pairing = ServerURL.parsePairing(text) else {
                        pasteNote = "That doesn't look like a pairing link."
                        return
                    }
                    address = pairing.address
                    token = pairing.token
                    homeName = pairing.name
                    pasteNote = "Pairing link filled in."
                    tester.reset()
                }
                if let pasteNote {
                    Text(pasteNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Server address").font(.footnote).foregroundStyle(.secondary)
                TextField("192.168.1.50:8420", text: $address)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: address) { tester.reset() }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Access key").font(.footnote).foregroundStyle(.secondary)
                SecureField("Access key", text: $token)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: token) { tester.reset() }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Home name").font(.footnote).foregroundStyle(.secondary)
                TextField("Home", text: $homeName)
                    .textFieldStyle(.roundedBorder)
            }

            Button {
                Task { await tester.run(address: address, token: token, homeName: homeName) }
            } label: {
                HStack {
                    if tester.isRunning { ProgressView() }
                    Text(tester.isRunning ? "Testing…" : "Test connection")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canTest)

            VStack(alignment: .leading, spacing: 10) {
                StatusRow(title: "Server reachable", phase: tester.reachable)
                StatusRow(title: "Access key accepted", phase: tester.accepted)
                StatusRow(title: "Nest Guard online", phase: tester.guardOnline)
            }

            if let verified = tester.verified {
                Button {
                    secure.connect(verified)
                    step = .done
                } label: {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.large)
            }

            Button("Back") { step = .prepare }
                .buttonStyle(.bordered)
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.green)
            heading("You're all set")
            Text("reNest is connected to \(secure.config?.homeName ?? "your home"). You can turn Nest Secure to Home or Away, and turn it off with your passcode, from the home screen.")
                .foregroundStyle(.secondary)
            Button {
                setupComplete = true
            } label: {
                Text("Open reNest").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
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
