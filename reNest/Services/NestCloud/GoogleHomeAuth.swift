//
//  GoogleHomeAuth.swift
//  reNest
//
//  Turns the refresh token printed by the Nest Accfactory sign-in helper into short-lived
//  access tokens for Google Home's "Foyer" service, the same exchange homebridge-nest-accfactory
//  performs (Apache License 2.0, Mark Hulskamp).
//
//  The refresh token is as powerful as a password for your Google Home data. It lives in the
//  Keychain, is only ever sent to Google, and is never logged.
//

import Foundation

nonisolated struct GoogleHomeCredentials: Sendable, Equatable {
    var refreshToken: String
    var deviceID: String
}

nonisolated actor GoogleHomeAuth {
    // Client identity used by Google Home's own sign-in, as carried by accfactory.
    private static let clientID = "498579633514-hhlrn8mcjv1427j0s19dgfoe5cqaba4l.apps.googleusercontent.com"
    private static let userAgent = "com.google.Chromecast/3.11 iSL/3.4 iPhone/17.5 hw/iPhone15_2 (gzip)"

    private let credentials: GoogleHomeCredentials
    private var token: String?
    private var expires = Date.distantPast

    init(credentials: GoogleHomeCredentials) {
        self.credentials = credentials
    }

    /// A valid access token, fetching a new one when the old one is about to lapse.
    func accessToken(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let token, expires.timeIntervalSinceNow > 60 { return token }

        guard let url = URL(string: "https://oauthaccountmanager.googleapis.com/v1/issuetoken") else {
            throw ConnectorError.badAddress
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credentials.refreshToken)", forHTTPHeaderField: "Authorization")
        request.setValue(Self.clientID, forHTTPHeaderField: "x-oauth-client-id")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "app_id", value: "com.google.Chromecast"),
            URLQueryItem(name: "client_id", value: Self.clientID),
            URLQueryItem(name: "device_id", value: credentials.deviceID),
            URLQueryItem(name: "hl", value: "en-US"),
            URLQueryItem(name: "lib_ver", value: "3.4"),
            URLQueryItem(name: "passcode_present", value: "YES"),
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "scope", value: [
                "https://www.googleapis.com/auth/userinfo.profile",
                "https://www.googleapis.com/auth/userinfo.email",
                "https://www.googleapis.com/auth/homegraph",
                "https://www.googleapis.com/auth/nest-account",
            ].joined(separator: " ")),
        ]
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)

        let (data, response) = try await HTTP.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403 {
                throw ConnectorError.rejected("Google didn't accept the refresh token. Run the sign-in helper again to get a new one.")
            }
            throw ConnectorError.rejected("Google answered with status \(response.statusCode).")
        }

        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ConnectorError.unexpected("Google's token reply wasn't JSON.")
        }
        if let error = object["error"] {
            throw ConnectorError.rejected("Google refused the token request (\(error)). The refresh token may have expired.")
        }
        let value = ["token", "accessToken", "access_token"]
            .compactMap { object[$0] as? String }
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let value else { throw ConnectorError.unexpected("Google's reply had no access token.") }

        let lifetime = (object["expiresIn"] as? Double) ?? (object["expires_in"] as? Double)
            ?? Double((object["expiresIn"] as? String) ?? (object["expires_in"] as? String) ?? "") ?? 3600
        token = value.trimmingCharacters(in: .whitespaces)
        expires = Date().addingTimeInterval(max(120, lifetime - 300))
        return token ?? value
    }
}
