// Models/BartArrival.swift
// A BART departure and the station registry used to find the nearest station.
// Ported from the web app's lib/services/bartService.ts.

import Foundation
import CoreLocation

/// One line's next departure from a station.
struct BartArrival: Identifiable, Equatable {
    let id: String
    let destination: String      // e.g. "Richmond"
    let abbreviation: String     // e.g. "RICH"
    let nextTrain: Int           // minutes until the next train, 0 means "Leaving"
    let following: [Int]         // the two after that, in minutes
    let hexColor: String         // line color like "#ed1c24"
    let platform: String
    let direction: String        // "North" / "South"
    let delayed: Bool
}

/// The departures for the single nearest station.
struct BartDepartures: Equatable {
    let stationName: String
    let arrivals: [BartArrival]

    /// Gray rows shown (blurred) while the real data loads.
    static let placeholder = BartDepartures(
        stationName: "Nearest station",
        arrivals: (0..<2).map {
            BartArrival(id: "placeholder-\($0)", destination: "Destination", abbreviation: "—",
                        nextTrain: 4, following: [12, 20], hexColor: "#686c69",
                        platform: "1", direction: "South", delayed: false)
        }
    )
}

struct BartStation: Equatable {
    let abbr: String
    let name: String
    let latitude: Double
    let longitude: Double
}

enum BartStations {
    /// Every BART station, hardcoded so proximity checks don't need an extra API call.
    static let all: [BartStation] = [
        // San Francisco
        BartStation(abbr: "EMBR", name: "Embarcadero", latitude: 37.7928, longitude: -122.3965),
        BartStation(abbr: "MONT", name: "Montgomery St", latitude: 37.7893, longitude: -122.4013),
        BartStation(abbr: "POWL", name: "Powell St", latitude: 37.7849, longitude: -122.4079),
        BartStation(abbr: "CIVC", name: "Civic Center", latitude: 37.7796, longitude: -122.4141),
        BartStation(abbr: "16TH", name: "16th St Mission", latitude: 37.7650, longitude: -122.4197),
        BartStation(abbr: "24TH", name: "24th St Mission", latitude: 37.7524, longitude: -122.4182),
        BartStation(abbr: "GLEN", name: "Glen Park", latitude: 37.7329, longitude: -122.4341),
        BartStation(abbr: "BALB", name: "Balboa Park", latitude: 37.7219, longitude: -122.4476),
        // Peninsula
        BartStation(abbr: "DALY", name: "Daly City", latitude: 37.7060, longitude: -122.4694),
        BartStation(abbr: "COLM", name: "Colma", latitude: 37.6845, longitude: -122.4660),
        BartStation(abbr: "SSAN", name: "S San Francisco", latitude: 37.6547, longitude: -122.4437),
        BartStation(abbr: "SBRN", name: "San Bruno", latitude: 37.6367, longitude: -122.4167),
        BartStation(abbr: "MLBR", name: "Millbrae", latitude: 37.6001, longitude: -122.3869),
        // Oakland
        BartStation(abbr: "WOAK", name: "West Oakland", latitude: 37.8045, longitude: -122.2956),
        BartStation(abbr: "12TH", name: "12th St Oakland", latitude: 37.8031, longitude: -122.2715),
        BartStation(abbr: "19TH", name: "19th St Oakland", latitude: 37.8084, longitude: -122.2686),
        BartStation(abbr: "MCAR", name: "MacArthur", latitude: 37.8284, longitude: -122.2674),
        BartStation(abbr: "LAKE", name: "Lake Merritt", latitude: 37.7977, longitude: -122.2650),
        BartStation(abbr: "FTVL", name: "Fruitvale", latitude: 37.7746, longitude: -122.2240),
        BartStation(abbr: "COLS", name: "Coliseum", latitude: 37.7543, longitude: -122.1976),
        // Berkeley
        BartStation(abbr: "ASHB", name: "Ashby", latitude: 37.8530, longitude: -122.2698),
        BartStation(abbr: "DBRK", name: "Downtown Berkeley", latitude: 37.8699, longitude: -122.2677),
        BartStation(abbr: "NBRK", name: "North Berkeley", latitude: 37.8764, longitude: -122.2680),
        BartStation(abbr: "ROCK", name: "Rockridge", latitude: 37.8441, longitude: -122.2522),
        // East Bay (south)
        BartStation(abbr: "SANL", name: "San Leandro", latitude: 37.7224, longitude: -122.1609),
        BartStation(abbr: "BAYF", name: "Bay Fair", latitude: 37.6966, longitude: -122.1270),
        BartStation(abbr: "HAYW", name: "Hayward", latitude: 37.6704, longitude: -122.0880),
        BartStation(abbr: "UCTY", name: "Union City", latitude: 37.5908, longitude: -122.0173),
        BartStation(abbr: "FRMT", name: "Fremont", latitude: 37.5574, longitude: -121.9770),
        BartStation(abbr: "WARM", name: "Warm Springs", latitude: 37.5024, longitude: -121.9390),
        // Contra Costa / eBART
        BartStation(abbr: "WCRK", name: "Walnut Creek", latitude: 37.9047, longitude: -122.0670),
        BartStation(abbr: "PLHL", name: "Pleasant Hill", latitude: 37.9276, longitude: -122.0560),
        BartStation(abbr: "CONC", name: "Concord", latitude: 37.9735, longitude: -122.0291),
        BartStation(abbr: "NCON", name: "N Concord/Martinez", latitude: 37.9966, longitude: -122.0269),
        BartStation(abbr: "PITT", name: "Pittsburg/Bay Point", latitude: 37.9962, longitude: -121.9424),
        BartStation(abbr: "ANTC", name: "Antioch", latitude: 37.9956, longitude: -121.7862),
        // Richmond line
        BartStation(abbr: "RICH", name: "Richmond", latitude: 37.9371, longitude: -122.3530),
        BartStation(abbr: "DELN", name: "El Cerrito del Norte", latitude: 37.9254, longitude: -122.3170),
        BartStation(abbr: "DLRY", name: "El Cerrito Plaza", latitude: 37.9021, longitude: -122.3012),
        // Orinda / Lafayette
        BartStation(abbr: "ORIN", name: "Orinda", latitude: 37.8764, longitude: -122.1833),
        BartStation(abbr: "LAFY", name: "Lafayette", latitude: 37.8935, longitude: -122.1236),
        // Dublin / Pleasanton
        BartStation(abbr: "CAST", name: "Castro Valley", latitude: 37.6903, longitude: -122.0762),
        BartStation(abbr: "WDUB", name: "West Dublin", latitude: 37.6997, longitude: -121.9281),
        BartStation(abbr: "DUBL", name: "Dublin/Pleasanton", latitude: 37.7016, longitude: -121.9001),
        // BART-VTA (South Bay)
        BartStation(abbr: "BERY", name: "Berryessa/N San José", latitude: 37.4682, longitude: -121.8885),
        BartStation(abbr: "MILP", name: "Milpitas", latitude: 37.4000, longitude: -121.8895)
    ]

    /// The closest station within `withinMeters` of a point, or nil if none is near
    /// (so we only show BART when the user is actually by a station).
    static func nearest(latitude: Double, longitude: Double, withinMeters: CLLocationDistance = 4000) -> BartStation? {
        let here = CLLocation(latitude: latitude, longitude: longitude)
        return all
            .map { ($0, here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude))) }
            .filter { $0.1 <= withinMeters }
            .min { $0.1 < $1.1 }?
            .0
    }
}
