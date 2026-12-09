// Views/Explore/ExploreView.swift
// The Explore tab: a Bay Area map with layer chips (restaurants or transit), quick
// city shortcuts, and a bottom summary with weather, air quality and the vibe score.

import SwiftUI
import CoreLocation

struct ExploreView: View {
    @Binding var place: Place

    private enum Layer: CaseIterable { case restaurants, transit }

    @State private var activeLayer: Layer = .restaurants
    @State private var restaurants: [Restaurant] = []
    @State private var weather: WeatherSnapshot?
    @State private var air: AirQualitySnapshot?
    @State private var arrivals: [TransitArrival] = []
    @State private var vibe: VibeScore?

    @State private var weatherFailed = false
    @State private var airFailed = false
    @State private var layerNotice: String?

    @State private var selectedRestaurant: Restaurant?
    @State private var showVibe = false
    @State private var loadedPlace: Place?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ClusterMapView(pins: pins, center: place.coordinate, spanMeters: 4000) { handleSelect($0) }
                    .ignoresSafeArea()
                topControls
            }
            .safeAreaInset(edge: .bottom) {
                ExploreSummaryCard(place: place, weather: weather, air: air, vibe: vibe,
                                   weatherFailed: weatherFailed, airFailed: airFailed,
                                   onRetry: reload) {
                    showVibe = true
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedRestaurant) { RestaurantDetailView(restaurant: $0) }
            .navigationDestination(isPresented: $showVibe) {
                if let vibe { VibeDetailView(vibe: vibe, place: place) }
            }
            .onAppear { loadIfNeeded() }
            .onChange(of: place) { reload() }
        }
        .tint(Theme.link)
    }

    // MARK: Floating controls

    private var topControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                LocationButton(place: $place)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())

            HStack(spacing: 8) {
                layerChip(.restaurants, "Restaurants", "fork.knife")
                layerChip(.transit, "Transit", "tram")
                Spacer()
            }

            if let layerNotice {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Theme.danger)
                    Text(layerNotice)
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button { self.layerNotice = nil } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .accessibilityLabel("Dismiss")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BayAreaCity.all, id: \.self) { city in
                        cityChip(city)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func layerChip(_ layer: Layer, _ title: String, _ icon: String) -> some View {
        let selected = activeLayer == layer
        return Button { activeLayer = layer } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
            }
            .font(AppFont.caption.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .background(selected ? Theme.accent : Color.white, in: Capsule())
            .overlay(Capsule().stroke(Theme.divider, lineWidth: selected ? 0 : 0.5))
        }
        .buttonStyle(.plain)
    }

    private func cityChip(_ city: Place) -> some View {
        let current = city.name == place.name
        return Button { place = city } label: {
            Text(city.name)
                .font(AppFont.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(current ? Color.white : Theme.ink)
                .background(current ? Theme.ink : Color.white, in: Capsule())
                .overlay(Capsule().stroke(Theme.divider, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: Pins

    private var pins: [MapPin] {
        switch activeLayer {
        case .restaurants:
            return restaurants.map {
                MapPin(id: $0.id, latitude: $0.latitude, longitude: $0.longitude,
                       title: $0.name, subtitle: $0.category,
                       hexColor: "C74D29", systemImage: "fork.knife", clusterID: "restaurant")
            }
        case .transit:
            let muni = MuniStops.within(latitude: place.latitude, longitude: place.longitude, radiusMeters: 1500)
                .prefix(60)   // thousands of stops in SF now — cap the pin count
                .map {
                MapPin(id: "\($0.agency)-\($0.id)", latitude: $0.latitude, longitude: $0.longitude,
                       title: $0.name,
                       subtitle: "\(TransitAgency(rawValue: $0.agency)?.displayName ?? $0.agency) stop",
                       hexColor: "133C50", systemImage: "bus", clusterID: "transit")
            }
            let bart = nearbyBartStations().map {
                MapPin(id: "bart-\($0.abbr)", latitude: $0.latitude, longitude: $0.longitude,
                       title: $0.name, subtitle: "BART station",
                       hexColor: "1C5D99", systemImage: "tram", clusterID: "bart")
            }
            return muni + bart
        }
    }

    private func nearbyBartStations() -> [BartStation] {
        let here = CLLocation(latitude: place.latitude, longitude: place.longitude)
        return BartStations.all.filter {
            here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) <= 5000
        }
    }

    private func handleSelect(_ id: String) {
        // Only restaurant pins have a detail screen; transit pins just show their callout.
        if let restaurant = restaurants.first(where: { $0.id == id }) {
            selectedRestaurant = restaurant
        }
    }

    // MARK: Loading

    private func loadIfNeeded() {
        if loadedPlace != place { reload() }
    }

    private func reload() {
        let requested = place
        loadedPlace = requested
        restaurants = []
        weather = nil
        air = nil
        arrivals = []
        vibe = nil
        weatherFailed = false
        airFailed = false
        layerNotice = nil

        RestaurantSearchService.nearby(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let items):
                restaurants = items
            case .failure(let error):
                layerNotice = "Restaurant layer: \(APIError.message(for: error))"
            }
        }
        WeatherService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let snapshot):
                weather = snapshot
                recomputeVibe()
            case .failure:
                weatherFailed = true
            }
        }
        AirQualityService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let snapshot):
                air = snapshot
            case .failure:
                airFailed = true
            }
        }
        StopMonitoringService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let items):
                arrivals = items
                recomputeVibe()
            case .failure(let error):
                // Only mention it when transit is the visible layer — the summary
                // already reports weather failures and empty arrivals are normal.
                if activeLayer == .transit {
                    layerNotice = "Transit layer: \(APIError.message(for: error))"
                }
            }
        }
    }

    /// Recomputes the vibe once we at least have weather (transit folds in when it arrives).
    private func recomputeVibe() {
        guard weather != nil else { return }
        vibe = VibeScore.make(weather: weather, arrivals: arrivals)
    }
}
