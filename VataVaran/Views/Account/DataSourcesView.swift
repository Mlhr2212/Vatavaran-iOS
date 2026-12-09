// Views/Account/DataSourcesView.swift
// Credits for the data and APIs the app uses. Required attribution lives here.

import SwiftUI

struct DataSourcesView: View {
    private struct Source: Identifiable {
        let id = UUID()
        let name: String
        let use: String
        let license: String
    }

    private let sources: [Source] = [
        Source(name: "Apple Maps (MapKit)", use: "Maps and restaurant search", license: "© Apple and its data providers"),
        Source(name: "OpenStreetMap", use: "Restaurant listings, cuisine and hours", license: "© OpenStreetMap contributors (ODbL)"),
        Source(name: "Supabase", use: "Accounts and community ghost reports", license: "Hosted by Vatavaran"),
        Source(name: "Open-Meteo", use: "Weather and US air quality", license: "CC BY 4.0"),
        Source(name: "511 SF Bay", use: "Muni, Caltrain and Golden Gate arrivals and alerts", license: "511 SF Bay Open Data"),
        Source(name: "BART API", use: "Train departures and advisories", license: "BART public API"),
        Source(name: "National Weather Service", use: "Weather alerts", license: "US government, public domain")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Vatavaran brings together free, public data. Thank you to everyone who keeps it open.")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)

                VStack(spacing: 0) {
                    ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                        row(source)
                        if index < sources.count - 1 { Divider() }
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(fill: Color.white, padding: 0)

                Text("Reviews and ratings are never shown in the app. Restaurant detail links out to Google Maps and Apple Maps instead.")
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("Data sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ source: Source) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(source.name)
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
            Text(source.use)
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            Text(source.license)
                .font(AppFont.tiny)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { DataSourcesView() }
}
