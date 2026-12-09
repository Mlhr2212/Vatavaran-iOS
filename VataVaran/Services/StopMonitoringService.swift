// Services/StopMonitoringService.swift
// Live arrivals with ghost-bus detection, from 511's SIRI StopMonitoring API.
// Covers every SF Muni stop plus Caltrain and Golden Gate Transit stops in SF.
//
// Endpoint:  https://api.511.org/transit/stopmonitoring?api_key=KEY&agency=AGENCY&stopCode=CODE&format=json
// Key:       Secrets.api511Key (free token from https://511.org/open-data/token).
//            Missing key -> APIError.missingKey, shown as a friendly message.
// Limits:    the free token allows roughly 60 requests/hour, so results are cached
//            in memory for 45s and we query at most 5 nearby stops per refresh.
// Quirks:    511 responses start with a UTF-8 BOM that breaks JSON parsing (stripped
//            below), and StopMonitoringDelivery can be a single object or an array.
//
// Ghost logic is ported verbatim from the web app (lib/api/stopMonitoring.ts):
// a bus is a "ghost" if it has gone silent (no heartbeat for 5+ min) or is overdue
// (predicted arrival was 5+ min ago and it still hasn't come).

import Foundation

enum StopMonitoringService {
    private static let base = "https://api.511.org/transit/stopmonitoring"
    private static let ghostWindow: TimeInterval = 5 * 60
    private static let delayThreshold: TimeInterval = 180   // 3 min late counts as "delayed"
    private static let maxArrivals = 10
    private static let cacheTTL: TimeInterval = 45

    // MARK: Public

    /// Which stops to query for a point. With no agency filter we keep the mix
    /// useful: up to 3 nearest Muni stops plus the nearest Caltrain and Golden
    /// Gate stop when one is in range (≤5 requests total). A specific agency
    /// widens the search to 2.5× its radius and takes the 4 nearest of its stops.
    static func stopsToQuery(
        latitude: Double,
        longitude: Double,
        filter: TransitAgency?,
        stops: [MuniStop] = MuniStops.all
    ) -> [MuniStop] {
        if let filter {
            if filter == .muni {
                return pickMuni(latitude: latitude, longitude: longitude,
                                radius: filter.searchRadius * 2.5, limit: 4, stops: stops)
            }
            return Array(
                MuniStops.within(latitude: latitude, longitude: longitude,
                                 radiusMeters: filter.searchRadius * 2.5,
                                 stops: stops, agency: filter)
                    .prefix(4)
            )
        }
        var picked: [MuniStop] = []
        picked += pickMuni(latitude: latitude, longitude: longitude,
                           radius: TransitAgency.muni.searchRadius, limit: 3, stops: stops)
        picked += MuniStops.within(latitude: latitude, longitude: longitude,
                                   radiusMeters: TransitAgency.caltrain.searchRadius,
                                   stops: stops, agency: .caltrain).prefix(1)
        picked += MuniStops.within(latitude: latitude, longitude: longitude,
                                   radiusMeters: TransitAgency.goldenGate.searchRadius,
                                   stops: stops, agency: .goldenGate).prefix(1)
        return picked
    }

    /// Muni stops near a point, biased for route diversity: the nearest
    /// well-known busy stop (MuniStops.busy, within 1200 m and present in
    /// `stops`) anchors the list, then the nearest stops fill the rest while
    /// preferring stops on different primary streets (the part of the name
    /// before "&"). Without that, three stops on the same street — e.g. all
    /// route 12 on Folsom — would crowd out every other line.
    private static func pickMuni(
        latitude: Double,
        longitude: Double,
        radius: Double,
        limit: Int,
        stops: [MuniStop]
    ) -> [MuniStop] {
        var picked: [MuniStop] = []

        if let busy = MuniStops.within(latitude: latitude, longitude: longitude,
                                       radiusMeters: 1200, stops: MuniStops.busy, agency: .muni)
            .compactMap({ b in stops.first { $0.id == b.id && $0.agency == b.agency } })
            .first {
            picked.append(busy)
        }

        let nearby = MuniStops.within(latitude: latitude, longitude: longitude,
                                      radiusMeters: radius, stops: stops, agency: .muni)
        var streets = Set(picked.map { primaryStreet($0) })
        for stop in nearby where picked.count < limit {
            guard !picked.contains(stop), !streets.contains(primaryStreet(stop)) else { continue }
            picked.append(stop)
            streets.insert(primaryStreet(stop))
        }
        // Still short? Fill with the nearest remaining stops, streets be damned.
        for stop in nearby where picked.count < limit {
            guard !picked.contains(stop) else { continue }
            picked.append(stop)
        }
        return picked
    }

    /// The street a stop sits on: the part of its name before " & ".
    private static func primaryStreet(_ stop: MuniStop) -> String {
        (stop.name.components(separatedBy: "&").first ?? stop.name)
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
    }

    /// Fetches nearby arrivals for a point. An empty result means "no stops
    /// nearby", which the screen shows as an empty state without needing a key.
    static func fetch(
        latitude: Double,
        longitude: Double,
        filter: TransitAgency? = nil,
        completion: @escaping @MainActor (Result<[TransitArrival], Error>) -> Void
    ) {
        if let cached = cached(latitude, longitude, filter) {
            completion(.success(cached))
            return
        }
        let stops = stopsToQuery(latitude: latitude, longitude: longitude, filter: filter)
        guard !stops.isEmpty else {
            completion(.success([]))
            return
        }
        guard let key = Secrets.api511Key else {
            completion(.failure(APIError.missingKey))
            return
        }

        // Fire one request per nearby stop and combine them once all have answered.
        // Every completion runs on the main actor, so these shared values are safe.
        var collected: [TransitArrival] = []
        var firstError: Error?
        var remaining = stops.count

        for stop in stops {
            fetchOneStop(key: key, stop: stop) { result in
                switch result {
                case .success(let arrivals):
                    collected.append(contentsOf: arrivals)
                case .failure(let error):
                    if firstError == nil { firstError = error }
                }

                remaining -= 1
                guard remaining == 0 else { return }

                if collected.isEmpty, let error = firstError {
                    completion(.failure(error))
                } else {
                    let finished = finalize(collected)
                    store(finished, latitude, longitude, filter)
                    completion(.success(finished))
                }
            }
        }
    }

    static func fetch(
        stop: MuniStop,
        completion: @escaping @MainActor (Result<[TransitArrival], Error>) -> Void
    ) {
        if let entry = stopCache["\(stop.agency)-\(stop.id)"], Date().timeIntervalSince(entry.at) < cacheTTL {
            completion(.success(entry.arrivals))
            return
        }
        guard let key = Secrets.api511Key else {
            completion(.failure(APIError.missingKey))
            return
        }
        fetchOneStop(key: key, stop: stop, completion: completion)
    }

    static func decodeArrivals(_ data: Data, stop: MuniStop, now: Date = Date()) throws -> [TransitArrival] {
        arrivals(from: try decode(data), stop: stop, now: now).sorted {
            ($0.predictedMinutes ?? Int.max) < ($1.predictedMinutes ?? Int.max)
        }
    }

    // MARK: One stop

    private static func fetchOneStop(
        key: String,
        stop: MuniStop,
        completion: @escaping @MainActor (Result<[TransitArrival], Error>) -> Void
    ) {
        if let entry = stopCache["\(stop.agency)-\(stop.id)"], Date().timeIntervalSince(entry.at) < cacheTTL {
            completion(.success(entry.arrivals))
            return
        }
        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: key),
            URLQueryItem(name: "agency", value: stop.agency),
            URLQueryItem(name: "stopCode", value: stop.id),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url else {
            completion(.failure(APIError.badURL))
            return
        }

        HTTP.get(url) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let data):
                do {
                    let board = try decodeArrivals(data, stop: stop)
                    stopCache["\(stop.agency)-\(stop.id)"] = CacheEntry(arrivals: board, at: Date())
                    completion(.success(board))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }

    /// Strips the UTF-8 BOM 511 sends, then decodes the SIRI payload.
    private static func decode(_ data: Data) throws -> SiriResponse {
        var clean = data
        if clean.starts(with: [0xEF, 0xBB, 0xBF]) {
            clean.removeFirst(3)
        }
        return try JSONDecoder().decode(SiriResponse.self, from: clean)
    }

    // MARK: Mapping (ghost logic)

    private static func arrivals(from response: SiriResponse, stop: MuniStop, now: Date) -> [TransitArrival] {
        var result: [TransitArrival] = []

        for (index, visit) in response.visits.enumerated() {
            guard let journey = visit.journey, let call = journey.monitoredCall else { continue }

            let recorded = parseIso(visit.recordedAtTime)
            let expected = parseIso(call.expectedArrivalTime ?? call.expectedDepartureTime)
            let aimed = parseIso(call.aimedArrivalTime ?? call.aimedDepartureTime)

            let predictedMinutes = expected.map { minutesFromNow($0, now) }
            let scheduledMinutes = aimed.map { minutesFromNow($0, now) } ?? (predictedMinutes ?? 0)

            var delaySeconds = 0.0
            if let expected, let aimed {
                delaySeconds = expected.timeIntervalSince(aimed)
            }

            // Silent: the vehicle hasn't reported in 5+ minutes.
            // Overdue: the predicted arrival was 5+ minutes ago and it still hasn't come.
            let silent = recorded.map { now.timeIntervalSince($0) > ghostWindow } ?? false
            let overdue = expected.map { now.timeIntervalSince($0) > ghostWindow } ?? false
            let status: GhostStatus = (silent || overdue)
                ? .ghost
                : (delaySeconds > delayThreshold ? .delayed : .onTime)

            let line = journey.lineRef ?? "?"
            let idStamp = expected.map { String($0.timeIntervalSince1970) } ?? UUID().uuidString

            result.append(
                TransitArrival(
                    id: "\(stop.agency)-\(line)-\(stop.id)-\(idStamp)-\(index)",
                    routeShortName: line,
                    routeLongName: journey.publishedLineName ?? line,
                    destination: journey.destinationName ?? "—",
                    stopName: call.stopPointName ?? stop.name,
                    stopCode: stop.id,
                    agency: stop.agency,
                    scheduledMinutes: scheduledMinutes,
                    predictedMinutes: predictedMinutes,
                    ghostStatus: status,
                    ghostReports: 0
                )
            )
        }

        return result
    }

    /// Whole minutes between now and a future date, never negative.
    private static func minutesFromNow(_ date: Date, _ now: Date) -> Int {
        max(0, Int((date.timeIntervalSince(now) / 60).rounded()))
    }

    /// Drops duplicate route/time pairs (same bus seen at two nearby stops), sorts by
    /// soonest, and keeps the top few.
    private static func finalize(_ arrivals: [TransitArrival]) -> [TransitArrival] {
        var seen = Set<String>()
        let deduped = arrivals.filter { arrival in
            let key = "\(arrival.agency)-\(arrival.routeShortName)-\(arrival.predictedMinutes ?? -1)"
            return seen.insert(key).inserted
        }
        return deduped
            .sorted { ($0.predictedMinutes ?? 99) < ($1.predictedMinutes ?? 99) }
            .prefix(maxArrivals)
            .map { $0 }
    }

    // MARK: Dates

    private static let isoWithFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static func parseIso(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        return isoWithFractional.date(from: string) ?? isoPlain.date(from: string)
    }

    // MARK: Cache

    private struct CacheEntry {
        let arrivals: [TransitArrival]
        let at: Date
    }
    private static var cache: [String: CacheEntry] = [:]
    private static var stopCache: [String: CacheEntry] = [:]

    private static func cacheKey(_ lat: Double, _ lng: Double, _ filter: TransitAgency?) -> String {
        String(format: "%.3f,%.3f,%@", lat, lng, filter?.rawValue ?? "all")
    }
    private static func cached(_ lat: Double, _ lng: Double, _ filter: TransitAgency?) -> [TransitArrival]? {
        guard let entry = cache[cacheKey(lat, lng, filter)],
              Date().timeIntervalSince(entry.at) < cacheTTL else { return nil }
        return entry.arrivals
    }
    private static func store(_ arrivals: [TransitArrival], _ lat: Double, _ lng: Double, _ filter: TransitAgency?) {
        cache[cacheKey(lat, lng, filter)] = CacheEntry(arrivals: arrivals, at: Date())
    }
}

// MARK: - SIRI response (only the fields we use)

/// 511's SIRI StopMonitoring JSON. We keep this private to the service and map it
/// straight into [TransitArrival]. StopMonitoringDelivery arrives as an object from
/// 511 but the SIRI spec allows an array, so the init accepts both.
private struct SiriResponse: Decodable {
    let visits: [StopVisit]

    enum RootKeys: String, CodingKey { case serviceDelivery = "ServiceDelivery" }
    enum DeliveryKeys: String, CodingKey { case stopMonitoringDelivery = "StopMonitoringDelivery" }

    init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: RootKeys.self)
        guard let service = try? root.nestedContainer(keyedBy: DeliveryKeys.self, forKey: .serviceDelivery) else {
            visits = []
            return
        }
        if let single = try? service.decode(Delivery.self, forKey: .stopMonitoringDelivery) {
            visits = single.monitoredStopVisit ?? []
        } else if let many = try? service.decode([Delivery].self, forKey: .stopMonitoringDelivery) {
            visits = many.flatMap { $0.monitoredStopVisit ?? [] }
        } else {
            visits = []
        }
    }

    struct Delivery: Decodable {
        let monitoredStopVisit: [StopVisit]?
        enum CodingKeys: String, CodingKey { case monitoredStopVisit = "MonitoredStopVisit" }
    }

    struct StopVisit: Decodable {
        let recordedAtTime: String?
        let journey: VehicleJourney?
        enum CodingKeys: String, CodingKey {
            case recordedAtTime = "RecordedAtTime"
            case journey = "MonitoredVehicleJourney"
        }
    }

    struct VehicleJourney: Decodable {
        let lineRef: String?
        let publishedLineName: String?
        let destinationName: String?
        let monitoredCall: MonitoredCall?
        enum CodingKeys: String, CodingKey {
            case lineRef = "LineRef"
            case publishedLineName = "PublishedLineName"
            case destinationName = "DestinationName"
            case monitoredCall = "MonitoredCall"
        }
    }

    struct MonitoredCall: Decodable {
        let stopPointName: String?
        let aimedArrivalTime: String?
        let expectedArrivalTime: String?
        let aimedDepartureTime: String?
        let expectedDepartureTime: String?
        enum CodingKeys: String, CodingKey {
            case stopPointName = "StopPointName"
            case aimedArrivalTime = "AimedArrivalTime"
            case expectedArrivalTime = "ExpectedArrivalTime"
            case aimedDepartureTime = "AimedDepartureTime"
            case expectedDepartureTime = "ExpectedDepartureTime"
        }
    }
}
