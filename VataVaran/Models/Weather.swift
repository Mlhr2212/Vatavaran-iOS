import Foundation

// MARK: - What the Open-Meteo forecast API sends back

struct OpenMeteoForecast: Decodable {
    let current: Current

    struct Current: Decodable {
        let temperature: Double
        let feelsLike: Double
        let humidity: Double
        let windSpeed: Double
        let weatherCode: Int

        enum CodingKeys: String, CodingKey {
            case temperature = "temperature_2m"
            case feelsLike = "apparent_temperature"
            case humidity = "relative_humidity_2m"
            case windSpeed = "wind_speed_10m"
            case weatherCode = "weather_code"
        }
    }
}

// MARK: - What the app uses

struct WeatherSnapshot: Equatable {
    let temperatureF: Int
    let feelsLikeF: Int
    let windMph: Int
    let humidity: Int
    let weatherCode: Int
    let fogIndex: Int
    let fetchedAt: Date

    var condition: String { WeatherCode.condition(weatherCode) }
    var symbolName: String { WeatherCode.symbol(weatherCode) }
    var advice: ClothingAdvice {
        ClothingAdvice.make(temperatureF: temperatureF, fogIndex: fogIndex, windMph: windMph)
    }

    /// Shown (blurred) while the real data loads.
    static let placeholder = WeatherSnapshot(
        temperatureF: 61,
        feelsLikeF: 58,
        windMph: 11,
        humidity: 78,
        weatherCode: 3,
        fogIndex: 64,
        fetchedAt: Date()
    )
}

extension WeatherSnapshot {
    init(from current: OpenMeteoForecast.Current) {
        let humidity = Int(current.humidity.rounded())
        let wind = Int(current.windSpeed.rounded())
        self.init(
            temperatureF: Int(current.temperature.rounded()),
            feelsLikeF: Int(current.feelsLike.rounded()),
            windMph: wind,
            humidity: humidity,
            weatherCode: current.weatherCode,
            fogIndex: WeatherSnapshot.computeFogIndex(code: current.weatherCode, humidity: humidity, windMph: wind),
            fetchedAt: Date()
        )
    }

    /// A 0 to 100 "how foggy does it feel" number. Same formula as the web app:
    /// gray skies start at 50, damp air adds up to ~30, a breeze adds 10.
    static func computeFogIndex(code: Int, humidity: Int, windMph: Int) -> Int {
        let base = WeatherCode.isGray(code) ? 50.0 : 10.0
        let humidityBoost = Double(max(0, humidity - 60)) * 0.8
        let windBoost = windMph > 8 ? 10.0 : 0.0
        return min(100, Int((base + humidityBoost + windBoost).rounded()))
    }
}

// MARK: - Weather codes

/// Open-Meteo reports the sky as a WMO weather code. These turn it into words and an SF Symbol.
enum WeatherCode {
    static func condition(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 61...67: return "Rain"
        case 71...77: return "Snow"
        case 80...82: return "Showers"
        case 85, 86: return "Snow showers"
        case 95...99: return "Thunderstorm"
        default: return "Cloudy"
        }
    }

    static func symbol(_ code: Int) -> String {
        switch code {
        case 0, 1: return "sun.max"
        case 2: return "cloud.sun"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51...57: return "cloud.drizzle"
        case 61...67, 80...82: return "cloud.rain"
        case 71...77, 85, 86: return "cloud.snow"
        case 95...99: return "cloud.bolt.rain"
        default: return "cloud"
        }
    }

    /// Cloudy, foggy or drizzly skies.
    static func isGray(_ code: Int) -> Bool {
        return code == 2 || code == 3 || code == 45 || code == 48 || (51...57).contains(code)
    }
}

// MARK: - What to wear

struct ClothingAdvice: Equatable {
    let title: String
    let detail: String

    static func make(temperatureF: Int, fogIndex: Int, windMph: Int) -> ClothingAdvice {
        if temperatureF < 62 && windMph > 10 {
            return ClothingAdvice(title: "Heavy hoodie + windbreaker", detail: "Cold and windy. Bring an extra layer.")
        }
        if temperatureF >= 78 {
            return ClothingAdvice(title: "Tank top day", detail: "Warm for the Bay Area. Drink water; it can cool off fast after sunset.")
        }
        if temperatureF >= 68 && fogIndex < 40 {
            return ClothingAdvice(title: "T-shirt", detail: "Clear and warm. A light layer is optional after dark.")
        }
        if temperatureF >= 58 && fogIndex < 70 {
            return ClothingAdvice(title: "Hoodie weather", detail: "Fine now, cooler later. Bring a hoodie.")
        }
        if temperatureF >= 50 && windMph < 14 {
            return ClothingAdvice(title: "Layer up", detail: "T-shirt, flannel and a light shell.")
        }
        return ClothingAdvice(title: "Warm layers", detail: "Cold and damp. Wear a waterproof shell over something warm.")
    }
}
