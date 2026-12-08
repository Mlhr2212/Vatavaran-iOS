import Foundation

// MARK: - What the Open-Meteo air quality API sends back

struct OpenMeteoAirQuality: Decodable {
    let current: Current

    struct Current: Decodable {
        let usAQI: Double?
        let pm10: Double?
        let pm25: Double?
        let ozone: Double?
        let nitrogenDioxide: Double?

        enum CodingKeys: String, CodingKey {
            case usAQI = "us_aqi"
            case pm10 = "pm10"
            case pm25 = "pm2_5"
            case ozone = "ozone"
            case nitrogenDioxide = "nitrogen_dioxide"
        }
    }
}

// MARK: - What the app uses

struct AirQualitySnapshot: Equatable {
    let usAQI: Int
    let pm25: Int
    let pm10: Int
    let ozone: Int
    let nitrogenDioxide: Int
    let fetchedAt: Date

    var category: AQICategory { AQICategory.forAQI(usAQI) }

    static let placeholder = AirQualitySnapshot(
        usAQI: 32,
        pm25: 8,
        pm10: 14,
        ozone: 41,
        nitrogenDioxide: 12,
        fetchedAt: Date()
    )
}

extension AirQualitySnapshot {
    /// Returns nil when the service has no US AQI for this spot.
    init?(from current: OpenMeteoAirQuality.Current) {
        guard let aqi = current.usAQI else { return nil }
        self.init(
            usAQI: Int(aqi.rounded()),
            pm25: Int((current.pm25 ?? 0).rounded()),
            pm10: Int((current.pm10 ?? 0).rounded()),
            ozone: Int((current.ozone ?? 0).rounded()),
            nitrogenDioxide: Int((current.nitrogenDioxide ?? 0).rounded()),
            fetchedAt: Date()
        )
    }
}

/// The EPA's six US AQI levels. `index` lines up with Theme.aqiBands.
struct AQICategory: Equatable {
    let index: Int
    let title: String
    let shortTitle: String
    let advice: String

    static func forAQI(_ aqi: Int) -> AQICategory {
        switch aqi {
        case ..<51:
            return AQICategory(index: 0, title: "Good", shortTitle: "Good",
                               advice: "Good air for getting outside.")
        case 51..<101:
            return AQICategory(index: 1, title: "Moderate", shortTitle: "Moderate",
                               advice: "Air is acceptable. Unusually sensitive people may notice it.")
        case 101..<151:
            return AQICategory(index: 2, title: "Unhealthy for sensitive groups", shortTitle: "Sensitive",
                               advice: "People with asthma, heart or lung conditions should take it easy outdoors.")
        case 151..<201:
            return AQICategory(index: 3, title: "Unhealthy", shortTitle: "Unhealthy",
                               advice: "Everyone may feel effects. Limit long outdoor exertion.")
        case 201..<301:
            return AQICategory(index: 4, title: "Very unhealthy", shortTitle: "Very unhealthy",
                               advice: "Health alert. Avoid outdoor exertion.")
        default:
            return AQICategory(index: 5, title: "Hazardous", shortTitle: "Hazardous",
                               advice: "Emergency conditions. Stay indoors if you can.")
        }
    }
}
