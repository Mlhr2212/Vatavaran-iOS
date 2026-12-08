// Services/RestaurantSearchService.swift
// Finds restaurants near a place using Apple's MapKit (keyless, no backend).
//
// Two modes: a category sweep of nearby food spots (restaurants, cafes, bakeries…)
// and a name search. Both return [Restaurant] on the main thread. When we later
// have the OpenStreetMap/Supabase dataset, only this file changes — the UI stays.

import MapKit

@MainActor enum RestaurantSearchService {
    /// Nearby places to eat. We search the natural-language term "restaurants" around
    /// the point. (Apple's category filter / points-of-interest request return nothing
    /// in practice, so we rely on the text query, which is reliable.)
    static func nearby(
        latitude: Double,
        longitude: Double,
        radiusMeters: CLLocationDistance = 4000,
        completion: @escaping @MainActor (Result<[Restaurant], Error>) -> Void
    ) {
        run(term: "restaurants", latitude: latitude, longitude: longitude,
            spanMeters: radiusMeters * 2, completion: completion)
    }

    /// Food spots matching a typed query (e.g. "pizza"), biased to the area around a
    /// point. An empty query falls back to the nearby list.
    static func search(
        _ query: String,
        latitude: Double,
        longitude: Double,
        completion: @escaping @MainActor (Result<[Restaurant], Error>) -> Void
    ) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            nearby(latitude: latitude, longitude: longitude, completion: completion)
            return
        }
        run(term: trimmed, latitude: latitude, longitude: longitude,
            spanMeters: 8000, completion: completion)
    }

    private static func run(
        term: String,
        latitude: Double,
        longitude: Double,
        spanMeters: CLLocationDistance,
        completion: @escaping @MainActor (Result<[Restaurant], Error>) -> Void
    ) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        request.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            latitudinalMeters: spanMeters,
            longitudinalMeters: spanMeters
        )
        request.resultTypes = .pointOfInterest
        run(MKLocalSearch(request: request), completion: completion)
    }

    // MARK: Shared

    private static func run(
        _ search: MKLocalSearch,
        completion: @escaping @MainActor (Result<[Restaurant], Error>) -> Void
    ) {
        // Capture `search` so it lives until the handler runs.
        search.start { @MainActor [search] response, error in
            _ = search
            if let error {
                Task { @MainActor in completion(.failure(error)) }
                return
            }
            let restaurants = (response?.mapItems ?? []).compactMap { restaurant(from: $0) }
            Task { @MainActor in completion(.success(restaurants)) }
        }
    }

    static func restaurant(from item: MKMapItem) -> Restaurant? {
        let coordinate = item.location.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate),
              let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else { return nil }
        return Restaurant(
            id: "\(name)|\(coordinate.latitude)|\(coordinate.longitude)",
            name: name,
            category: label(for: item.pointOfInterestCategory),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            address: item.address?.fullAddress,
            phone: item.phoneNumber,
            website: item.url
        )
    }

    /// Turns Apple's POI category into a short, friendly word for the UI.
    private static func label(for category: MKPointOfInterestCategory?) -> String? {
        switch category {
        case .some(.restaurant): return "Restaurant"
        case .some(.cafe):       return "Café"
        case .some(.bakery):     return "Bakery"
        case .some(.brewery):    return "Brewery"
        case .some(.distillery): return "Distillery"
        case .some(.foodMarket): return "Food market"
        case .some(.winery):     return "Winery"
        default:                 return nil
        }
    }
}
