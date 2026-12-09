// Views/Transit/BartSection.swift
// The "BART departures" block on the Transit screen. It loads its own data for the
// nearest station and hides itself when there's no BART nearby.

import SwiftUI

struct BartSection: View {
    let place: Place
    var refreshID: UUID?

    @State private var state: LoadState<BartDepartures?> = .loading
    @State private var loadedPlace: Place?
    @State private var loadedAt: Date = .distantPast
    @State private var requestID = UUID()

    var body: some View {
        content
            .onAppear { loadIfNeeded() }
            .onChange(of: place) { reload() }
            .onChange(of: refreshID) { reload() }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            card(BartDepartures.placeholder, redacted: true)
        case .loaded(let departures):
            if let departures, !departures.arrivals.isEmpty {
                card(departures, redacted: false)
            }
            // No nearby station (nil) or no trains: show nothing, Muni stays the focus.
        case .failed(let message):
            // Only show the error when there is a station nearby to complain about;
            // with no BART around, a failure stays hidden like an empty result.
            if BartStations.nearest(latitude: place.latitude, longitude: place.longitude) != nil {
                ErrorCard(title: "Can't load BART departures", message: message, retry: reload)
            }
        }
    }

    private func card(_ departures: BartDepartures, redacted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BART departures")
                .font(AppFont.sectionTitle)
                .foregroundStyle(Theme.ink)
            Text(departures.stationName)
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            if let station = BartStations.nearest(latitude: place.latitude, longitude: place.longitude) {
                let distance = MuniStops.haversine(place.latitude, place.longitude, station.latitude, station.longitude) / 1000
                Text("\(distance, specifier: "%.1f") km away · straight-line distance")
                    .font(AppFont.caption)
                    .foregroundStyle(Theme.muted)
            }
            VStack(spacing: 0) {
                ForEach(Array(departures.arrivals.enumerated()), id: \.element.id) { index, arrival in
                    BartDepartureRow(arrival: arrival)
                    if index < departures.arrivals.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Color.white, padding: 0)
        }
        .redacted(reason: redacted ? .placeholder : [])
    }

    // MARK: Loading

    private func loadIfNeeded() {
        if loadedPlace == place, case .loaded = state, Date().timeIntervalSince(loadedAt) < 60 { return }
        reload()
    }

    private func reload() {
        let requested = place
        let id = UUID()
        requestID = id
        if loadedPlace != requested { state = .loading }
        loadedPlace = requested
        BartService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place, id == requestID else { return }
            switch result {
            case .success(let departures):
                state = .loaded(departures)
                loadedAt = Date()
            case .failure(let error): state = .failed(APIError.message(for: error))
            }
        }
    }
}

/// One BART line row: a colored line bar, the destination, and the next-train time.
struct BartDepartureRow: View {
    let arrival: BartArrival

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: arrival.hexColor))
                .frame(width: 4, height: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(arrival.destination)
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                if arrival.delayed {
                    Text("Delayed")
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.late)
                }
            }
            Spacer()
            Text(timeText)
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(arrival.destination), \(spokenTime)")
    }

    private var timeText: String {
        arrival.nextTrain == 0 ? "Now" : "\(arrival.nextTrain) min"
    }

    private var spokenTime: String {
        arrival.nextTrain == 0 ? "leaving now" : "in \(arrival.nextTrain) minutes"
    }
}
