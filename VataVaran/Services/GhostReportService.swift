// Services/GhostReportService.swift
// Community ghost-bus reports: riders flag buses that were scheduled but never
// showed. Reads/writes go through Supabase PostgREST with the user's session;
// the 3-hour route counts come from an RPC that anonymous callers can also use.

import Foundation

nonisolated enum GhostReportService {

    /// Inserts one report. Requires a signed-in session (RLS own-rows policy).
    static func submit(
        _ draft: GhostReportDraft,
        session: AuthSession,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        do {
            let request = try SupabaseService.request(
                "/rest/v1/ghost_reports",
                method: "POST",
                body: SupabaseService.jsonBody(draft),
                accessToken: session.accessToken,
                headers: ["Prefer": "return=minimal"]
            )
            HTTP.send(request) { result in
                completion(result.map { _ in () })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }

    /// The signed-in user's most recent reports (RLS already limits to their own).
    static func fetchMine(
        session: AuthSession,
        completion: @escaping @MainActor (Result<[GhostReport], Error>) -> Void
    ) {
        do {
            let request = try SupabaseService.request(
                "/rest/v1/ghost_reports",
                query: [
                    URLQueryItem(name: "select", value: "*"),
                    URLQueryItem(name: "order", value: "created_at.desc"),
                    URLQueryItem(name: "limit", value: "20")
                ],
                accessToken: session.accessToken
            )
            HTTP.send(request) { result in
                completion(result.flatMap { decode($0) })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }

    /// Reports per route over the last three hours, as [route: count].
    /// Callable anonymously. Failures should be treated as "no data".
    static func counts(
        completion: @escaping @MainActor (Result<[String: Int], Error>) -> Void
    ) {
        struct CountRow: Decodable {
            let route: String
            let reports: Int
        }
        do {
            let request = try SupabaseService.request(
                "/rest/v1/rpc/ghost_report_counts",
                method: "POST",
                body: SupabaseService.jsonBody([String: Any]())
            )
            HTTP.send(request) { result in
                completion(result.flatMap { data in
                    guard let rows = try? JSONDecoder().decode([CountRow].self, from: data) else {
                        return .failure(APIError.decoding)
                    }
                    var counts: [String: Int] = [:]
                    for row in rows { counts[row.route] = row.reports }
                    return .success(counts)
                })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }

    private static func decode(_ data: Data) -> Result<[GhostReport], Error> {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date: \(text)")
        }
        guard let rows = try? decoder.decode([GhostReport].self, from: data) else {
            return .failure(APIError.decoding)
        }
        return .success(rows)
    }
}
