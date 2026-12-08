import Foundation

/// Active weather alerts (wind, heat, fog advisories and so on) from the National Weather Service.
/// Free, no key, US only. It asks apps to send a User-Agent that says who they are.
/// Docs: https://www.weather.gov/documentation/services-web-api
enum WeatherAlertService {
    static func fetch(
        latitude: Double,
        longitude: Double,
        completion: @escaping @MainActor (Result<[WeatherAlert], Error>) -> Void
    ) {
        // The API rejects coordinates with more than 4 decimal places.
        let point = String(format: "%.4f,%.4f", latitude, longitude)
        var components = URLComponents(string: "https://api.weather.gov/alerts/active")
        components?.queryItems = [URLQueryItem(name: "point", value: point)]
        guard let url = components?.url else {
            Task { @MainActor in completion(.failure(APIError.badURL)) }
            return
        }

        let headers = [
            "User-Agent": "Vatavaran/1.0 (CSC 680 student project)",
            "Accept": "application/geo+json"
        ]

        HTTP.get(url, headers: headers) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let data):
                do {
                    let decoded = try JSONDecoder().decode(NWSAlertsResponse.self, from: data)
                    let alerts = decoded.features.enumerated().map { index, feature -> WeatherAlert in
                        let severity = feature.properties.severity ?? ""
                        return WeatherAlert(
                            id: feature.id ?? "alert-\(index)",
                            event: feature.properties.event,
                            headline: feature.properties.headline ?? feature.properties.event,
                            isSevere: severity == "Severe" || severity == "Extreme"
                        )
                    }
                    completion(.success(alerts))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }
}
