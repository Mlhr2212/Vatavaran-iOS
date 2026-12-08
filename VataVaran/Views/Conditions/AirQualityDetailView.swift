import SwiftUI

/// Opens from the air quality card on the Conditions tab.
struct AirQualityDetailView: View {
    let snapshot: AirQualitySnapshot
    let place: Place

    var body: some View {
        let category = snapshot.category
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Air quality")
                        .font(AppFont.pageTitle)
                        .foregroundStyle(Theme.ink)
                    Text(place.fullName)
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)
                }

                HStack(alignment: .center, spacing: 14) {
                    Text("\(snapshot.usAQI)")
                        .font(AppFont.display(64))
                        .foregroundStyle(Theme.ink)
                    VStack(alignment: .leading, spacing: 6) {
                        Pill(
                            text: category.shortTitle,
                            background: Theme.aqiPillBackgrounds[category.index],
                            foreground: Theme.aqiPillTexts[category.index]
                        )
                        Text("US AQI")
                            .font(AppFont.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .accessibilityElement(children: .combine)

                AQIScaleBar(aqi: snapshot.usAQI)
                Text(category.advice)
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)

                Text("Pollutants")
                    .font(AppFont.sectionTitle)
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 8)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    PollutantTile(name: "PM2.5", value: snapshot.pm25)
                    PollutantTile(name: "PM10", value: snapshot.pm10)
                    PollutantTile(name: "Ozone", value: snapshot.ozone)
                    PollutantTile(name: "Nitrogen dioxide", value: snapshot.nitrogenDioxide)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Who should take care")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(guidance(for: category))
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                Text("Open-Meteo Air Quality · Updated \(snapshot.fetchedAt, style: .time)")
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func guidance(for category: AQICategory) -> String {
        switch category.index {
        case 0: return "Air quality is good for everyone. No precautions needed."
        case 1: return "Most people are fine. If you are unusually sensitive to air pollution, consider shorter outdoor workouts."
        case 2: return "People with asthma, heart or lung disease, children and older adults should cut back on long or heavy outdoor activity."
        case 3: return "Everyone should limit long outdoor exertion. Sensitive groups should stay inside if they can."
        case 4: return "Avoid outdoor exertion. Sensitive groups should stay indoors."
        default: return "Stay indoors with windows closed and follow local health guidance."
        }
    }
}

private struct PollutantTile: View {
    let name: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(AppFont.caption)
                .foregroundStyle(Theme.muted)
            Text("\(value)")
                .font(AppFont.display(24))
                .foregroundStyle(Theme.ink)
            Text("µg/m³")
                .font(AppFont.tiny)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}
