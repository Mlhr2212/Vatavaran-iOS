// Models/GhostReport.swift
// A rider's report that a scheduled bus never showed. Stored in Supabase table
// public.ghost_reports; RLS limits reads/writes/deletes to the owner's rows.

import Foundation

/// One row in public.ghost_reports.
nonisolated struct GhostReport: Decodable, Identifiable {
    let id: UUID
    let route: String
    let stopId: String?
    let stopName: String?
    let waitMinutes: Int
    let note: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, route, note
        case stopId = "stop_id"
        case stopName = "stop_name"
        case waitMinutes = "wait_minutes"
        case createdAt = "created_at"
    }
}

/// What the report sheet sends to Supabase. `note` is trimmed, capped at 280
/// characters, and omitted entirely when the field is left blank.
nonisolated struct GhostReportDraft: Encodable {
    var agency = "SF"
    var route: String
    var stopId: String?
    var stopName: String?
    var waitMinutes: Int
    var note: String?

    init(agency: String = "SF", route: String, stopId: String?, stopName: String?, waitMinutes: Int, note: String?) {
        self.agency = agency
        self.route = route.trimmingCharacters(in: .whitespacesAndNewlines)
        self.stopId = stopId
        self.stopName = stopName
        self.waitMinutes = min(max(waitMinutes, 1), 120)
        let trimmed = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = trimmed.isEmpty ? nil : String(trimmed.prefix(280))
    }

    enum CodingKeys: String, CodingKey {
        case agency, route, note
        case stopId = "stop_id"
        case stopName = "stop_name"
        case waitMinutes = "wait_minutes"
    }
}
