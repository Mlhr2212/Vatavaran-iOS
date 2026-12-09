// Models/AuthSession.swift
// A signed-in Supabase user: tokens, expiry, and identity. Persisted in the
// Keychain by ContentView. Also parses vatavaran://auth-callback redirect URLs
// (email confirmation and password recovery) — tokens live in the URL fragment.

import Foundation

nonisolated struct AuthSession: Codable, Equatable, Identifiable {
    var id: String { userID + accessToken }

    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: String
    var email: String?

    /// True when the access token is about to expire and should be refreshed.
    var isExpiringSoon: Bool {
        expiresAt < Date().addingTimeInterval(60)
    }
}

/// The shape Supabase returns from token endpoints and sign-up:
/// `access_token`, `refresh_token`, `expires_in`, optional `expires_at`,
/// and a `user` object with `id` and `email`.
nonisolated struct AuthTokenResponse: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let expiresAtUnix: TimeInterval?
    let user: AuthUser?

    struct AuthUser: Decodable {
        let id: String?
        let email: String?
    }

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case expiresAtUnix = "expires_at"
        case user
    }

    /// Builds a session. Prefers `expires_at` when the server sends it,
    /// otherwise now + `expires_in`.
    var session: AuthSession? {
        guard let accessToken, let refreshToken else { return nil }
        let expiresAt = expiresAtUnix.map { Date(timeIntervalSince1970: $0) }
            ?? Date().addingTimeInterval(expiresIn ?? 3600)
        return AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt,
            userID: user?.id ?? "",
            email: user?.email
        )
    }
}

nonisolated extension AuthSession {
    /// What we pulled out of an auth callback URL.
    enum CallbackResult: Equatable {
        /// Tokens from the URL fragment. `type` is "recovery" for password reset.
        case session(AuthSession, type: String?)
        /// The URL carried an error_description instead of tokens.
        case error(String)
    }

    /// Parses a vatavaran://auth-callback URL. Tokens and errors arrive in the
    /// URL fragment (`#access_token=…`); query params are checked as a fallback.
    /// Returns nil for URLs that aren't ours. The fragment has no user object,
    /// so the returned session has an empty userID until AuthService fetches it.
    static func fromCallback(_ url: URL) -> CallbackResult? {
        guard url.scheme == "vatavaran" else { return nil }

        func params(from source: String?) -> [String: String] {
            guard let source else { return [:] }
            var values: [String: String] = [:]
            for pair in source.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let key = String(parts[0])
                // Auth URLs use '+' for spaces inside percent-encoded values.
                let raw = String(parts[1]).replacingOccurrences(of: "+", with: " ")
                values[key] = raw.removingPercentEncoding
            }
            return values
        }

        var merged = params(from: url.fragment)
        for (key, value) in params(from: url.query) where merged[key] == nil {
            merged[key] = value
        }

        if let access = merged["access_token"], let refresh = merged["refresh_token"] {
            let expires = TimeInterval(merged["expires_in"] ?? "") ?? 3600
            let session = AuthSession(
                accessToken: access,
                refreshToken: refresh,
                expiresAt: Date().addingTimeInterval(expires),
                userID: "",
                email: nil
            )
            return .session(session, type: merged["type"])
        }
        if let description = merged["error_description"] ?? merged["error"] {
            return .error(description)
        }
        return nil
    }
}
