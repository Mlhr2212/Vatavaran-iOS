// Services/RestaurantDBService.swift
// Finds restaurants in our own OpenStreetMap-derived Supabase table instead of
// Apple Maps. Supports cuisine, city and name filters that MapKit can't do.
// Falls back to RestaurantSearchService when Supabase isn't configured.

import Foundation

nonisolated enum RestaurantDBService {

    /// One row of public.restaurants, matching the migration schema.
    struct Row: Decodable {
        let id: String
        let name: String?
        let cuisine: String?
        let lat: Double?
        let lng: Double?
        let housenumber: String?
        let street: String?
        let city: String?
        let phone: String?
        let website: String?
        let opening_hours: String?
    }

    /// Restaurants near a point, or in a named city, optionally filtered by
    /// cuisine and/or a name fragment. Sorted by distance from the point.
    static func fetch(
        latitude: Double,
        longitude: Double,
        query: String? = nil,
        cuisine: String? = nil,
        city: String? = nil,
        county: String? = nil,
        completion: @escaping @MainActor (Result<[Restaurant], Error>) -> Void
    ) {
        do {
            let request = try SupabaseService.request(
                "/rest/v1/restaurants",
                query: queryItems(latitude: latitude, longitude: longitude,
                                  query: query, cuisine: cuisine, city: city, county: county)
            )
            HTTP.send(request) { result in
                completion(result.flatMap { data in
                    guard let rows = try? JSONDecoder().decode([Row].self, from: data) else {
                        return .failure(APIError.decoding)
                    }
                    let restaurants = rows.compactMap { restaurant(from: $0) }
                    return .success(restaurants)
                })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }

    /// The PostgREST query for a fetch. With a city we filter `city=ilike.<city>`
    /// and skip the bounding box; without one we bound to ±3 km of the point
    /// (±15 km while searching by name, since a typed place may be farther).
    static func queryItems(
        latitude: Double,
        longitude: Double,
        query: String?,
        cuisine: String?,
        city: String?,
        county: String? = nil
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "select", value: "id,name,cuisine,lat,lng,housenumber,street,city,phone,website,opening_hours")
        ]
        let trimmedCity = clean(city)
        let trimmedCounty = clean(county)
        let trimmedQuery = clean(query)
        if let trimmedCounty {
            // The county column is filled for every row — complete coverage.
            items.append(URLQueryItem(name: "county", value: "eq.\(trimmedCounty)"))
        } else if let trimmedCity {
            items.append(URLQueryItem(name: "city", value: "ilike.\(trimmedCity)"))
        } else {
            // ~111 km per degree of latitude; longitude shrinks with latitude.
            let radiusKm: Double = trimmedQuery != nil ? 15 : 3
            let deltaLat = radiusKm / 111.0
            let deltaLng = radiusKm / max(20, 111.0 * cos(latitude * .pi / 180))
            items.append(URLQueryItem(name: "lat", value: "gte.\(latitude - deltaLat)"))
            items.append(URLQueryItem(name: "lat", value: "lte.\(latitude + deltaLat)"))
            items.append(URLQueryItem(name: "lng", value: "gte.\(longitude - deltaLng)"))
            items.append(URLQueryItem(name: "lng", value: "lte.\(longitude + deltaLng)"))
        }
        if let cuisine = clean(cuisine) {
            items.append(URLQueryItem(name: "cuisine", value: "ilike.*\(cuisine)*"))
        }
        if let trimmedQuery {
            items.append(URLQueryItem(name: "name", value: "ilike.*\(trimmedQuery)*"))
        }
        items.append(URLQueryItem(name: "limit", value: "300"))
        return items
    }

    /// Turns a database row into our Restaurant model, or nil when it has no
    /// usable name or coordinates.
    static func restaurant(from row: Row) -> Restaurant? {
        guard let name = clean(row.name),
              let lat = row.lat, let lng = row.lng else { return nil }
        var restaurant = Restaurant(
            id: row.id,
            name: name,
            category: prettyCategory(row.cuisine),
            latitude: lat,
            longitude: lng,
            address: address(row),
            phone: clean(row.phone),
            website: website(row.website)
        )
        restaurant.openingHours = clean(row.opening_hours)
        return restaurant
    }

    /// "mexican;tacos" → "Mexican", "ice_cream" → "Ice cream".
    private static func prettyCategory(_ cuisine: String?) -> String? {
        guard let first = clean(cuisine)?.split(separator: ";").first else { return nil }
        let words = String(first).replacingOccurrences(of: "_", with: " ")
        guard let initial = words.first else { return nil }
        return initial.uppercased() + words.dropFirst()
    }

    /// "2640 Mission St, San Francisco" from whichever parts exist.
    private static func address(_ row: Row) -> String? {
        var streetLine = [clean(row.housenumber), clean(row.street)]
            .compactMap { $0 }
            .joined(separator: " ")
        if streetLine.isEmpty { streetLine = "" }
        let parts = [streetLine.isEmpty ? nil : streetLine, clean(row.city)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// Prefixes https:// when the value has no scheme; nil for unusable values.
    private static func website(_ raw: String?) -> URL? {
        guard let text = clean(raw) else { return nil }
        let candidate = text.contains("://") ? text : "https://\(text)"
        guard let url = URL(string: candidate), url.host != nil else { return nil }
        return url
    }

    /// Trims whitespace and removes PostgREST-special characters (* , ( )) so
    /// user input can't break the ilike filter syntax.
    private static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        var cleaned = ""
        for character in value {
            if character == "*" || character == "," || character == "(" || character == ")" { continue }
            cleaned.append(character)
        }
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
