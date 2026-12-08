import Foundation

// MARK: - What api.weather.gov sends back

struct NWSAlertsResponse: Decodable {
    let features: [Feature]

    struct Feature: Decodable {
        let id: String?
        let properties: Properties
    }

    struct Properties: Decodable {
        let event: String
        let headline: String?
        let severity: String?
    }
}

// MARK: - What the app uses

/// A National Weather Service alert for the selected place, such as a wind or heat advisory.
struct WeatherAlert: Identifiable, Equatable {
    let id: String
    let event: String
    let headline: String
    let isSevere: Bool
}
