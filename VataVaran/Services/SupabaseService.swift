// Services/SupabaseService.swift
// Builds requests to our Supabase project (PostgREST tables/RPC and GoTrue auth).
// The anon key is publishable, so it goes in the `apikey` header only; the
// user's access token, when signed in, goes in `Authorization: Bearer`.

import Foundation

nonisolated enum SupabaseService {
    /// Where magic links and password-reset emails send the app back to.
    static let authRedirect = "vatavaran://auth-callback"

    /// True when both required Secrets.plist values are filled in.
    static var isConfigured: Bool {
        host != nil && Secrets.supabaseAnonKey != nil
    }

    /// The cleaned host from Secrets (strips a pasted scheme or trailing slash).
    private static var host: String? {
        var host = Secrets.supabaseHost?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = host, value.lowercased().hasPrefix("https://") {
            host = String(value.dropFirst("https://".count))
        } else if let value = host, value.lowercased().hasPrefix("http://") {
            host = String(value.dropFirst("http://".count))
        }
        while host?.hasSuffix("/") == true { host?.removeLast() }
        guard let value = host, !value.isEmpty else { return nil }
        return value
    }

    /// A JSON request to `https://<host><path>` with apikey, Accept/Content-Type,
    /// and `Authorization: Bearer` when a user session token is given.
    static func request(
        _ path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        body: Data? = nil,
        accessToken: String? = nil,
        headers: [String: String] = [:]
    ) throws -> URLRequest {
        guard let host, let anonKey = Secrets.supabaseAnonKey else {
            throw APIError.missingKey
        }
        guard var components = URLComponents(string: "https://\(host)\(path)") else {
            throw APIError.badURL
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }

    /// Encodes a small JSON body. Returns nil when encoding fails.
    static func jsonBody(_ dictionary: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: dictionary)
    }

    /// Encodes an Encodable value with snake_case-friendly default keys.
    static func jsonBody<Body: Encodable>(_ body: Body) -> Data? {
        try? JSONEncoder().encode(body)
    }
}
