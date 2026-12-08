// Services/PlaceSearchService.swift
// Looks up places by name using Apple's MKLocalSearch and maps them to our Place.
//
// Used by the location picker (and later the Explore map). Apple handles the
// request for free; there is no key. Results are biased to the Bay Area so a
// search for "Mission" finds the San Francisco one first. Closure-based, so it
// fits the same pattern as the other services (no async/await, no Combine).

import MapKit

@MainActor enum PlaceSearchService {
    /// A box around the nine-county Bay Area, used to bias search results.
    nonisolated static let bayAreaRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.8, longitude: -122.2),
        span: MKCoordinateSpan(latitudeDelta: 1.6, longitudeDelta: 1.6)
    )

    /// Searches for `query` and returns up to ten matches on the main thread.
    /// An empty query, or any failure, returns an empty list rather than an error:
    /// the picker simply shows the city list in that case.
    static func search(
        _ query: String,
        near region: MKCoordinateRegion = bayAreaRegion,
        completion: @escaping @MainActor ([Place]) -> Void
    ) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            Task { @MainActor in completion([]) }
            return
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.region = region

        let search = MKLocalSearch(request: request)
        // Capture `search` so it stays alive until the handler runs.
        search.start { @MainActor [search] response, _ in
            _ = search
            let places = (response?.mapItems ?? []).prefix(10).compactMap { Self.place(from: $0) }
            Task { @MainActor in completion(places) }
        }
    }

    /// Builds a Place from a search result, or nil if it has no usable coordinate.
    static func place(from item: MKMapItem) -> Place? {
        let coordinate = item.location.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }

        let name = [item.name, item.addressRepresentations?.cityName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Place"
        var subtitle = item.addressRepresentations?.cityName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if subtitle == name { subtitle = "" }   // don't repeat "San Francisco, San Francisco"

        return Place(
            name: name,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }
}
