// Services/TransitAlertService.swift
// 511 service alerts for SF Muni, Caltrain and Golden Gate Transit.
//
// Endpoint: https://api.511.org/transit/servicealerts?api_key=KEY&agency=AGENCY&format=json
// Shape:    GTFS-Realtime as JSON — Entities[].Alert with ActivePeriods,
//           HeaderText/DescriptionText.Translations[], SeverityLevel and Effect.
// Quirks:   needs `Accept: application/json` (else HTTP 406) and the body starts
//           with a UTF-8 BOM. Results are cached for 5 minutes per agency.

import Foundation

nonisolated enum TransitAlertService {
    private static let base = "https://api.511.org/transit/servicealerts"
    private static let cacheTTL: TimeInterval = 300

    /// Alerts for one 511 agency ("SF", "CT", "GG"). Missing key -> APIError.missingKey.
    static func fetch(
        agency: String,
        completion: @escaping @MainActor (Result<[TransitAlert], Error>) -> Void
    ) {
        if let entry = cache[agency], Date().timeIntervalSince(entry.at) < cacheTTL {
            Task { @MainActor in completion(.success(entry.alerts)) }
            return
        }
        guard let key = Secrets.api511Key else {
            Task { @MainActor in completion(.failure(APIError.missingKey)) }
            return
        }
        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: key),
            URLQueryItem(name: "agency", value: agency),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url else {
            Task { @MainActor in completion(.failure(APIError.badURL)) }
            return
        }
        HTTP.get(url, headers: ["Accept": "application/json"]) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let data):
                do {
                    let alerts = try decodeAlerts(data, agency: agency, now: Date())
                    cache[agency] = CacheEntry(alerts: alerts, at: Date())
                    completion(.success(alerts))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }

    /// Maps a 511 agency code to its display name for the alert's source label.
    static func sourceName(for agency: String) -> String {
        TransitAgency(rawValue: agency)?.displayName ?? agency
    }

    /// Decodes one agency's GTFS-Realtime alert feed into [TransitAlert].
    /// Skips alerts whose every active period is entirely before or after `now`
    /// (no periods at all counts as active) and dedupes repeated ids.
    static func decodeAlerts(_ data: Data, agency: String, now: Date) throws -> [TransitAlert] {
        var clean = data
        if clean.starts(with: [0xEF, 0xBB, 0xBF]) {
            clean.removeFirst(3)
        }
        let feed = try JSONDecoder().decode(AlertFeed.self, from: clean)
        let source = sourceName(for: agency)
        var seen = Set<String>()
        var alerts: [TransitAlert] = []

        for entity in feed.entities ?? [] {
            guard let alert = entity.alert, let id = entity.id, seen.insert(id).inserted else { continue }
            let periods = alert.activePeriods ?? []
            let active = periods.isEmpty || periods.contains { period in
                let startsOK = (period.start.map { $0 <= now.timeIntervalSince1970 }) ?? true
                let endsOK = (period.end.map { $0 >= now.timeIntervalSince1970 }) ?? true
                return startsOK && endsOK
            }
            guard active else { continue }

            let title = collapse(text(from: alert.headerText)) ?? "Service alert"
            let message = collapse(text(from: alert.descriptionText)) ?? title
            alerts.append(
                TransitAlert(
                    id: "\(agency)-\(id)",
                    source: source,
                    title: title,
                    message: message,
                    isSevere: isSevere(alert)
                )
            )
        }
        return alerts
    }

    // MARK: Helpers

    /// The English translation when there is one, otherwise the first.
    private static func text(from translated: AlertFeed.TranslatedString?) -> String? {
        guard let translations = translated?.translations, !translations.isEmpty else { return nil }
        return translations.first { $0.language == "en" }?.text ?? translations.first?.text
    }

    /// Trims and collapses runs of whitespace/newlines into single spaces.
    private static func collapse(_ text: String?) -> String? {
        guard let text else { return nil }
        let collapsed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return collapsed.isEmpty ? nil : collapsed
    }

    /// GTFS SeverityLevel enum: SEVERE=4. Effect enum: NO_SERVICE=1.
    private static func isSevere(_ alert: AlertFeed.Alert) -> Bool {
        let severity = alert.severity?.value.uppercased() ?? ""
        let effect = alert.effect?.value.uppercased() ?? ""
        return severity == "SEVERE" || severity == "4" || effect == "NO_SERVICE" || effect == "1"
    }

    private struct CacheEntry {
        let alerts: [TransitAlert]
        let at: Date
    }
    private static var cache: [String: CacheEntry] = [:]
}

// MARK: - GTFS-Realtime alert feed (only the fields we use)

private nonisolated struct AlertFeed: Decodable {
    let entities: [Entity]?

    enum CodingKeys: String, CodingKey {
        case entities = "Entities"
        case entity = "Entity"
    }

    init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        entities = (try? root.decode([Entity].self, forKey: .entities))
            ?? (try? root.decode([Entity].self, forKey: .entity))
    }

    struct Entity: Decodable {
        let id: String?
        let alert: Alert?
        enum CodingKeys: String, CodingKey {
            case id = "Id", alert = "Alert"
        }
    }

    struct Alert: Decodable {
        let activePeriods: [Period]?
        let headerText: TranslatedString?
        let descriptionText: TranslatedString?
        let severity: EnumValue?
        let effect: EnumValue?

        enum CodingKeys: String, CodingKey {
            case activePeriods = "ActivePeriods"
            case headerText = "HeaderText"
            case descriptionText = "DescriptionText"
            case severity = "SeverityLevel"
            case effect = "Effect"
        }
    }

    struct Period: Decodable {
        let start: TimeInterval?
        let end: TimeInterval?
        enum CodingKeys: String, CodingKey {
            case start = "Start", end = "End"
        }
    }

    struct TranslatedString: Decodable {
        let translations: [Translation]?
        enum CodingKeys: String, CodingKey {
            case translations = "Translations"
        }
    }

    struct Translation: Decodable {
        let text: String?
        let language: String?
        enum CodingKeys: String, CodingKey {
            case text = "Text", language = "Language"
        }
    }

    /// GTFS enums arrive either as a name string ("NO_SERVICE") or a number.
    struct EnumValue: Decodable {
        let value: String
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                value = text
            } else if let number = try? container.decode(Int.self) {
                value = String(number)
            } else {
                value = ""
            }
        }
    }
}
