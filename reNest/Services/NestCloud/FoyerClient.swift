//
//  FoyerClient.swift
//  reNest
//
//  Talks to Google Home's "Foyer" gRPC service (googlehomefoyer-pa.googleapis.com) to find
//  your cameras and to set up live video. Mirrors what homebridge-nest-accfactory does
//  (Apache License 2.0, Mark Hulskamp); message layouts follow its foyer.proto.
//
//  These are Google's internal, undocumented endpoints. They can change without notice.
//
//  Unary gRPC over HTTP/2 needs nothing special from URLSession: a 5-byte length prefix in
//  front of each protobuf message, and the status in the response headers or trailers. URLSession
//  doesn't expose trailers, so success is judged by the reply message actually being there.
//

import Foundation

nonisolated struct NestCamera: Identifiable, Equatable, Sendable {
    /// Google's id for the camera (used for the view intent).
    let id: String
    var name: String
    /// The "DEVICE_..." id JoinStream needs.
    var streamingID: String
    var isDoorbell = false
}

nonisolated struct FoyerClient: Sendable {
    private static let host = "https://googlehomefoyer-pa.googleapis.com"
    private static let prefix = "google.internal.home.foyer.v1."
    private static let referer = "https://home.google.com"
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.2 Safari/605.1.15"
    private static let appVersion = "4.41.28.1"

    let auth: GoogleHomeAuth

    // MARK: Public calls

    /// Lists the cameras and doorbells on the account.
    func cameras() async throws -> [NestCamera] {
        var request = ProtoWriter()
        request.string(3, UUID().uuidString)    // requestId
        let reply = try await call("StructuresService", "GetHomeGraph", request.data)
        let graph = ProtoReader(data: reply)

        // Cameras can sit directly in a home, inside a room, or unassigned.
        var devices: [ProtoReader] = []
        for home in graph.all(2).compactMap(\.reader) {
            devices += home.all(7).compactMap(\.reader)
            for room in home.all(6).compactMap(\.reader) {
                devices += room.all(5).compactMap(\.reader)
            }
        }
        devices += graph.all(3).compactMap(\.reader)

        var seen = Set<String>()
        var found: [NestCamera] = []
        for device in devices {
            guard let camera = Self.camera(from: device), seen.insert(camera.id).inserted else { continue }
            found.append(camera)
        }
        return found.sorted { $0.name < $1.name }
    }

    /// Wakes the camera so it is ready for a stream.
    func sendViewIntent(googleDeviceID: String) async throws {
        var request = ProtoWriter()
        request.message(1) { intent in
            intent.message(1) { $0.string(1, googleDeviceID) }   // StringValue
            intent.varint(2, 1)                                  // VIEW_INTENT_START
        }
        _ = try await call("CameraService", "SendCameraViewIntent", request.data, allowEmptyReply: true)
    }

    struct JoinReply {
        var sdp: String
        var responseType: String
        var streamID: String
        var extensionStatus: Int
        var joinStatus: Int
    }

    func joinStream(
        command: String,
        deviceID: String,
        streamID: String = "",
        sdp: String = "",
        endReason: UInt64 = 0
    ) async throws -> JoinReply {
        var request = ProtoWriter()
        request.string(1, sdp)
        request.string(2, deviceID)
        request.string(3, command)
        request.string(4, streamID)
        request.bool(5, false)                           // local
        request.varint(6, command == "offer" ? 1 : 0)   // STREAM_CONTEXT_DEFAULT
        request.varint(7, endReason)
        request.varint(8, command == "offer" ? 2 : 0)   // VIDEO_RESOLUTION_FULL_HIGH
        let reply = try await call("CameraService", "JoinStream", request.data, allowEmptyReply: command == "end")

        let reader = ProtoReader(data: reply)
        return JoinReply(
            sdp: reader.first(1)?.string ?? "",
            responseType: reader.first(2)?.string ?? "",
            streamID: reader.first(3)?.string ?? "",
            extensionStatus: reader.first(5)?.int ?? 0,
            joinStatus: reader.first(8)?.int ?? 0
        )
    }

    // MARK: Parsing

    private static func camera(from device: ProtoReader) -> NestCamera? {
        // Only cameras and doorbells.
        let deviceType = device.first(6)?.string
        if let type = deviceType,
           !["action.devices.types.CAMERA", "action.devices.types.DOORBELL"].contains(type) {
            return nil
        }

        let idMessage = device.first(1)?.reader
        guard let googleUUID = idMessage?.first(1)?.string, !googleUUID.isEmpty else { return nil }

        // Third-party ids: the primary one and any extras. JoinStream wants the "PHX" id.
        var aliases: [(type: String, id: String)] = []
        if let primary = idMessage?.first(2)?.reader {
            aliases.append((primary.first(1)?.string ?? "", primary.first(2)?.string ?? ""))
        }
        if let others = device.first(39)?.reader {
            for alias in others.all(1).compactMap(\.reader) {
                aliases.append((alias.first(1)?.string ?? "", alias.first(2)?.string ?? ""))
            }
        }

        var streamingID: String?
        for alias in aliases where alias.id.hasPrefix("DEVICE_") && alias.id.count > 7 {
            if alias.type == "PHX" || streamingID == nil { streamingID = alias.id }
        }
        guard let streamingID else { return nil }

        let names = device.first(18)?.reader
        let name = [device.first(4)?.string, names?.first(2)?.string, names?.first(1)?.string]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? "Camera"
        return NestCamera(id: googleUUID, name: name, streamingID: streamingID,
                          isDoorbell: deviceType == "action.devices.types.DOORBELL")
    }

    // MARK: gRPC

    private func environmentHeader() -> String {
        var env = ProtoWriter()
        env.varint(1, 1)                                       // platform
        env.message(2) { $0.string(2, Self.appVersion) }       // androidClientInfo.appReleaseVersion
        return env.data.base64EncodedString()
    }

    private func call(_ service: String, _ method: String, _ message: Data, allowEmptyReply: Bool = false, retrying: Bool = true) async throws -> Data {
        let token = try await auth.accessToken()
        guard let url = URL(string: "\(Self.host)/\(Self.prefix)\(service)/\(method)") else { throw ConnectorError.badAddress }

        var body = Data([0])
        var length = UInt32(message.count).bigEndian
        withUnsafeBytes(of: &length) { body.append(contentsOf: $0) }
        body.append(message)

        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/grpc", forHTTPHeaderField: "Content-Type")
        request.setValue("trailers", forHTTPHeaderField: "TE")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.referer, forHTTPHeaderField: "Referer")
        request.setValue(Self.referer, forHTTPHeaderField: "Origin")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "request-id")
        request.setValue(environmentHeader(), forHTTPHeaderField: "foyer-gha-environment")

        let (data, response) = try await HTTP.data(for: request)

        if response.statusCode == 401, retrying {
            _ = try await auth.accessToken(forceRefresh: true)
            return try await call(service, method, message, allowEmptyReply: allowEmptyReply, retrying: false)
        }
        guard response.statusCode == 200 else {
            throw ConnectorError.rejected("Google Home answered with status \(response.statusCode).")
        }
        // Errors that carry no message arrive as headers.
        if let status = response.value(forHTTPHeaderField: "grpc-status"), status != "0" {
            let detail = response.value(forHTTPHeaderField: "grpc-message") ?? "code \(status)"
            throw ConnectorError.rejected("Google Home refused the request (\(detail)).")
        }

        // Strip the 5-byte frame header from the first message.
        guard data.count >= 5 else {
            if allowEmptyReply { return Data() }
            throw ConnectorError.unexpected("Google Home sent an empty reply.")
        }
        let bytes = [UInt8](data)
        let size = Int(bytes[1]) << 24 | Int(bytes[2]) << 16 | Int(bytes[3]) << 8 | Int(bytes[4])
        guard bytes[0] == 0, 5 + size <= bytes.count else {
            throw ConnectorError.unexpected("Google Home sent a reply in a format reNest can't read.")
        }
        return Data(bytes[5..<5 + size])
    }
}
