// Models/VibeScore.swift
// The "Bay Area vibe" score: 0–100 from the weather (max 50) and transit
// reliability (max 50). Formula matches the web app (lib/api/vibe.ts).

import Foundation

struct VibeScore: Equatable {
    let total: Int               // 0–100
    let temperaturePoints: Int   // 0–25
    let fogPoints: Int           // 0–15
    let windPoints: Int          // 0–10
    let transitPoints: Int       // 0–50
    let reliability: Double?     // share of on-time arrivals, nil when no transit data

    var weatherPoints: Int { temperaturePoints + fogPoints + windPoints }

    /// 80+ Excellent, 60–79 Solid, 40–59 Choppy, under 40 Cursed.
    var label: String {
        switch total {
        case 80...:  return "Excellent"
        case 60..<80: return "Solid"
        case 40..<60: return "Choppy"
        default:      return "Cursed"
        }
    }

    var symbol: String {
        switch total {
        case 80...:  return "sun.max.fill"
        case 60..<80: return "cloud.sun.fill"
        case 40..<60: return "cloud.fill"
        default:      return "cloud.rain.fill"
        }
    }

    /// Builds the score from the current weather and the nearby transit arrivals.
    static func make(weather: WeatherSnapshot?, arrivals: [TransitArrival]) -> VibeScore {
        // Weather, max 50.
        var temp = 0.0, fog = 0.0, wind = 0.0
        if let weather {
            // Full 25 points in the 62–72°F comfort band; −1.5 per degree outside it.
            let degreesOutside = weather.temperatureF < 62
                ? Double(62 - weather.temperatureF)
                : (weather.temperatureF > 72 ? Double(weather.temperatureF - 72) : 0)
            temp = max(0, 25 - 1.5 * degreesOutside)
            fog = max(0, min(15, 15 * (1 - Double(weather.fogIndex) / 100)))
            wind = max(0, 10 - max(0, Double(weather.windMph - 10)) * (10.0 / 15.0))
        }

        // Transit, max 50: average arrival quality × 50, or a neutral 25 with no data.
        let transit: Double
        let reliability: Double?
        if arrivals.isEmpty {
            transit = 25
            reliability = nil
        } else {
            let quality = arrivals.map { arrival -> Double in
                switch arrival.ghostStatus {
                case .onTime:  return 1.0
                case .delayed: return 0.5
                case .ghost:   return 0.0
                }
            }
            transit = (quality.reduce(0, +) / Double(quality.count)) * 50
            let onTime = arrivals.filter { $0.ghostStatus == .onTime }.count
            reliability = Double(onTime) / Double(arrivals.count)
        }

        let total = Int((temp + fog + wind + transit).rounded())
        return VibeScore(
            total: min(100, max(0, total)),
            temperaturePoints: Int(temp.rounded()),
            fogPoints: Int(fog.rounded()),
            windPoints: Int(wind.rounded()),
            transitPoints: Int(transit.rounded()),
            reliability: reliability
        )
    }
}
