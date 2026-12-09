// Views/Transit/TransitView.swift
// The Transit tab: live SF Muni arrivals near the selected place, with ghost-bus
// detection. BART, service alerts and the stop detail screen come in later steps.

import SwiftUI

struct TransitView: View {
    @Binding var place: Place
    @Binding var session: AuthSession?

    /// Which agency's arrivals to show. BART isn't a 511 agency here — it gets
    /// its own section, so "BART" means "only the BART section".
    private enum Filter: String, CaseIterable {
        case all = "All", muni, caltrain, goldenGate, bart = "BART"

        var agency: TransitAgency? {
            switch self {
            case .muni: return .muni
            case .caltrain: return .caltrain
            case .goldenGate: return .goldenGate
            default: return nil
            }
        }

        var title: String {
            switch self {
            case .all: return "All"
            case .muni: return "Muni"
            case .caltrain: return "Caltrain"
            case .goldenGate: return "Golden Gate"
            case .bart: return "BART"
            }
        }
    }

    @State private var filter: Filter = .all

    @State private var arrivals: LoadState<[TransitArrival]> = .loading
    @State private var loadedPlace: Place?
    @State private var loadedAt: Date = .distantPast
    @State private var showAlerts = false
    @State private var showAccount = false
    @State private var showReport = false
    @State private var requestID = UUID()
    @State private var refreshID = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    filterChips
                    if filter != .bart { content }
                    if filter == .all || filter == .bart {
                        BartSection(place: place, refreshID: refreshID)
                    }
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
            .sheet(isPresented: $showAccount) {
                AccountView(session: $session)
            }
            .sheet(isPresented: $showReport) {
                ReportGhostView(session: $session, stop: nearestStop,
                                routes: reportRoutes, onSubmitted: refreshCounts)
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
                RoundIconButton(systemName: session == nil ? "person.crop.circle" : "person.crop.circle.fill",
                                label: "Account") { showAccount = true }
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

    /// Agency filter chips: All, Muni, Caltrain, Golden Gate, BART.
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { option in
                    let selected = filter == option
                    Button { filter = option; reload() } label: {
                        Text(option.title)
                            .font(AppFont.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .foregroundStyle(selected ? Color.white : Theme.ink)
                            .background(selected ? Theme.ink : Theme.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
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
            GhostSummaryCard(arrivals: items, onReport: { showReport = true })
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
                    if let stop = MuniStops.all.first(where: { $0.id == arrival.stopCode && $0.agency == arrival.agency }) {
                        NavigationLink {
                            StopDetailView(stop: stop, session: $session)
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
                 ? "No arrivals are predicted near \(place.name) at the moment. Tap Refresh to check again."
                 : "Arrivals cover every SF Muni stop plus Caltrain and Golden Gate Transit stops in San Francisco. BART departures appear separately when a station is within 4 km.")
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var sourceNote: some View {
        Text("Live arrivals for every SF Muni stop plus Caltrain and Golden Gate Transit stops in San Francisco, and BART stations across the Bay Area. Other Bay Area bus agencies aren't included. Ghost detection is experimental and not for journey planning.")
            .font(AppFont.tiny)
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
    }

    /// The closest built-in Muni stop to the current place, for the section subtitle.
    private var nearestStopName: String? {
        nearestStop?.name
    }

    private var nearestStop: MuniStop? {
        MuniStops.within(latitude: place.latitude, longitude: place.longitude, radiusMeters: 1200).first
    }

    /// Routes the rider can pick in the report sheet: current arrivals first.
    private var reportRoutes: [String] {
        var routes: [String] = []
        if case .loaded(let items) = arrivals {
            for arrival in items where !routes.contains(arrival.routeShortName) {
                routes.append(arrival.routeShortName)
            }
        }
        return routes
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

        StopMonitoringService.fetch(latitude: requested.latitude, longitude: requested.longitude,
                                    filter: filter.agency) { result in
            guard requested == place, id == requestID else { return }   // the place changed mid-request; ignore
            switch result {
            case .success(let items):
                arrivals = .loaded(items)
                loadedAt = Date()
                refreshCounts()
            case .failure(let error):
                arrivals = .failed(APIError.message(for: error))
            }
        }
    }

    /// Merges community ghost-report counts into the loaded arrivals.
    /// A failure here stays silent — arrivals are the important part.
    private func refreshCounts() {
        GhostReportService.counts { result in
            guard case .success(let counts) = result, !counts.isEmpty,
                  case .loaded(let current) = arrivals else { return }
            arrivals = .loaded(current.map { $0.withGhostReports(counts) })
        }
    }
}
