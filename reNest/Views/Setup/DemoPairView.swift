//
//  DemoPairView.swift
//  reNest
//
//  A pretend setup for every kind of Nest product, shown while the Demo home is on. It walks
//  through the steps the old app used (intro, getting ready, scan or key, connecting, naming)
//  with the original setup pictures, then drops the product into the demo house. Nothing is
//  sent anywhere.
//

import SwiftUI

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
