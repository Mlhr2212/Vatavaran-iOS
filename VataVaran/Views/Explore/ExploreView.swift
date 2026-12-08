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
                ExploreSummaryCard(place: place, weather: weather, air: air, vibe: vibe) {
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
            let muni = MuniStops.within(latitude: place.latitude, longitude: place.longitude, radiusMeters: 1500).map {
                MapPin(id: "muni-\($0.id)", latitude: $0.latitude, longitude: $0.longitude,
                       title: $0.name, subtitle: "Muni stop",
                       hexColor: "133C50", systemImage: "bus", clusterID: "muni")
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

        RestaurantSearchService.nearby(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, case .success(let items) = result else { return }
            restaurants = items
        }
        WeatherService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, case .success(let snapshot) = result else { return }
            weather = snapshot
            recomputeVibe()
        }
        AirQualityService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, case .success(let snapshot) = result else { return }
            air = snapshot
        }
        StopMonitoringService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, case .success(let items) = result else { return }
            arrivals = items
            recomputeVibe()
        }
    }

    /// Recomputes the vibe once we at least have weather (transit folds in when it arrives).
    private func recomputeVibe() {
        guard weather != nil else { return }
        vibe = VibeScore.make(weather: weather, arrivals: arrivals)
    }
}
