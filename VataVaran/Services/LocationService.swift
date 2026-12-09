// Services/LocationService.swift
// Asks CoreLocation for the device's current spot and turns it into a Place.
//
// Needs the Info.plist key NSLocationWhenInUseUsageDescription, or the system
// prompt never appears. CoreLocation reports back through delegate methods, so
// this class keeps a strong reference to itself until the answer arrives, then
// calls `completion` on the main thread (same pattern as Services/HTTP.swift).

import CoreLocation
import MapKit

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
    private var geocoder: MKReverseGeocodingRequest?
    private var completion: (@MainActor (Result<Place, LocationError>) -> Void)?
    private var keepAlive: LocationService?   // hold ourselves up during the request
    private var timeout: DispatchWorkItem?
    private var requestID = UUID()
    private var hasRequestedFix = false

    /// Requests permission if needed, then one location fix, then a friendly name.
    func requestCurrentPlace(completion: @escaping @MainActor (Result<Place, LocationError>) -> Void) {
        guard self.completion == nil else {
            Task { @MainActor in completion(.failure(.unavailable)) }
            return
        }
        requestID = UUID()
        hasRequestedFix = false
        self.completion = completion
        self.keepAlive = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters

        // Give up after a while so the UI never spins forever (e.g. the simulator
        // has no location set, so a fix never arrives).
        let timeout = DispatchWorkItem { [weak self] in self?.finish(.failure(.unavailable)) }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: timeout)

        manager.delegate = self

        // locationManagerDidChangeAuthorization only fires when the status
        // *changes*, so act on the current status right now or the request
        // would sit until the timeout on every repeat use.
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startFix()
        case .denied, .restricted:
            finish(.failure(.denied))
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        @unknown default:
            finish(.failure(.unavailable))
        }
    }

    // MARK: Delegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startFix()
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

    /// Starts the location fix at most once per request. If CoreLocation already
    /// has a fresh, accurate fix we use it immediately instead of asking again.
    private func startFix() {
        guard !hasRequestedFix, completion != nil else { return }
        hasRequestedFix = true
        if let recent = manager.location,
           Date().timeIntervalSince(recent.timestamp) < 60,
           recent.horizontalAccuracy >= 0, recent.horizontalAccuracy <= 1000 {
            reverseGeocode(recent)
            return
        }
        manager.requestLocation()
    }

    /// Turns a raw coordinate into a neighborhood/city name when we can.
    private func reverseGeocode(_ location: CLLocation) {
        guard completion != nil, geocoder == nil else { return }
        let coordinate = location.coordinate
        let id = requestID
        guard let geocoder = MKReverseGeocodingRequest(location: location) else {
            finish(.success(Place(name: "Current location", subtitle: "",
                                  latitude: coordinate.latitude, longitude: coordinate.longitude)))
            return
        }
        self.geocoder = geocoder
        geocoder.getMapItems { [weak self] items, _ in
            guard let self, id == self.requestID else { return }
            let item = items?.first
            let neighborhood = item?.name
            let city = item?.addressRepresentations?.cityName

            // Prefer "Mission District, San Francisco"; fall back to just the city,
            // then to a plain label if the lookup gave us nothing.
            let name = neighborhood ?? city ?? "Current location"
            let subtitle = neighborhood != nil && neighborhood != city ? (city ?? "") : ""

            let place = Place(
                name: name,
                subtitle: subtitle,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            self.finish(.success(place))
        }
    }

    /// Calls the completion on the main thread exactly once, then lets go of ourselves.
    private func finish(_ result: Result<Place, LocationError>) {
        guard let callback = completion else { return }
        completion = nil
        requestID = UUID()
        timeout?.cancel()
        timeout = nil
        geocoder?.cancel()
        geocoder = nil
        manager.stopUpdatingLocation()
        // Keep the delegate assigned — it's reset on every request anyway, and
        // nil-ing it buys nothing but risk.
        keepAlive = nil
        Task { @MainActor in callback(result) }
    }
}
