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

        // MARK: Supabase auth

        let tokenJSON = """
        {"access_token":"aaa","refresh_token":"rrr","expires_in":3600,
         "expires_at":1899999999,"user":{"id":"u1","email":"a@b.co"}}
        """.data(using: .utf8)!
        let tokenResponse = try! JSONDecoder().decode(AuthTokenResponse.self, from: tokenJSON)
        let tokenSession = tokenResponse.session
        expect(tokenSession?.accessToken == "aaa" && tokenSession?.userID == "u1"
               && tokenSession?.email == "a@b.co",
               "Token response decodes access/refresh tokens and user")
        expect(tokenSession?.expiresAt == Date(timeIntervalSince1970: 1_899_999_999),
               "AuthSession prefers expires_at over expires_in")

        let fallbackJSON = """
        {"access_token":"aaa","refresh_token":"rrr","expires_in":3600,"user":{"id":"u2"}}
        """.data(using: .utf8)!
        let fallback = try! JSONDecoder().decode(AuthTokenResponse.self, from: fallbackJSON).session
        expect(fallback != nil
               && abs(fallback!.expiresAt.timeIntervalSinceNow - 3600) < 5,
               "AuthSession falls back to now + expires_in")

        let expiring = AuthSession(accessToken: "a", refreshToken: "r",
                                   expiresAt: Date().addingTimeInterval(30),
                                   userID: "u", email: nil)
        let fresh = AuthSession(accessToken: "a", refreshToken: "r",
                                expiresAt: Date().addingTimeInterval(3600),
                                userID: "u", email: nil)
        expect(expiring.isExpiringSoon && !fresh.isExpiringSoon,
               "isExpiringSoon flags tokens expiring within a minute")

        let recoveryURL = URL(string: "vatavaran://auth-callback#access_token=tok&refresh_token=ref&expires_in=3600&type=recovery")!
        if case .session(let cbSession, let cbType)? = AuthSession.fromCallback(recoveryURL) {
            expect(cbSession.accessToken == "tok" && cbSession.refreshToken == "ref" && cbType == "recovery",
                   "Callback fragment parses tokens and recovery type")
        } else {
            expect(false, "Callback fragment parses tokens and recovery type")
        }
        let errorURL = URL(string: "vatavaran://auth-callback#error=access_denied&error_description=Email+link+is+invalid+or+has+expired")!
        if case .error(let message)? = AuthSession.fromCallback(errorURL) {
            expect(message == "Email link is invalid or has expired",
                   "Callback error_description decodes '+' as spaces")
        } else {
            expect(false, "Callback error_description decodes '+' as spaces")
        }
        expect(AuthSession.fromCallback(URL(string: "https://example.com/")!) == nil
               && AuthSession.fromCallback(URL(string: "vatavaran://auth-callback#foo=bar")!) == nil,
               "Unrelated URLs and tokenless callbacks return nil")

        // MARK: APIError mapping

        func server(_ status: Int, _ code: String?, _ message: String?) -> APIError {
            .server(status: status, code: code, message: message)
        }
        expect(APIError.message(for: server(400, "invalid_credentials", "Invalid login credentials"))
               .contains("don't match"), "invalid_credentials maps to a wrong-password message")
        expect(APIError.message(for: server(400, nil, "Invalid login credentials"))
               .contains("don't match"), "Raw 'Invalid login credentials' message maps too")
        expect(APIError.message(for: server(400, "email_not_confirmed", nil))
               .contains("Confirm your email"), "email_not_confirmed asks the user to confirm")
        expect(APIError.message(for: server(422, "user_already_exists", nil))
               .contains("already exists"), "user_already_exists suggests signing in instead")
        expect(APIError.message(for: server(429, "over_email_send_rate_limit", nil))
               .contains("Too many attempts"), "Rate-limited auth errors get a friendly message")
        expect(APIError.message(for: server(400, "validation_failed", "Password is too short"))
               == "Password is too short", "Server message is surfaced when no code matches")
        expect(APIError.message(for: server(500, nil, nil)).contains("500"),
               "Empty server errors fall back to the status text")

        // MARK: Validation helpers

        expect(AuthService.isValidEmail("  a@b.co ") && AuthService.isValidEmail("a+b@sub.domain.org"),
               "Valid emails pass")
        expect(!AuthService.isValidEmail("nope") && !AuthService.isValidEmail("a@b")
               && !AuthService.isValidEmail("a b@c.co") && !AuthService.isValidEmail("a@@b.co"),
               "Malformed emails fail")
        expect(AuthService.passwordProblem("abcdef") == nil, "Six-character passwords are allowed")
        expect(AuthService.passwordProblem("abc") != nil, "Short passwords are rejected")
        expect(AuthService.passwordProblem("abcdef", confirm: "abcdeg") == "Passwords don't match.",
               "Mismatched confirmation is reported")

        // MARK: SupabaseService request building

        do {
            _ = try SupabaseService.request("/rest/v1/restaurants")
            expect(false, "Unconfigured Supabase throws missingKey")
        } catch let error as APIError {
            expect(error == .missingKey, "Unconfigured Supabase throws missingKey")
        } catch {
            expect(false, "Unconfigured Supabase throws missingKey")
        }
        expect(!SupabaseService.isConfigured, "Supabase reports unconfigured without Secrets.plist")

        // MARK: Ghost reports

        let draft = GhostReportDraft(route: "  14R ", stopId: "15728", stopName: "Mission St & 24th St",
                                     waitMinutes: 15, note: "   ")
        let draftData = SupabaseService.jsonBody(draft)!
        let draftObject = try! JSONSerialization.jsonObject(with: draftData) as! [String: Any]
        expect(draftObject["route"] as? String == "14R", "Ghost report route is trimmed")
        expect(draftObject["wait_minutes"] as? Int == 15
               && draftObject["stop_id"] as? String == "15728"
               && draftObject["stop_name"] as? String == "Mission St & 24th St"
               && draftObject["agency"] as? String == "SF",
               "Ghost report encodes snake_case keys")
        expect(!(draftObject.keys.contains("note")), "Blank note is omitted from the draft")
        let notedDraft = GhostReportDraft(route: "22", stopId: nil, stopName: nil,
                                        waitMinutes: 200, note: "  " + String(repeating: "x", count: 300))
        let noted = try! JSONSerialization.jsonObject(with: SupabaseService.jsonBody(notedDraft)!) as! [String: Any]
        expect((noted["note"] as? String)?.count == 280 && noted["wait_minutes"] as? Int == 120,
               "Notes are trimmed to 280 chars and waits clamped to 120")
        let zeroWait = GhostReportDraft(route: "22", stopId: nil, stopName: nil, waitMinutes: 0, note: nil)
        let zeroObject = try! JSONSerialization.jsonObject(with: SupabaseService.jsonBody(zeroWait)!) as! [String: Any]
        expect(zeroObject["wait_minutes"] as? Int == 1, "Wait minutes clamp to at least 1")

        // MARK: RestaurantDBService mapping

        let row = RestaurantDBService.Row(
            id: "node/123", name: "Taqueria Test", cuisine: "mexican;tacos",
            lat: 37.75, lng: -122.41, housenumber: "2640", street: "Mission St",
            city: "San Francisco", phone: "415-555-0100",
            website: "example.com", opening_hours: "Mo-Su 09:00-22:00")
        let mapped = RestaurantDBService.restaurant(from: row)!
        expect(mapped.id == "node/123" && mapped.category == "Mexican",
               "DB row keeps OSM id and prettifies the first cuisine token")
        expect(mapped.address == "2640 Mission St, San Francisco",
               "DB row joins housenumber, street and city")
        expect(mapped.website?.absoluteString == "https://example.com",
               "DB row prefixes https:// to schemeless websites")
        expect(mapped.openingHours == "Mo-Su 09:00-22:00", "DB row keeps opening hours")
        let sparse = RestaurantDBService.Row(
            id: "node/9", name: "Cafe", cuisine: "ice_cream", lat: 1, lng: 2,
            housenumber: nil, street: nil, city: nil, phone: "  ",
            website: "not a url!!", opening_hours: nil)
        let sparseMapped = RestaurantDBService.restaurant(from: sparse)!
        expect(sparseMapped.category == "Ice cream" && sparseMapped.address == nil
               && sparseMapped.phone == nil && sparseMapped.website == nil,
               "Sparse DB rows map cleanly: underscores prettified, empties become nil")
        let nameless = RestaurantDBService.Row(
            id: "node/1", name: "  ", cuisine: nil, lat: 1, lng: 2, housenumber: nil,
            street: nil, city: nil, phone: nil, website: nil, opening_hours: nil)
        expect(RestaurantDBService.restaurant(from: nameless) == nil,
               "Rows without a usable name are dropped")

        // MARK: RestaurantDBService query building

        func values(_ items: [URLQueryItem], _ name: String) -> [String] {
            items.filter { $0.name == name }.compactMap { $0.value }
        }
        let box = RestaurantDBService.queryItems(latitude: 37.7599, longitude: -122.4148,
                                                 query: nil, cuisine: nil, city: nil)
        expect(values(box, "lat").count == 2 && values(box, "lng").count == 2,
               "Nearby fetch uses a lat/lng bounding box")
        let latGte = values(box, "lat").first { $0.hasPrefix("gte.") }!
        expect(abs(Double(latGte.dropFirst(4))! - (37.7599 - 3.0 / 111.0)) < 0.0001,
               "Bounding box spans about ±3 km")
        let cityQuery = RestaurantDBService.queryItems(latitude: 37.7599, longitude: -122.4148,
                                                       query: nil, cuisine: nil, city: "San Francisco")
        expect(values(cityQuery, "city") == ["ilike.San Francisco"] && values(cityQuery, "lat").isEmpty,
               "City filter replaces the bounding box")
        let filtered = RestaurantDBService.queryItems(latitude: 37.7599, longitude: -122.4148,
                                                      query: "Taco (Bell)", cuisine: "mexican", city: nil)
        expect(values(filtered, "cuisine") == ["ilike.*mexican*"], "Cuisine filter wraps the value in wildcards")
        expect(values(filtered, "name") == ["ilike.*Taco Bell*"], "Query filter strips special characters")
        let wideSearch = values(filtered, "lat").first { $0.hasPrefix("gte.") }!
        expect(abs(Double(wideSearch.dropFirst(4))! - (37.7599 - 15.0 / 111.0)) < 0.0001,
               "Name search widens the box to ±15 km")
        expect(values(filtered, "limit") == ["300"], "Restaurant fetch is capped at 300 rows")

        // MARK: Multi-agency transit

        let stopsJSON = """
        [{"id":"s1","name":"Stop One","lat":37.7,"lng":-122.4,"agency":"SF"},
         {"id":"c1","name":"Cal One","lat":37.8,"lng":-122.4,"agency":"CT"}]
        """.data(using: .utf8)!
        let decodedStops = try! MuniStops.decode(stopsJSON)
        expect(decodedStops.count == 2 && decodedStops[1].agency == "CT"
               && decodedStops[0].latitude == 37.7, "MuniStops.decode reads the bundled stop resource")

        func mkStop(_ id: String, _ agency: String, _ lat: Double, _ lng: Double) -> MuniStop {
            MuniStop(id: id, name: id, latitude: lat, longitude: lng, agency: agency)
        }
        // Around 37.76, -122.41: five Muni stops, one Caltrain, one Golden Gate.
        let mixedStops = [
            mkStop("m1", "SF", 37.7601, -122.4101), mkStop("m2", "SF", 37.7602, -122.4102),
            mkStop("m3", "SF", 37.7603, -122.4103), mkStop("m4", "SF", 37.7604, -122.4104),
            mkStop("m5", "SF", 37.7605, -122.4105),
            mkStop("ct1", "CT", 37.761, -122.411), mkStop("gg1", "GG", 37.762, -122.412)
        ]
        let allPicked = StopMonitoringService.stopsToQuery(latitude: 37.76, longitude: -122.41,
                                                          filter: nil, stops: mixedStops)
        expect(allPicked.filter { $0.agency == "SF" }.count == 3
               && allPicked.filter { $0.agency == "CT" }.count == 1
               && allPicked.filter { $0.agency == "GG" }.count == 1,
               "All filter picks ≤3 Muni + ≤1 Caltrain + ≤1 Golden Gate")
        let muniOnly = StopMonitoringService.stopsToQuery(latitude: 37.76, longitude: -122.41,
                                                         filter: .muni, stops: mixedStops)
        expect(muniOnly.count == 4 && muniOnly.allSatisfy { $0.agency == "SF" },
               "Agency filter takes the 4 nearest stops of that agency")
        let ctOnly = StopMonitoringService.stopsToQuery(latitude: 37.76, longitude: -122.41,
                                                        filter: .caltrain, stops: mixedStops)
        expect(ctOnly.count == 1 && ctOnly.first?.id == "ct1", "Caltrain filter keeps Caltrain stops")
        expect(StopMonitoringService.stopsToQuery(latitude: 0, longitude: 0, filter: nil,
                                                  stops: mixedStops).isEmpty,
               "Outside SF coverage no stops are queried")

        // Route diversity: three Folsom stops nearer than a busy Mission stop
        // should still leave room for other streets.
        let sameStreet = [
            mkStop("f1", "SF", 37.7600, -122.4100), mkStop("f2", "SF", 37.7601, -122.4101),
            mkStop("f3", "SF", 37.7602, -122.4102),
            mkStop("15732", "SF", 37.7630, -122.4130),   // busy stop, in MuniStops.busy
            mkStop("v1", "SF", 37.7615, -122.4115)
        ]
        var named = sameStreet
        named[3] = MuniStop(id: "15732", name: "Mission St & 16th St",
                            latitude: 37.7630, longitude: -122.4130, agency: "SF")
        named[0] = MuniStop(id: "f1", name: "Folsom St & 20th St", latitude: 37.7600, longitude: -122.4100, agency: "SF")
        named[1] = MuniStop(id: "f2", name: "Folsom St & 21st St", latitude: 37.7601, longitude: -122.4101, agency: "SF")
        named[2] = MuniStop(id: "f3", name: "Folsom St & 22nd St", latitude: 37.7602, longitude: -122.4102, agency: "SF")
        named[4] = MuniStop(id: "v1", name: "Valencia St & 16th St", latitude: 37.7615, longitude: -122.4115, agency: "SF")
        let diverse = StopMonitoringService.stopsToQuery(latitude: 37.76, longitude: -122.41,
                                                         filter: nil, stops: named)
        let diverseMuni = diverse.filter { $0.agency == "SF" }
        let diverseStreets = Set(diverseMuni.map { $0.name.components(separatedBy: "&").first! })
        expect(diverseMuni.contains { $0.id == "15732" },
               "Busy stop anchors the board even when farther away")
        expect(diverseMuni.count <= 3 && diverseStreets.count == diverseMuni.count,
               "Muni picks prefer different primary streets when alternatives exist")

        let ctStop = mkStop("70012", "CT", 37.77635, -122.39494)
        let ctDecoded = try! StopMonitoringService.decodeArrivals(fixture([visit("L1")]), stop: ctStop, now: now)
        expect(ctDecoded.first?.agency == "CT", "Decoded arrivals carry the stop's agency")
        expect(ctDecoded.first?.id.hasPrefix("CT-") == true, "Arrival ids are namespaced by agency")

        // MARK: 511 service alerts

        let alertsJSON = """
        {"Header":{"GtfsRealtimeVersion":"1.0","Timestamp":0},"Entities":[
         {"Id":"a1","Alert":{"ActivePeriods":[{"Start":100,"End":200}],
           "HeaderText":{"Translations":[{"Text":"Título","Language":"es"},{"Text":"English title","Language":"en"}]},
           "DescriptionText":{"Translations":[{"Text":"  spaced   out\\nmessage  ","Language":"en"}]},
           "SeverityLevel":"WARNING","Effect":"SIGNIFICANT_DELAYS"}},
         {"Id":"a2","Alert":{"ActivePeriods":[{"Start":50,"End":90}]}},
         {"Id":"a3","Alert":{"ActivePeriods":[{"Start":300,"End":400}]}},
         {"Id":"a4","Alert":{"HeaderText":{"Translations":[{"Text":"No period","Language":"en"}]},
           "SeverityLevel":"SEVERE"}},
         {"Id":"a5","Alert":{"Effect":"NO_SERVICE","HeaderText":{"Translations":[{"Text":"Shut down","Language":"en"}]}}},
         {"Id":"a1","Alert":{"HeaderText":{"Translations":[{"Text":"dup","Language":"en"}]}}}
        ]}
        """
        let alertNow = Date(timeIntervalSince1970: 150)
        let alerts = try! TransitAlertService.decodeAlerts(alertsJSON.data(using: .utf8)!,
                                                          agency: "CT", now: alertNow)
        expect(alerts.count == 3, "Alert decoding keeps active and period-less alerts")
        expect(alerts.first?.title == "English title", "Alert picks the English translation")
        expect(alerts.first?.message == "spaced out message", "Alert message whitespace is collapsed")
        expect(alerts.first?.source == "Caltrain", "Alert source names the agency")
        expect(!alerts[0].isSevere && alerts[1].isSevere && alerts[2].isSevere,
               "Severity: SEVERE and NO_SERVICE count as severe, warnings don't")
        let bomAlerts = try! TransitAlertService.decodeAlerts(
            Data([0xEF, 0xBB, 0xBF]) + alertsJSON.data(using: .utf8)!, agency: "SF", now: alertNow)
        expect(bomAlerts.count == 3 && bomAlerts.first?.source == "Muni",
               "Alert decoding strips the BOM and labels Muni")

        // MARK: Restaurant county filter

        let countyQuery = RestaurantDBService.queryItems(latitude: 37.7599, longitude: -122.4148,
                                                         query: nil, cuisine: nil, city: nil,
                                                         county: "San Francisco")
        expect(values(countyQuery, "county") == ["eq.San Francisco"] && values(countyQuery, "lat").isEmpty
               && values(countyQuery, "city").isEmpty,
               "County filter replaces city and the bounding box")

        // MARK: Place persistence

        let saved = try! JSONEncoder().encode(Place(name: "Civic Center", subtitle: "San Francisco",
                                                    latitude: 37.7793, longitude: -122.4193))
        let restored = try! JSONDecoder().decode(Place.self, from: saved)
        expect(restored == Place(name: "Civic Center", subtitle: "San Francisco",
                                 latitude: 37.7793, longitude: -122.4193),
               "Selected place round-trips through JSON for UserDefaults persistence")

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
