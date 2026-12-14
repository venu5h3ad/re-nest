//
//  LiveStream.swift
//  reNest
//
//  Live video from a Nest camera over WebRTC, set up the way homebridge-nest-accfactory
//  does it (Apache License 2.0, Mark Hulskamp):
//
//    1. tell Google Home we're about to watch (SendCameraViewIntent)
//    2. make a WebRTC offer: receive-only H.264 video, an audio channel, and a data channel
//    3. send the offer with JoinStream, get the camera's answer back
//    4. extend the stream every 30 seconds, and end it when we leave
//
//  Needs Google's WebRTC library. In Xcode: File > Add Package Dependencies, then enter
//  https://github.com/stasel/WebRTC and add the "WebRTC" product to the reNest target.
//  Without it the app still builds, and the camera screen explains what's missing.
//

#if canImport(WebRTC)

import SwiftUI
import WebRTC

@Observable
final class LiveStreamSession: NSObject, RTCPeerConnectionDelegate {
    enum State: Equatable {
        case idle, connecting, live
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var videoTrack: RTCVideoTrack?

    @ObservationIgnored private let foyer: FoyerClient
    @ObservationIgnored private let camera: NestCamera
    @ObservationIgnored private var peer: RTCPeerConnection?
    @ObservationIgnored private var streamID: String?
    @ObservationIgnored private var extendTask: Task<Void, Never>?
    @ObservationIgnored private var gathering: CheckedContinuation<Void, Never>?

    private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        return RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }()

    init(foyer: FoyerClient, camera: NestCamera) {
        self.foyer = foyer
        self.camera = camera
        super.init()
    }

    // MARK: Start and stop

    func start() async {
        if state == .connecting || state == .live { return }
        state = .connecting
        videoTrack = nil
        do {
            async let intent: Void = foyer.sendViewIntent(googleDeviceID: camera.id)
            let offer = try await makeOffer()
            try await intent

            let reply = try await foyer.joinStream(command: "offer", deviceID: camera.streamingID, sdp: offer.sdp)
            guard reply.joinStatus == 0, reply.responseType == "answer", !reply.sdp.isEmpty, !reply.streamID.isEmpty else {
                throw ConnectorError.rejected("The camera didn't accept the live view request. It may be off, offline or busy.")
            }
            streamID = reply.streamID
            try await offer.peer.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: reply.sdp))
            startExtending()
        } catch {
            fail(error.localizedDescription)
        }
    }

    func stop() {
        extendTask?.cancel()
        extendTask = nil
        let id = streamID
        streamID = nil
        peer?.close()
        peer = nil
        videoTrack = nil
        if state != .idle { state = .idle }

        if let id {
            let foyer = foyer, deviceID = camera.streamingID
            Task {
                _ = try? await foyer.joinStream(command: "end", deviceID: deviceID, streamID: id, endReason: 2)
            }
        }
    }

    private func fail(_ message: String) {
        stop()
        state = .failed(message)
    }

    // MARK: WebRTC

    private func makeOffer() async throws -> (peer: RTCPeerConnection, sdp: String) {
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        config.iceServers = [RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302"])]

        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = Self.factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            throw ConnectorError.unexpected("Couldn't start WebRTC.")
        }
        peer = pc

        _ = pc.dataChannel(forLabel: "webrtc-datachannel", configuration: RTCDataChannelConfiguration())

        let audio = RTCRtpTransceiverInit()
        audio.direction = .sendRecv
        pc.addTransceiver(of: .audio, init: audio)

        let video = RTCRtpTransceiverInit()
        video.direction = .recvOnly
        if let transceiver = pc.addTransceiver(of: .video, init: video) {
            // The camera sends H.264. Say so up front.
            let h264 = RTCRtpReceiver.capabilities(forKind: kRTCMediaStreamTrackKindVideo).codecs.filter {
                $0.name == "H264"
                    && $0.parameters["packetization-mode"] == "1"
                    && ($0.parameters["profile-level-id"] ?? "").hasPrefix("42")
            }
            if !h264.isEmpty { try? transceiver.setCodecPreferences(h264) }
        }

        let offerConstraints = RTCMediaConstraints(
            mandatoryConstraints: ["OfferToReceiveVideo": "true", "OfferToReceiveAudio": "true"],
            optionalConstraints: nil
        )
        let offer = try await pc.offer(for: offerConstraints)
        try await pc.setLocalDescription(offer)
        await waitForGathering(pc)
        return (pc, pc.localDescription?.sdp ?? offer.sdp)
    }

    /// The offer has to carry its ICE candidates, so wait (briefly) until gathering is done.
    private func waitForGathering(_ pc: RTCPeerConnection) async {
        if pc.iceGatheringState == .complete { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            gathering = continuation
            Task {
                try? await Task.sleep(for: .seconds(4))
                finishGathering()
            }
        }
    }

    private func finishGathering() {
        gathering?.resume()
        gathering = nil
    }

    private func startExtending() {
        extendTask?.cancel()
        extendTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self, let id = self.streamID else { return }
                do {
                    let reply = try await self.foyer.joinStream(command: "extend", deviceID: self.camera.streamingID, streamID: id)
                    if reply.extensionStatus != 1 {
                        self.fail("The live view ended.")
                        return
                    }
                } catch {
                    self.fail(error.localizedDescription)
                    return
                }
            }
        }
    }

    // MARK: RTCPeerConnectionDelegate

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {
        if newState == .complete {
            Task { @MainActor in self.finishGathering() }
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        Task { @MainActor in
            switch newState {
            case .connected, .completed:
                if self.state == .connecting { self.state = .live }
            case .failed:
                self.fail("The connection to the camera failed.")
            case .disconnected, .closed:
                if self.state == .live { self.fail("The connection to the camera was lost.") }
            default:
                break
            }
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didStartReceivingOn transceiver: RTCRtpTransceiver) {
        if let track = transceiver.receiver.track as? RTCVideoTrack {
            Task { @MainActor in self.videoTrack = track }
        }
    }
}

/// Draws a WebRTC video track.
struct LiveVideoView: UIViewRepresentable {
    let track: RTCVideoTrack?

    final class Coordinator {
        var attached: RTCVideoTrack?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> RTCMTLVideoView {
        let view = RTCMTLVideoView()
        view.videoContentMode = .scaleAspectFit
        return view
    }

    func updateUIView(_ view: RTCMTLVideoView, context: Context) {
        guard context.coordinator.attached !== track else { return }
        context.coordinator.attached?.remove(view)
        track?.add(view)
        context.coordinator.attached = track
    }

    static func dismantleUIView(_ view: RTCMTLVideoView, coordinator: Coordinator) {
        coordinator.attached?.remove(view)
    }
}

#endif
