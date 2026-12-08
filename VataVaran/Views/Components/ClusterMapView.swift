// Views/Components/ClusterMapView.swift
// One reusable map for the whole app. SwiftUI's Map doesn't cluster, so we wrap
// MKMapView and get clustering, a user-location dot, and tappable callouts.
//
// Used by the Restaurants map and the Explore map. Callers pass simple MapPin
// values and get back the id of whatever the user taps.

import SwiftUI
import MapKit

/// A plain description of one point on the map. No MapKit types leak to callers.
nonisolated struct MapPin: Identifiable, Equatable {
    let id: String
    let latitude: Double
    let longitude: Double
    let title: String
    let subtitle: String?
    let hexColor: String        // marker tint, e.g. Theme.accent as hex
    let systemImage: String     // glyph inside the marker
    let clusterID: String?      // pins sharing this id cluster together; nil = never cluster

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct ClusterMapView: UIViewRepresentable {
    let pins: [MapPin]
    let center: CLLocationCoordinate2D
    var spanMeters: CLLocationDistance = 3000
    var showsUserLocation: Bool = true
    var onSelect: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = showsUserLocation
        map.isZoomEnabled = true
        map.isScrollEnabled = true
        map.isPitchEnabled = true
        map.isRotateEnabled = true
        map.pointOfInterestFilter = .excludingAll      // show only our pins, not Apple's
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: Coordinator.pinID)
        map.register(MKMarkerAnnotationView.self,
                     forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier)
        map.setRegion(region(for: center), animated: false)
        context.coordinator.lastCenter = center
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self

        // Only rebuild pins when the set actually changed (SwiftUI calls this often).
        if pins != context.coordinator.shownPins {
            map.removeAnnotations(map.annotations.filter { !($0 is MKUserLocation) })
            map.addAnnotations(pins.map { PinAnnotation($0) })
            context.coordinator.shownPins = pins
        }

        // Recenter only when the place actually moved, so we don't fight the user.
        if !context.coordinator.lastCenter.isClose(to: center) {
            map.setRegion(region(for: center), animated: true)
            context.coordinator.lastCenter = center
        }
    }

    private func region(for center: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(center: center, latitudinalMeters: spanMeters, longitudinalMeters: spanMeters)
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate {
        static let pinID = "pin"
        var parent: ClusterMapView
        var lastCenter = CLLocationCoordinate2D()
        var shownPins: [MapPin] = []

        init(_ parent: ClusterMapView) { self.parent = parent }

        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }    // keep the default blue dot

            if let cluster = annotation as? MKClusterAnnotation {
                let view = mapView.dequeueReusableAnnotationView(
                    withIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier, for: cluster
                ) as? MKMarkerAnnotationView
                view?.markerTintColor = UIColor(Theme.accent)
                view?.glyphText = "\(cluster.memberAnnotations.count)"
                return view
            }

            guard let pin = annotation as? PinAnnotation else { return nil }
            let view = mapView.dequeueReusableAnnotationView(
                withIdentifier: Coordinator.pinID, for: pin
            ) as? MKMarkerAnnotationView
            view?.clusteringIdentifier = pin.pin.clusterID
            view?.markerTintColor = UIColor(Color(hex: pin.pin.hexColor))
            view?.glyphImage = UIImage(systemName: pin.pin.systemImage)
            view?.canShowCallout = true
            view?.rightCalloutAccessoryView = UIButton(type: .detailDisclosure)
            return view
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let cluster = view.annotation as? MKClusterAnnotation else { return }
            mapView.showAnnotations(cluster.memberAnnotations, animated: true)
            mapView.deselectAnnotation(cluster, animated: false)
        }

        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
            if let pin = (view.annotation as? PinAnnotation)?.pin {
                parent.onSelect(pin.id)
            }
        }
    }
}

/// MapKit annotation that carries one MapPin.
private final class PinAnnotation: NSObject, MKAnnotation {
    let pin: MapPin
    init(_ pin: MapPin) { self.pin = pin }
    nonisolated var coordinate: CLLocationCoordinate2D { pin.coordinate }
    nonisolated var title: String? { pin.title }
    nonisolated var subtitle: String? { pin.subtitle }
}

private extension CLLocationCoordinate2D {
    /// Within ~100 m, used to avoid needless recentering.
    func isClose(to other: CLLocationCoordinate2D) -> Bool {
        abs(latitude - other.latitude) < 0.001 && abs(longitude - other.longitude) < 0.001
    }
}
