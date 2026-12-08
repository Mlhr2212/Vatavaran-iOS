import Foundation

/// US air quality index and pollutants from Open-Meteo. Free, no key.
/// Docs: https://open-meteo.com/en/docs/air-quality-api
enum AirQualityService {
    static func fetch(
        latitude: Double,
        longitude: Double,
        completion: @escaping @MainActor (Result<AirQualitySnapshot, Error>) -> Void
    ) {
        var components = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "us_aqi,pm10,pm2_5,ozone,nitrogen_dioxide"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components?.url else {
            Task { @MainActor in completion(.failure(APIError.badURL)) }
            return
        }

        HTTP.get(url) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let data):
                do {
                    let decoded = try JSONDecoder().decode(OpenMeteoAirQuality.self, from: data)
                    if let snapshot = AirQualitySnapshot(from: decoded.current) {
                        completion(.success(snapshot))
                    } else {
                        completion(.failure(APIError.noData))
                    }
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }
}
