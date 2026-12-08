// Services/Secrets.swift
// Reads API keys from Secrets.plist, which is bundled with the app but kept out of git.
//
// Setup: copy Secrets.example.plist to Secrets.plist (same folder) and fill in the
// values. If the file or a key is missing (or still holds the example placeholder),
// the matching accessor returns nil and the service that needs it shows a friendly
// error instead of crashing. No secret is ever hard-coded in Swift.

import Foundation

nonisolated enum Secrets {
    /// The 511 SF Bay Open Data API token, or nil when it isn't configured.
    static var api511Key: String? { value(for: "API_511_KEY") }

    /// The Supabase project host, e.g. "abc123.supabase.co" (used in a later step).
    static var supabaseHost: String? { value(for: "SUPABASE_HOST") }

    /// The Supabase anon (public) key (used in a later step).
    static var supabaseAnonKey: String? { value(for: "SUPABASE_ANON_KEY") }

    // MARK: Lookup

    /// Reads one string value, ignoring blanks and the "paste-…"/"your-…" placeholders
    /// shipped in the example file so an unfilled template counts as "not set".
    private static func value(for key: String) -> String? {
        guard let raw = dictionary?[key] as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("paste-"),
              !trimmed.hasPrefix("your-") else {
            return nil
        }
        return trimmed
    }

    /// The parsed Secrets.plist, loaded once. nil if the file isn't in the bundle.
    private static let dictionary: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dict = plist as? [String: Any] else {
            return nil
        }
        return dict
    }()
}
