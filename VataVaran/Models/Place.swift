import Foundation
import CoreLocation

/// A spot on the map that every tab looks up: weather, transit stops, restaurants.
struct Place: Equatable, Hashable, Codable {
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double

    /// "Mission District, San Francisco"
    var fullName: String {
        subtitle.isEmpty ? name : "\(name), \(subtitle)"
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static let mission = Place(
        name: "Mission District",
        subtitle: "San Francisco",
        latitude: 37.7599,
        longitude: -122.4148
    )
}

/// City shortcuts used by the location picker and the Explore sheet.
/// Coordinates are approximate city centers.
enum BayAreaCity {
    static let all: [Place] = [
        Place(name: "San Francisco", subtitle: "", latitude: 37.7749, longitude: -122.4194),
        Place(name: "Oakland", subtitle: "", latitude: 37.8044, longitude: -122.2712),
        Place(name: "San José", subtitle: "", latitude: 37.3382, longitude: -121.8863),
        Place(name: "Berkeley", subtitle: "", latitude: 37.8715, longitude: -122.2730),
        Place(name: "Palo Alto", subtitle: "", latitude: 37.4419, longitude: -122.1430),
        Place(name: "San Rafael", subtitle: "", latitude: 37.9735, longitude: -122.5311),
        Place(name: "Fremont", subtitle: "", latitude: 37.5485, longitude: -121.9886),
        Place(name: "Hayward", subtitle: "", latitude: 37.6688, longitude: -122.0808),
        Place(name: "San Mateo", subtitle: "", latitude: 37.5630, longitude: -122.3255),
        Place(name: "Walnut Creek", subtitle: "", latitude: 37.9101, longitude: -122.0652),
        Place(name: "Santa Rosa", subtitle: "", latitude: 38.4404, longitude: -122.7141)
    ]
}
