//
//  NestCameraView.swift
//  reNest
//
//  Live view for a camera found through your Nest / Google Home account (no HomeKit).
//

import SwiftUI

struct NestCameraView: View {
    let id: String

    @Environment(ThermostatStore.self) private var store

    private var camera: NestCamera? { store.nestCloud.camera(id: id) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        .navigationTitle(camera?.name ?? "Camera")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    @ViewBuilder
    private var content: some View {
        if let camera, camera.id.hasPrefix("debug-") {
            DemoCameraScreen(name: camera.name, isDoorbell: camera.isDoorbell)
        } else if let camera, let foyer = store.nestCloud.foyer {
            #if canImport(WebRTC)
            LiveCameraContent(camera: camera, foyer: foyer)
            #else
            notice("Live video needs Google's WebRTC library. In Xcode choose File → Add Package Dependencies, enter https://github.com/stasel/WebRTC, and add the WebRTC product to the reNest target.")
            #endif
        } else {
            notice("This camera isn't available. Open Settings and check your Nest account connection.")
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.nest(16))
            .foregroundStyle(.white.opacity(0.85))
            .multilineTextAlignment(.center)
            .padding(32)
    }
}

#if canImport(WebRTC)
private struct LiveCameraContent: View {
    @State private var session: LiveStreamSession

    init(camera: NestCamera, foyer: FoyerClient) {
        _session = State(initialValue: LiveStreamSession(foyer: foyer, camera: camera))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LiveVideoView(track: session.videoTrack)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)

                if session.videoTrack == nil || session.state != .live {
                    VStack(spacing: 14) {
                        if case .failed(let message) = session.state {
                            Text(message)
                                .font(.nest(16))
                                .foregroundStyle(.white.opacity(0.9))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        } else {
                            ProgressView().tint(.white)
                            Text("Connecting to the camera…")
                                .font(.nest(16))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
            Spacer()
        }
        .safeAreaInset(edge: .bottom) {
            Button("Reconnect") {
                session.stop()
                Task { await session.start() }
            }
            .buttonStyle(NestButtonStyle(filled: false, onGradient: true))
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .task { await session.start() }
        .onDisappear { session.stop() }
    }
}
#endif

/// The simulated camera: a live picture, or a replay of an event picked in the history below.
private struct DemoCameraScreen: View {
    let name: String
    var isDoorbell = false
    @State private var playing: String?

    var body: some View {
        VStack(spacing: 0) {
            SimulatedFeed(name: name)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    if let playing {
                        ZStack(alignment: .topLeading) {
                            Color.black.opacity(0.28)
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill").font(.system(size: 10))
                                Text("RECORDED · \(playing)").font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color(hex: 0x5B58B8)))
                            .padding(10)
                        }
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: playing)
            CameraHistoryPanel(playing: $playing, isDoorbell: isDoorbell)
        }
    }
}
