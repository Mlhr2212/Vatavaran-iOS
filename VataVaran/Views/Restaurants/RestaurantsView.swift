// Views/Restaurants/RestaurantsView.swift
// The Restaurants tab: nearby places to eat from Apple Maps, shown as a list or a
// full map you can pan. Tap one for details and map links. No ratings or reviews.

import SwiftUI

struct RestaurantsView: View {
    @Binding var place: Place

    private enum Mode: String, CaseIterable { case list = "List", map = "Map" }

    @State private var restaurants: LoadState<[Restaurant]> = .loading
    @State private var query = ""
    @State private var mode: Mode = .list
    @State private var selected: Restaurant?
    @State private var loadedPlace: Place?
    @State private var requestID = UUID()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    searchField
                    Picker("View", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                content
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selected) { RestaurantDetailView(restaurant: $0) }
            .onAppear { loadIfNeeded() }
            .onChange(of: place) { loadNearby() }
        }
        .tint(Theme.link)
    }

    // MARK: Header + search

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Restaurants")
                .font(AppFont.pageTitle)
                .foregroundStyle(Theme.ink)
            LocationButton(place: $place)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.muted)
            TextField("Search restaurants", text: $query)
                .font(AppFont.body)
                .submitLabel(.search)
                .onSubmit { runSearch() }
            if !query.isEmpty {
                Button {
                    query = ""
                    loadNearby()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch restaurants {
        case .loading:
            listView(Restaurant.placeholders).redacted(reason: .placeholder)
        case .loaded(let items):
            if items.isEmpty {
                emptyState
            } else if mode == .map {
                mapView(items)
            } else {
                listView(items)
            }
        case .failed(let message):
            ScrollView {
                ErrorCard(title: "Can't load restaurants", message: message, retry: reload)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }
        }
    }

    private func mapView(_ items: [Restaurant]) -> some View {
        ClusterMapView(
            pins: items.map { pin(for: $0) },
            center: place.coordinate,
            spanMeters: 4000
        ) { id in
            selected = items.first { $0.id == id }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func pin(for restaurant: Restaurant) -> MapPin {
        MapPin(
            id: restaurant.id,
            latitude: restaurant.latitude,
            longitude: restaurant.longitude,
            title: restaurant.name,
            subtitle: restaurant.category,
            hexColor: "C74D29",
            systemImage: "fork.knife",
            clusterID: "restaurant"
        )
    }

    private func listView(_ items: [Restaurant]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, restaurant in
                    Button { selected = restaurant } label: {
                        RestaurantRow(restaurant: restaurant, place: place)
                    }
                    .buttonStyle(.plain)
                    if index < items.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Color.white, padding: 0)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("No restaurants found")
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                Text("Nothing came back for \(place.name). Try a different search or location.")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    // MARK: Loading

    private func loadIfNeeded() {
        if loadedPlace == place, case .loaded = restaurants { return }
        loadNearby()
    }

    private func reload() {
        query.isEmpty ? loadNearby() : runSearch()
    }

    private func loadNearby() {
        query = ""
        runSearch()
    }

    private func runSearch() {
        let requested = place
        let id = UUID()
        requestID = id
        restaurants = .loading
        loadedPlace = requested
        RestaurantSearchService.search(query, latitude: requested.latitude, longitude: requested.longitude) {
            handle($0, requested, id)
        }
    }

    private func handle(_ result: Result<[Restaurant], Error>, _ requested: Place, _ id: UUID) {
        guard requested == place, id == requestID else { return }
        switch result {
        case .success(let items):
            restaurants = .loaded(items.sorted { $0.distance(from: requested) < $1.distance(from: requested) })
        case .failure(let error):
            restaurants = .failed(APIError.message(for: error))
        }
    }
}
