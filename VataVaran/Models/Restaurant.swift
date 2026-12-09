// Models/Restaurant.swift
// A place to eat, mapped from an Apple Maps point of interest.
//
// We never show ratings or reviews in the app (course rule). The detail screen
// only links out: "Open in Apple Maps" and "See reviews on Google".

import Foundation
import CoreLocation

struct Restaurant: Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let category: String?        // friendly label like "Café", when Apple gives one
    let latitude: Double
    let longitude: Double
    let address: String?
    let phone: String?
    let website: URL?
    var openingHours: String? = nil    // OpenStreetMap opening_hours, e.g. "Mo-Su 09:00-22:00"

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Straight-line distance in meters from a point (used to show "0.3 mi away").
    func distance(from place: Place) -> CLLocationDistance {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
    }

    /// Opens this place in Apple Maps.
    var appleMapsURL: URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [
            URLQueryItem(name: "q", value: name),
            URLQueryItem(name: "ll", value: "\(latitude),\(longitude)")
        ]
        return components?.url
    }

    /// Google Maps search for this place, where its reviews live. We never pull or
    /// show that data in the app; we just send the user there.
    var googleMapsURL: URL? {
        let query = [name, address].compactMap { $0 }.joined(separator: " ")
        var components = URLComponents(string: "https://www.google.com/maps/search/")
        components?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: query)
        ]
        return components?.url
    }

    /// A phone link (tel:) with non-dialable characters stripped.
    var telURL: URL? {
        guard let phone else { return nil }
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "tel://\(digits)")
    }

    /// Gray rows shown (blurred) while the real list loads.
    static let placeholders: [Restaurant] = (0..<5).map { i in
        Restaurant(
            id: "placeholder-\(i)",
            name: "Restaurant name",
            category: "Restaurant",
            latitude: 37.7599,
            longitude: -122.4148,
            address: "123 Example St, San Francisco",
            phone: nil,
            website: nil
        )
    }
}
