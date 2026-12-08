// Views/Transit/ServiceAlertsView.swift
// Service alerts: BART advisories and National Weather Service alerts for the place.
// Each source is best-effort, so one failing doesn't hide the other.

import SwiftUI

struct ServiceAlertsView: View {
    let place: Place

    @State private var bart: LoadState<[TransitAlert]> = .loading
    @State private var weather: LoadState<[TransitAlert]> = .loading

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("Service alerts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadIfNeeded)
    }

    @ViewBuilder
    private var content: some View {
        let alerts = allAlerts
        if isLoading && alerts.isEmpty {
            ForEach(0..<2, id: \.self) { _ in
                alertCard(TransitAlert(id: "p", source: "BART", title: "Advisory",
                                       message: "Loading the latest service alerts…", isSevere: false))
                    .redacted(reason: .placeholder)
            }
        } else if alerts.isEmpty {
            allClear
        } else {
            ForEach(alerts) { alertCard($0) }
        }
    }

    private func alertCard(_ alert: TransitAlert) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: alert.isSevere ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(alert.isSevere ? Theme.danger : Theme.late)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Pill(text: alert.source, background: Theme.surface, foreground: Theme.muted)
                    Text(alert.title)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
                Text(alert.message)
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: alert.isSevere ? Theme.ghostBackground : Theme.surface)
        .accessibilityElement(children: .combine)
    }

    private var allClear: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 28))
                .foregroundStyle(Theme.goodText)
                .accessibilityHidden(true)
            Text("All clear")
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
            Text("No BART advisories or weather alerts for \(place.name) right now.")
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Theme.goodBackground)
    }

    // MARK: Data

    private var allAlerts: [TransitAlert] {
        loaded(bart) + loaded(weather)
    }

    private func loaded(_ state: LoadState<[TransitAlert]>) -> [TransitAlert] {
        if case .loaded(let alerts) = state { return alerts }
        return []
    }

    private var isLoading: Bool {
        if case .loading = bart { return true }
        if case .loading = weather { return true }
        return false
    }

    private func loadIfNeeded() {
        if case .loading = bart {
            BartAdvisoryService.fetch { result in
                bart = .loaded((try? result.get()) ?? [])
            }
        }
        if case .loading = weather {
            WeatherAlertService.fetch(latitude: place.latitude, longitude: place.longitude) { result in
                let mapped = ((try? result.get()) ?? []).map {
                    TransitAlert(id: $0.id, source: "Weather", title: $0.event,
                                 message: $0.headline, isSevere: $0.isSevere)
                }
                weather = .loaded(mapped)
            }
        }
    }
}
