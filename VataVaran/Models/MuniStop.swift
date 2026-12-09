// Models/MuniStop.swift
// A transit stop we can monitor via 511 — now any SF-area stop, not just Muni.
// The full list (every SF Muni stop plus Caltrain and Golden Gate stops inside
// the city) ships as bundled TransitStops.json; the small inline list below is
// the fallback when the resource isn't in the bundle (e.g. the test harness).

import Foundation

struct MuniStop: Equatable {
    let id: String          // 511 stop id, used as the stopCode parameter
    let name: String
    let latitude: Double
    let longitude: Double
    var agency: String = "SF"   // 511 operator code: SF, CT or GG
}

enum MuniStops {
    /// Every stop we can monitor: the bundled TransitStops.json when it's in the
    /// app bundle, otherwise the inline SF Muni subset below.
    static let all: [MuniStop] = bundled ?? busy

    /// Decodes the bundled stop resource: [{id, name, lat, lng, agency}].
    static func decode(_ data: Data) throws -> [MuniStop] {
        struct Row: Decodable {
            let id: String
            let name: String
            let lat: Double
            let lng: Double
            let agency: String
        }
        return try JSONDecoder().decode([Row].self, from: data).map {
            MuniStop(id: $0.id, name: $0.name, latitude: $0.lat, longitude: $0.lng, agency: $0.agency)
        }
    }

    private static let bundled: [MuniStop]? = {
        guard let url = Bundle.main.url(forResource: "TransitStops", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let stops = try? decode(data), !stops.isEmpty else { return nil }
        return stops
    }()

    /// The small hand-picked set of high-ridership stops used before the full
    /// feed shipped. Still the bundle fallback, and now also used to guarantee
    /// route diversity on the nearby board.
    static let busy: [MuniStop] = [
        // Mission corridor
        MuniStop(id: "15728", name: "Mission St & 24th St", latitude: 37.7521, longitude: -122.4181),
        MuniStop(id: "13290", name: "16th St & Mission St", latitude: 37.7647, longitude: -122.4198),
        MuniStop(id: "15732", name: "Mission St & 16th St", latitude: 37.7651, longitude: -122.4196),
        MuniStop(id: "13338", name: "Church St & 24th St", latitude: 37.7517, longitude: -122.4267),
        MuniStop(id: "13345", name: "Church St & 18th St", latitude: 37.7611, longitude: -122.4274),
        // Castro / Upper Market
        MuniStop(id: "14225", name: "18th St & Castro St", latitude: 37.7611, longitude: -122.4350),
        MuniStop(id: "14227", name: "Castro St & Market St", latitude: 37.7626, longitude: -122.4351),
        // Downtown / Embarcadero / Market
        MuniStop(id: "16216", name: "Market St & 5th St", latitude: 37.7836, longitude: -122.4071),
        MuniStop(id: "16252", name: "Market St & Powell St", latitude: 37.7841, longitude: -122.4079),
        MuniStop(id: "14148", name: "Embarcadero Station", latitude: 37.7929, longitude: -122.3969),
        // SoMa
        MuniStop(id: "16315", name: "4th St & King St (Caltrain)", latitude: 37.7766, longitude: -122.3945),
        // North Beach / Chinatown
        MuniStop(id: "15310", name: "Columbus Ave & Broadway", latitude: 37.7984, longitude: -122.4070),
        MuniStop(id: "15247", name: "Stockton St & Sacramento St", latitude: 37.7942, longitude: -122.4085),
        // Marina / Pacific Heights
        MuniStop(id: "16608", name: "Chestnut St & Fillmore St", latitude: 37.8005, longitude: -122.4364),
        MuniStop(id: "16610", name: "Lombard St & Van Ness Ave", latitude: 37.8011, longitude: -122.4242),
        // Richmond
        MuniStop(id: "16780", name: "Geary Blvd & Park Presidio Blvd", latitude: 37.7806, longitude: -122.4720),
        MuniStop(id: "16770", name: "Geary Blvd & Arguello Blvd", latitude: 37.7807, longitude: -122.4592),
        // Sunset
        MuniStop(id: "17158", name: "Judah St & 9th Ave", latitude: 37.7626, longitude: -122.4660),
        MuniStop(id: "17170", name: "Judah St & 19th Ave", latitude: 37.7613, longitude: -122.4775),
        // Haight
        MuniStop(id: "15042", name: "Haight St & Ashbury St", latitude: 37.7702, longitude: -122.4470),
        // Bernal / Potrero
        MuniStop(id: "16038", name: "24th St & Mission St (BART)", latitude: 37.7522, longitude: -122.4180),
        MuniStop(id: "16040", name: "Cesar Chavez St & Mission St", latitude: 37.7480, longitude: -122.4181)
    ]

    /// Every stop within `radiusMeters` of the given point, nearest first.
    /// Optionally restricted to one agency and/or a custom stop list.
    static func within(
        latitude: Double,
        longitude: Double,
        radiusMeters: Double = 800,
        stops: [MuniStop] = MuniStops.all,
        agency: TransitAgency? = nil
    ) -> [MuniStop] {
        stops
            .filter { agency == nil || $0.agency == agency!.rawValue }
            .map { (stop: $0, distance: haversine(latitude, longitude, $0.latitude, $0.longitude)) }
            .filter { $0.distance <= radiusMeters }
            .sorted { $0.distance < $1.distance }
            .map { $0.stop }
    }

    /// Great-circle distance in meters between two coordinates (Haversine formula).
    static func haversine(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let earthRadius = 6_371_000.0
        let toRad = { (deg: Double) in deg * .pi / 180 }
        let dLat = toRad(lat2 - lat1)
        let dLon = toRad(lon2 - lon1)
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(toRad(lat1)) * cos(toRad(lat2)) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(a)))
    }
}
