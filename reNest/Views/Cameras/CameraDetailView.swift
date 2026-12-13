//
//  CameraDetailView.swift
//  reNest
//
//  Live view for a camera that Apple Home knows about (a Nest camera exposed through
//  Homebridge and Nest Accfactory). Uses HomeKit's own stream and snapshot controls.
//

import SwiftUI
import HomeKit

struct CameraDetailView: View {
    let id: String

    @Environment(ThermostatStore.self) private var store
    @State private var controller: CameraController?

    private var camera: HomeKitStore.Camera? {
        store.homeKit.cameras.first { $0.id == id }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let source = controller?.source {
                CameraSourceView(source: source)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 14) {
                    if controller?.failure == nil { ProgressView().tint(.white) }
                    Text(controller?.failure ?? "Connecting to the camera…")
                        .font(.nest(16))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button("Reconnect") { controller?.startStream() }
                    .buttonStyle(NestButtonStyle(filled: false, onGradient: true))
                Button("Snapshot") { controller?.takeSnapshot() }
                    .buttonStyle(NestButtonStyle(onGradient: true))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .navigationTitle(camera?.name ?? "Camera")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            guard controller == nil, let accessory = store.homeKit.accessory(id: id) else { return }
            let created = CameraController(accessory: accessory)
            controller = created
            created.startStream()
        }
        .onDisappear { controller?.stopStream() }
    }
}

// MARK: - Controller

@Observable
final class CameraController: NSObject, HMCameraStreamControlDelegate, HMCameraSnapshotControlDelegate {
    private(set) var source: HMCameraSource?
    private(set) var failure: String?

    @ObservationIgnored private let profile: HMCameraProfile?

    init(accessory: HMAccessory) {
        profile = accessory.cameraProfiles?.first
        super.init()
        profile?.streamControl?.delegate = self
        profile?.snapshotControl?.delegate = self
        if profile == nil { failure = "This accessory doesn't offer a camera stream." }
    }

    func startStream() {
        failure = nil
        profile?.streamControl?.startStream()
    }

    func stopStream() {
        profile?.streamControl?.stopStream()
    }

    func takeSnapshot() {
        profile?.snapshotControl?.takeSnapshot()
    }

    // MARK: HMCameraStreamControlDelegate

    func cameraStreamControlDidStartStream(_ cameraStreamControl: HMCameraStreamControl) {
        source = cameraStreamControl.cameraStream
    }

    func cameraStreamControl(_ cameraStreamControl: HMCameraStreamControl, didStopStreamWithError error: Error?) {
        source = nil
        if let error { failure = "The live view stopped: \(error.localizedDescription)" }
    }

    // MARK: HMCameraSnapshotControlDelegate

    func cameraSnapshotControl(_ cameraSnapshotControl: HMCameraSnapshotControl, didTake snapshot: HMCameraSnapshot?, error: Error?) {
        if let snapshot {
            source = snapshot
        } else if let error {
            failure = "Couldn't take a snapshot: \(error.localizedDescription)"
        }
    }
}

private struct CameraSourceView: UIViewRepresentable {
    let source: HMCameraSource

    func makeUIView(context: Context) -> HMCameraView {
        let view = HMCameraView()
        view.cameraSource = source
        return view
    }

    func updateUIView(_ view: HMCameraView, context: Context) {
        view.cameraSource = source
    }
}
