import SwiftUI
import MapKit

struct StopDetailView: View {
    let stop: MuniStop

    @State private var arrivals: LoadState<[TransitArrival]> = .loading
    @State private var checkedAt: Date?
    @State private var isRefreshing = false
    @State private var requestID = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(stop.name)
                    .font(AppFont.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Text("SF Muni · Stop \(stop.id)")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude),
                    latitudinalMeters: 600,
                    longitudinalMeters: 600
                ))) {
                    Marker(stop.name, systemImage: "bus", coordinate: CLLocationCoordinate2D(
                        latitude: stop.latitude, longitude: stop.longitude
                    ))
                    .tint(Theme.teal)
                }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("Map showing \(stop.name)")
                HStack {
                    Text("Departure board")
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if isRefreshing { ProgressView() }
                }
                content
                if let checkedAt {
                    Text("Checked \(checkedAt, style: .time)")
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.muted)
                }
                Text("All predictions returned by 511 for this stop, soonest first. Results are cached for 45 seconds to respect the API limit. Ghost detection is experimental and not for journey planning.")
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
            }
            .padding(20)
        }
        .background(Theme.background)
        .navigationTitle("Stop details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: reload) {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Refresh departure board")
                .disabled(isRefreshing)
            }
        }
        .onAppear {
            if checkedAt == nil { reload() }
        }
        .onChange(of: stop) {
            arrivals = .loading
            checkedAt = nil
            reload()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch arrivals {
        case .loading:
            board(TransitArrival.placeholders)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
        case .loaded(let items):
            GhostSummaryCard(arrivals: items)
            if items.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No arrivals right now")
                        .font(AppFont.rowTitle)
                        .foregroundStyle(Theme.ink)
                    Text("511 has no predictions for this stop. Service may not be running. Try refreshing later.")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else {
                board(items)
            }
        case .failed(let message):
            ErrorCard(title: "Can't load this stop", message: message, retry: reload)
        }
    }

    private func board(_ items: [TransitArrival]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, arrival in
                TransitArrivalRow(arrival: arrival)
                if index < items.count - 1 { Divider() }
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Color.white, padding: 0)
    }

    private func reload() {
        let requested = stop
        let id = UUID()
        requestID = id
        isRefreshing = true
        StopMonitoringService.fetch(stop: requested) { result in
            guard requested == stop, id == requestID else { return }
            isRefreshing = false
            switch result {
            case .success(let items):
                arrivals = .loaded(items)
                checkedAt = Date()
            case .failure(let error):
                arrivals = .failed(APIError.message(for: error))
            }
        }
    }
}
