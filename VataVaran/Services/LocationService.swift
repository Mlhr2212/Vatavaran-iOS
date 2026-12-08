// Services/LocationService.swift
// Asks CoreLocation for the device's current spot and turns it into a Place.
//
// Needs the Info.plist key NSLocationWhenInUseUsageDescription, or the system
// prompt never appears. CoreLocation reports back through delegate methods, so
// this class keeps a strong reference to itself until the answer arrives, then
// calls `completion` on the main thread (same pattern as Services/HTTP.swift).

import CoreLocation

/// What can go wrong when we ask for the current location.
nonisolated enum LocationError: Error {
    case denied        // the user said no, or location is switched off
    case unavailable   // CoreLocation could not get a fix

    /// A sentence we can show to the user.
    var message: String {
        switch self {
        case .denied:
            return "Location access is off. You can turn it on in Settings, or pick a city below."
        case .unavailable:
            return "We couldn't find your location. Try again, or pick a city below."
        }
    }
}

/// Gets one location fix and names it. Create it once, call `requestCurrentPlace`,
/// and read the result in the completion. No Combine, no async/await.
///
/// Marked `@unchecked Sendable` on purpose: CoreLocation delivers both the delegate
/// callbacks and the geocoder result on the main run loop, and we only ever drive
/// this object from the main thread, so its mutable state is never touched from two
/// places at once.
nonisolated final class LocationService: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var completion: (@MainActor (Result<Place, LocationError>) -> Void)?
    private var keepAlive: LocationService?   // hold ourselves up during the request
    private var timeout: DispatchWorkItem?

    /// Requests permission if needed, then one location fix, then a friendly name.
    func requestCurrentPlace(completion: @escaping @MainActor (Result<Place, LocationError>) -> Void) {
        self.completion = completion
        self.keepAlive = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters

        // Give up after a while so the UI never spins forever (e.g. the simulator
        // has no location set, so a fix never arrives).
        let timeout = DispatchWorkItem { [weak self] in self?.finish(.failure(.unavailable)) }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: timeout)

        // Setting the delegate makes CoreLocation report the current status through
        // locationManagerDidChangeAuthorization, which drives the rest of the flow.
        manager.delegate = self
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    // MARK: Delegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(.denied))
        case .notDetermined:
            break   // still waiting for the user to tap Allow or Don't Allow
        @unknown default:
            finish(.failure(.unavailable))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            finish(.failure(.unavailable))
            return
        }
        reverseGeocode(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(.unavailable))
    }

    // MARK: Helpers

    /// Turns a raw coordinate into a neighborhood/city name when we can.
    private func reverseGeocode(_ location: CLLocation) {
        let coordinate = location.coordinate
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            let placemark = placemarks?.first
            let neighborhood = placemark?.subLocality
            let city = placemark?.locality

            // Prefer "Mission District, San Francisco"; fall back to just the city,
            // then to a plain label if the lookup gave us nothing.
            let name = neighborhood ?? city ?? "Current location"
            let subtitle = neighborhood != nil ? (city ?? "") : ""

            let place = Place(
                name: name,
                subtitle: subtitle,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            self?.finish(.success(place))
        }
    }

    /// Calls the completion on the main thread exactly once, then lets go of ourselves.
    private func finish(_ result: Result<Place, LocationError>) {
        guard let callback = completion else { return }
        completion = nil
        timeout?.cancel()
        timeout = nil
        geocoder.cancelGeocode()
        keepAlive = nil
        Task { @MainActor in callback(result) }
    }
}
