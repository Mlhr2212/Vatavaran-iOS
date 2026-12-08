// Views/Transit/TransitView.swift
// The Transit tab: live SF Muni arrivals near the selected place, with ghost-bus
// detection. BART, service alerts and the stop detail screen come in later steps.

import SwiftUI

struct TransitView: View {
    @Binding var place: Place

    @State private var arrivals: LoadState<[TransitArrival]> = .loading
    @State private var loadedPlace: Place?
    @State private var loadedAt: Date = .distantPast
    @State private var showAlerts = false
    @State private var requestID = UUID()
    @State private var refreshID = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    content
                    BartSection(place: place, refreshID: refreshID)
                    sourceNote
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showAlerts) {
                ServiceAlertsView(place: place)
            }
            .onAppear { loadIfNeeded() }
            .onChange(of: place) { reload() }
        }
        .tint(Theme.link)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text("Transit")
                    .font(AppFont.pageTitle)
                    .foregroundStyle(Theme.ink)
                Spacer()
                RoundIconButton(systemName: "bell", label: "Service alerts") { showAlerts = true }
                RoundIconButton(systemName: "arrow.clockwise", label: "Refresh", action: reload)
            }
            HStack {
                LocationButton(place: $place)
                Spacer()
                updatedLabel
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var updatedLabel: some View {
        switch arrivals {
        case .loaded:
            Text("Updated \(loadedAt, style: .time)")
        case .loading:
            Text("Updating…")
        case .failed:
            Text("Update unavailable")
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch arrivals {
        case .loading:
            arrivalsCard(title: "Nearby arrivals", subtitle: nil, items: TransitArrival.placeholders)
                .redacted(reason: .placeholder)
        case .loaded(let items):
            GhostSummaryCard(arrivals: items)
            if items.isEmpty {
                emptyCard
            } else {
                arrivalsCard(title: "Near \(place.name)", subtitle: nearestStopName, items: items)
            }
        case .failed(let message):
            ErrorCard(title: "Can't load arrivals", message: message, retry: reload)
        }
    }

    private func arrivalsCard(title: String, subtitle: String?, items: [TransitArrival]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppFont.sectionTitle)
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
            }
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, arrival in
                    if let stop = MuniStops.all.first(where: { $0.id == arrival.stopCode }) {
                        NavigationLink {
                            StopDetailView(stop: stop)
                        } label: {
                            HStack(spacing: 8) {
                                TransitArrivalRow(arrival: arrival)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows the full departure board for \(stop.name)")
                    } else {
                        TransitArrivalRow(arrival: arrival)
                    }
                    if index < items.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Color.white, padding: 0)
        }
    }

    private var emptyCard: some View {
        // Two different "empty" cases: no stops near the place at all, versus stops
        // nearby that simply have no predicted arrivals at the moment.
        let hasNearbyStop = nearestStopName != nil
        return VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "bus")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(hasNearbyStop ? "No arrivals right now" : "No nearby stops")
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
            Text(hasNearbyStop
                 ? "No Muni arrivals are predicted near \(place.name) at the moment. Tap Refresh to check again."
                 : "Muni arrivals cover selected San Francisco stops only. BART departures appear separately when a station is within 4 km.")
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var sourceNote: some View {
        Text("Coverage: selected SF Muni stops via 511 and BART stations within 4 km. Other Bay Area bus agencies are not included. Ghost detection is experimental and not for journey planning.")
            .font(AppFont.tiny)
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
    }

    /// The closest built-in Muni stop to the current place, for the section subtitle.
    private var nearestStopName: String? {
        MuniStops.within(latitude: place.latitude, longitude: place.longitude, radiusMeters: 1200).first?.name
    }

    // MARK: Loading

    private func loadIfNeeded() {
        if loadedPlace == place, case .loaded = arrivals,
           Date().timeIntervalSince(loadedAt) < 60 {
            return
        }
        reload()
    }

    private func reload() {
        let requested = place
        let id = UUID()
        requestID = id
        refreshID = id
        if loadedPlace != requested {
            arrivals = .loading
        }
        loadedPlace = requested

        StopMonitoringService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, id == requestID else { return }   // the place changed mid-request; ignore
            switch result {
            case .success(let items):
                arrivals = .loaded(items)
                loadedAt = Date()
            case .failure(let error):
                arrivals = .failed(APIError.message(for: error))
            }
        }
    }
}
