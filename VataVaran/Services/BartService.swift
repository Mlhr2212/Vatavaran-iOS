// Services/BartService.swift
// BART departures for the nearest station, from BART's public ETD API.
//
// Endpoint: https://api.bart.gov/api/etd.aspx?cmd=etd&json=y&orig=STN&key=KEY
// Key:      BART's published demo key (no registration needed), so nothing is secret.
// Limits:   polite use only; results are cached in memory for 60s.
// Behavior: returns nil when there's no BART station near the place (common outside
//           the BART service area), which the UI treats as "hide the section".
//
// Parsing ported from the web app's bartService.ts. We read root.station[0].etd[]
// and ignore root.message (BART returns it as "" normally and as an object on error,
// which is awkward to decode); a missing station simply yields no departures.

import Foundation

enum BartService {
    static let demoKey = "MW9S-E7SL-26DU-VV8V"             // BART public demo key (verified working)
    private static let base = "https://api.bart.gov/api/etd.aspx"
    private static let cacheTTL: TimeInterval = 60

    static func fetch(
        latitude: Double,
        longitude: Double,
        completion: @escaping @MainActor (Result<BartDepartures?, Error>) -> Void
    ) {
        guard let station = BartStations.nearest(latitude: latitude, longitude: longitude) else {
            completion(.success(nil))     // no BART nearby; not an error
            return
        }
        if let cached = cached(station.abbr) {
            completion(.success(cached))
            return
        }

        var components = URLComponents(string: base)
        components?.queryItems = [
            URLQueryItem(name: "cmd", value: "etd"),
            URLQueryItem(name: "json", value: "y"),
            URLQueryItem(name: "orig", value: station.abbr),
            URLQueryItem(name: "key", value: demoKey)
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
                    let decoded = try JSONDecoder().decode(BartRaw.self, from: data)
                    let departures = departures(from: decoded, fallbackName: station.name, abbr: station.abbr)
                    store(departures, station.abbr)
                    completion(.success(departures))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }

    // MARK: Mapping

    private static func departures(from raw: BartRaw, fallbackName: String, abbr: String) -> BartDepartures {
        let station = raw.root.station?.first
        var arrivals: [BartArrival] = []

        for etd in station?.etd ?? [] {
            guard let estimates = etd.estimate, let first = estimates.first else { continue }
            arrivals.append(
                BartArrival(
                    id: "\(abbr)-\(etd.abbreviation)",
                    destination: etd.destination,
                    abbreviation: etd.abbreviation,
                    nextTrain: minutes(first.minutes),
                    following: estimates.dropFirst().prefix(2).map { minutes($0.minutes) },
                    hexColor: first.hexcolor,
                    platform: first.platform,
                    direction: first.direction,
                    delayed: first.delay != "0"
                )
            )
        }

        arrivals.sort { $0.nextTrain < $1.nextTrain }
        return BartDepartures(stationName: station?.name ?? fallbackName, arrivals: arrivals)
    }

    /// BART reports "Leaving" or a number of minutes as a string.
    private static func minutes(_ value: String) -> Int {
        value == "Leaving" ? 0 : (Int(value) ?? 0)
    }

    // MARK: Cache

    private struct CacheEntry {
        let departures: BartDepartures
        let at: Date
    }
    private static var cache: [String: CacheEntry] = [:]

    private static func cached(_ abbr: String) -> BartDepartures? {
        guard let entry = cache[abbr], Date().timeIntervalSince(entry.at) < cacheTTL else { return nil }
        return entry.departures
    }
    private static func store(_ departures: BartDepartures, _ abbr: String) {
        cache[abbr] = CacheEntry(departures: departures, at: Date())
    }
}

// MARK: - Raw BART ETD response (only the fields we use)

private struct BartRaw: Decodable {
    let root: Root

    struct Root: Decodable {
        let station: [Station]?
    }
    struct Station: Decodable {
        let name: String?
        let abbr: String?
        let etd: [Etd]?
    }
    struct Etd: Decodable {
        let destination: String
        let abbreviation: String
        let estimate: [Estimate]?
    }
    struct Estimate: Decodable {
        let minutes: String
        let platform: String
        let direction: String
        let color: String
        let hexcolor: String
        let delay: String
    }
}
