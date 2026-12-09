// Views/Explore/ExploreSummaryCard.swift
// The floating summary at the bottom of the Explore map: where you are, the
// weather, air quality, and the tappable vibe score.

import SwiftUI

struct ExploreSummaryCard: View {
    let place: Place
    let weather: WeatherSnapshot?
    let air: AirQualitySnapshot?
    let vibe: VibeScore?
    var weatherFailed = false
    var airFailed = false
    var onRetry: () -> Void = {}
    var onTapVibe: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(place.fullName)
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)

            HStack(alignment: .center, spacing: 12) {
                weatherBit
                Spacer()
                aqiBit
            }

            Divider()
            vibeButton
        }
        .card(fill: Color.white)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var weatherBit: some View {
        if let weather {
            HStack(spacing: 8) {
                Image(systemName: weather.symbolName)
                    .font(.system(size: 22, weight: .light))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Theme.teal)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(weather.temperatureF)°")
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                    Text(weather.condition)
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            .accessibilityElement(children: .combine)
        } else if weatherFailed {
            Button(action: onRetry) {
                Label("Weather unavailable — retry", systemImage: "arrow.clockwise")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.danger)
            }
            .buttonStyle(.plain)
        } else {
            Text("Weather…").font(AppFont.secondary).foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder
    private var aqiBit: some View {
        if let air {
            let category = air.category
            Pill(text: "AQI \(air.usAQI)",
                 background: Theme.aqiPillBackgrounds[category.index],
                 foreground: Theme.aqiPillTexts[category.index])
        } else if airFailed {
            Button(action: onRetry) {
                Label("AQI unavailable", systemImage: "arrow.clockwise")
                    .font(AppFont.caption)
                    .foregroundStyle(Theme.danger)
            }
            .buttonStyle(.plain)
        }
    }

    private var vibeButton: some View {
        Button(action: onTapVibe) {
            HStack(spacing: 12) {
                Image(systemName: vibe?.symbol ?? "sparkles")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Vibe")
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.muted)
                    if let vibe {
                        Text("\(vibe.total) · \(vibe.label)")
                            .font(AppFont.rowTitle)
                            .foregroundStyle(Theme.ink)
                    } else if weatherFailed {
                        Text("Unavailable")
                            .font(AppFont.body)
                            .foregroundStyle(Theme.muted)
                    } else {
                        Text("Calculating…")
                            .font(AppFont.body)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .disabled(vibe == nil)
        .accessibilityHint("Shows how the vibe score is calculated")
    }
}
