// Views/Explore/VibeDetailView.swift
// Explains the 0–100 vibe score: the big number, and how weather and transit
// each contributed.

import SwiftUI

struct VibeDetailView: View {
    let vibe: VibeScore
    let place: Place

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                breakdownCard
                factorsCard
                explanation
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("Vibe")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(place.fullName)
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            HStack(alignment: .center, spacing: 16) {
                Text("\(vibe.total)")
                    .font(AppFont.display(72))
                    .foregroundStyle(Theme.ink)
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: vibe.symbol)
                        .font(.system(size: 30, weight: .light))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Theme.teal)
                        .accessibilityHidden(true)
                    Text(vibe.label)
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
            }
            Text("out of 100")
                .font(AppFont.tiny)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Color.white, padding: 18)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Vibe \(vibe.total) out of 100, \(vibe.label)")
    }

    // MARK: Breakdown

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            bar("Weather", value: vibe.weatherPoints, max: 50, color: Theme.teal)
            bar("Transit", value: vibe.transitPoints, max: 50, color: Theme.accent)
        }
        .card()
    }

    private func bar(_ label: String, value: Int, max: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(AppFont.rowTitle).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(value)/\(max)").font(AppFont.caption).foregroundStyle(Theme.muted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surface)
                    Capsule().fill(color)
                        .frame(width: geo.size.width * CGFloat(value) / CGFloat(max))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value) of \(max)")
    }

    // MARK: Factors

    private var factorsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            factorRow("thermomet.medium", "Temperature", "\(vibe.temperaturePoints) / 25")
            factorRow("cloud.fog", "Fog", "\(vibe.fogPoints) / 15")
            factorRow("wind", "Wind", "\(vibe.windPoints) / 10")
            Divider()
            factorRow("tram", "On-time transit", reliabilityText)
        }
        .card(fill: Color.white)
    }

    private func factorRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.teal).frame(width: 22)
                .accessibilityHidden(true)
            Text(label).font(AppFont.body).foregroundStyle(Theme.ink)
            Spacer()
            Text(value).font(AppFont.body.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var reliabilityText: String {
        guard let reliability = vibe.reliability else { return "No live data" }
        return "\(Int((reliability * 100).rounded()))% on time"
    }

    private var explanation: some View {
        Text("The vibe mixes how comfortable it feels outside (temperature, fog and wind) with how reliable nearby transit is right now. Higher is better.")
            .font(AppFont.secondary)
            .foregroundStyle(Theme.muted)
    }
}

#Preview {
    NavigationStack {
        VibeDetailView(
            vibe: VibeScore(total: 72, temperaturePoints: 22, fogPoints: 9, windPoints: 8,
                            transitPoints: 33, reliability: 0.66),
            place: .mission
        )
    }
}
