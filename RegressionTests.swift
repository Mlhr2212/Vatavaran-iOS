import Foundation
import MapKit

@main
struct RegressionTests {
    @MainActor
    static func main() async {
        var failures: [String] = []
        var checks = 0
        func expect(_ condition: Bool, _ name: String) {
            checks += 1
            if !condition { failures.append(name) }
            print("\(condition ? "PASS" : "FAIL"): \(name)")
        }

        expect(MuniStops.within(latitude: 0, longitude: 0).isEmpty, "No built-in Muni stops outside coverage")
        expect(abs(MuniStops.haversine(37.75, -122.42, 37.75, -122.42)) < 0.01, "Identical coordinates have zero distance")
        let stop = MuniStops.all[0]
        expect(MuniStops.within(latitude: stop.latitude, longitude: stop.longitude).first == stop, "Nearby stops are sorted nearest first")

        let outsideCoverage = await withCheckedContinuation { continuation in
            StopMonitoringService.fetch(latitude: 0, longitude: 0) { continuation.resume(returning: $0) }
        }
        if case .success(let arrivals) = outsideCoverage {
            expect(arrivals.isEmpty, "Outside transit coverage returns an empty list without requiring a key")
        } else {
            expect(false, "Outside transit coverage returns an empty list without requiring a key")
        }

        let antioch = BartStations.all.first { $0.abbr == "ANTC" }!
        let northOfAntioch = antioch.latitude + 0.025
        expect(BartStations.nearest(latitude: northOfAntioch, longitude: antioch.longitude)?.abbr == "ANTC", "BART discovery includes stations between 1.5 and 4 km away")
        expect(BartStations.nearest(latitude: northOfAntioch, longitude: antioch.longitude, withinMeters: 1500) == nil, "Explicit BART radius is respected")
        expect(BartStations.nearest(latitude: antioch.latitude + 0.05, longitude: antioch.longitude) == nil, "BART discovery excludes stations beyond 4 km")
        expect(BartStations.nearest(latitude: 0, longitude: 0) == nil, "BART is hidden outside coverage")

        expect(APIError.message(for: URLError(.notConnectedToInternet)).contains("offline"), "Offline errors have actionable messaging")
        expect(APIError.message(for: APIError.badStatus(429)).contains("Too many requests"), "Rate limiting has actionable messaging")
        expect(WeatherSnapshot.computeFogIndex(code: 0, humidity: 60, windMph: 0) == 10, "Clear weather fog baseline")
        expect(WeatherSnapshot.computeFogIndex(code: 45, humidity: 100, windMph: 15) == 92, "Fog combines sky, humidity, and wind")
        expect(WeatherSnapshot.computeFogIndex(code: 45, humidity: 200, windMph: 15) == 100, "Fog index is capped at 100")
        expect(ClothingAdvice.make(temperatureF: 80, fogIndex: 0, windMph: 0).title == "Tank top day", "Warm-weather clothing advice")

        let weather = WeatherSnapshot(temperatureF: 68, feelsLikeF: 68, windMph: 5,
                                      humidity: 60, weatherCode: 0, fogIndex: 0, fetchedAt: Date())
        let neutral = VibeScore.make(weather: weather, arrivals: [])
        expect(neutral.total == 75 && neutral.reliability == nil, "Missing transit is neutral, not perfect reliability")
        let perfect = VibeScore.make(weather: weather, arrivals: TransitArrival.placeholders)
        expect(perfect.total == 100 && perfect.reliability == 1, "Ideal weather and on-time arrivals score 100")
        expect(VibeScore.make(weather: nil, arrivals: []).total == 25, "Missing inputs keep score within bounds")
        expect(TransitArrival.placeholders[0].minutesLate == 0, "On-time arrivals are not late")

        let mapLocation = CLLocation(latitude: 37.7599, longitude: -122.4148)
        let mapAddress = MKAddress(fullAddress: "123 Test St, San Francisco, CA", shortAddress: "123 Test St")
        let mapItem = MKMapItem(location: mapLocation, address: mapAddress)
        mapItem.name = "  Fixture Café  "
        mapItem.pointOfInterestCategory = .cafe
        mapItem.phoneNumber = "+1 (415) 555-0100"
        let mappedPlace = PlaceSearchService.place(from: mapItem)
        expect(mappedPlace?.name == "Fixture Café" && mappedPlace?.latitude == mapLocation.coordinate.latitude,
               "Place search maps current MapKit location and name")
        let mappedRestaurant = RestaurantSearchService.restaurant(from: mapItem)
        expect(mappedRestaurant?.name == "Fixture Café" && mappedRestaurant?.category == "Café",
               "Restaurant search maps MapKit name and category")
        expect(mappedRestaurant?.address == mapAddress?.fullAddress,
               "Restaurant search uses the current MapKit full address")
        expect(mappedRestaurant?.longitude == mapLocation.coordinate.longitude && mappedRestaurant?.phone == mapItem.phoneNumber,
               "Restaurant search preserves coordinates and phone")
        let unnamedItem = MKMapItem(location: mapLocation, address: nil)
        unnamedItem.name = "   "
        expect(PlaceSearchService.place(from: unnamedItem)?.name == "Place",
               "Blank place names have a fallback label")
        expect(RestaurantSearchService.restaurant(from: unnamedItem) == nil,
               "Blank restaurant names are excluded")
        let emptySearch = await withCheckedContinuation { continuation in
            PlaceSearchService.search("  \n  ") {
                continuation.resume(returning: $0)
            }
        }
        expect(emptySearch.isEmpty, "Blank place search returns an empty result on the main actor")

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let formatter = ISO8601DateFormatter()
        func visit(_ route: String, recorded: Double = 0, expected: Double = 120, aimed: Double = 120) -> [String: Any] {
            ["RecordedAtTime": formatter.string(from: now.addingTimeInterval(recorded)),
             "MonitoredVehicleJourney": [
                "LineRef": route, "DestinationName": "Test destination",
                "MonitoredCall": [
                    "ExpectedArrivalTime": formatter.string(from: now.addingTimeInterval(expected)),
                    "AimedArrivalTime": formatter.string(from: now.addingTimeInterval(aimed))
                ]
             ]]
        }
        func fixture(_ visits: [[String: Any]], array: Bool = false) throws -> Data {
            let delivery = ["MonitoredStopVisit": visits]
            return try JSONSerialization.data(withJSONObject: [
                "ServiceDelivery": ["StopMonitoringDelivery": array ? [delivery] as Any : delivery as Any]
            ])
        }
        do {
            let visits = [visit("14R", recorded: -301), visit("2", expected: -301, aimed: -301),
                          visit("14R", recorded: -400), visit("9", expected: 301, aimed: 120),
                          visit("22", recorded: -300, expected: 300, aimed: 120)]
            let data = try fixture(visits)
            let decoded = try StopMonitoringService.decodeArrivals(data, stop: stop, now: now)
            expect(decoded.count == 5, "Stop board decodes every prediction")
            expect(decoded.first?.routeShortName == "2", "Stop board sorts overdue predictions first")
            expect(decoded.filter { $0.ghostStatus == .ghost }.count == 3, "Silent and overdue predictions are flagged as ghosts")
            expect(decoded.first { $0.routeShortName == "9" }?.ghostStatus == .delayed, "Delay over 180 seconds is flagged")
            expect(decoded.first { $0.routeShortName == "22" }?.ghostStatus == .onTime, "Exact 300-second silence and 180-second delay are not over the thresholds")
            expect(decoded.allSatisfy { $0.stopCode == stop.id && $0.stopName == stop.name }, "Stop board retains stop identity and fallback name")
            let summary = GhostSummary(arrivals: decoded)
            expect(summary.count == 3 && summary.routes == ["2", "14R"], "Ghost summary counts predictions and deduplicates routes in natural order")
            expect(GhostSummary(arrivals: TransitArrival.placeholders).count == 0, "Ghost summary stays hidden for healthy arrivals")
            let bom = try StopMonitoringService.decodeArrivals(Data([0xEF, 0xBB, 0xBF]) + data, stop: stop, now: now)
            expect(bom == decoded, "511 UTF-8 BOM is stripped")
            let array = try StopMonitoringService.decodeArrivals(fixture(visits, array: true), stop: stop, now: now)
            expect(array == decoded, "Object and array delivery formats decode identically")
            let multipleDeliveries = try JSONSerialization.data(withJSONObject: ["ServiceDelivery": [
                "StopMonitoringDelivery": [["MonitoredStopVisit": [visit("A")]], ["MonitoredStopVisit": [visit("B")]]]
            ]])
            let combined = try StopMonitoringService.decodeArrivals(multipleDeliveries, stop: stop, now: now)
            expect(Set(combined.map { $0.routeShortName }) == ["A", "B"], "Stop board includes predictions from every delivery in an array")
            let fullBoard = try StopMonitoringService.decodeArrivals(
                fixture((0..<15).map { visit("R\($0)", expected: Double(15 - $0) * 60) }), stop: stop, now: now)
            expect(fullBoard.count == 15, "Stop detail board is not capped to the nearby top ten")
            let sameTime = try StopMonitoringService.decodeArrivals(
                fixture([visit("14R", aimed: 60), visit("14R", aimed: 120)]), stop: stop, now: now)
            expect(sameTime.count == 2 && Set(sameTime.map { $0.id }).count == 2, "Same-route predictions at the same time have distinct row identities")
            expect(fullBoard.first?.predictedMinutes == 1 && fullBoard.last?.predictedMinutes == 15, "Full stop board is sorted soonest first")
            let empty = try StopMonitoringService.decodeArrivals(fixture([]), stop: stop, now: now)
            expect(empty.isEmpty, "Empty stop feed returns an empty board")
        } catch {
            expect(false, "Transit fixtures decode: \(error)")
        }
        do {
            _ = try StopMonitoringService.decodeArrivals(Data("invalid JSON".utf8), stop: stop, now: now)
            expect(false, "Malformed JSON throws instead of looking like an empty board")
        } catch {
            expect(true, "Malformed JSON throws instead of looking like an empty board")
        }
        let missingKey = await withCheckedContinuation { continuation in
            StopMonitoringService.fetch(stop: stop) { continuation.resume(returning: $0) }
        }
        if case .failure(let error) = missingKey, case APIError.missingKey = error {
            expect(true, "Stop detail fails gracefully when the 511 key is missing")
        } else {
            expect(false, "Stop detail fails gracefully when the 511 key is missing")
        }

        if CommandLine.arguments.contains("--live-bart") {
            let result = await withCheckedContinuation { continuation in
                BartService.fetch(latitude: 37.7524, longitude: -122.4182) {
                    continuation.resume(returning: $0)
                }
            }
            switch result {
            case .success(let departures):
                expect(departures.map { !$0.arrivals.isEmpty } == true,
                       "Live BART request returns train predictions at 24th St Mission (requires active service)")
            case .failure(let error):
                expect(false, "Live BART request: \(APIError.message(for: error))")
            }
        }

        print("\(checks - failures.count)/\(checks) checks passed")
        if !failures.isEmpty { exit(1) }
    }
}
