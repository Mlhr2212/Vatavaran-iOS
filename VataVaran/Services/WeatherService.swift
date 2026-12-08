import Foundation

/// Current weather from Open-Meteo. Free, no key.
/// Docs: https://open-meteo.com/en/docs
enum WeatherService {
    static func fetch(
        latitude: Double,
        longitude: Double,
        completion: @escaping @MainActor (Result<WeatherSnapshot, Error>) -> Void
    ) {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "wind_speed_unit", value: "mph"),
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
                    let decoded = try JSONDecoder().decode(OpenMeteoForecast.self, from: data)
                    completion(.success(WeatherSnapshot(from: decoded.current)))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }
}
