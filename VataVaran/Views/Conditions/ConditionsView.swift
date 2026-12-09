import SwiftUI

/// The Conditions tab: weather, what to wear, air quality, and any weather alerts.
struct ConditionsView: View {
    @Binding var place: Place
    @Binding var session: AuthSession?

    @State private var weather: LoadState<WeatherSnapshot> = .loading
    @State private var air: LoadState<AirQualitySnapshot> = .loading
    @State private var alerts: [WeatherAlert] = []

    // Remember what we last loaded so switching tabs doesn't refetch every time.
    @State private var loadedPlace: Place?
    @State private var loadedAt: Date = .distantPast
    @State private var showDataSources = false
    @State private var showAccount = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    alertsSection
                    weatherSection
                    airSection
                    sourceNote
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showDataSources) { DataSourcesView() }
            .sheet(isPresented: $showAccount) {
                AccountView(session: $session)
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
                Text("Conditions")
                    .font(AppFont.pageTitle)
                    .foregroundStyle(Theme.ink)
                Spacer()
                RoundIconButton(systemName: session == nil ? "person.crop.circle" : "person.crop.circle.fill",
                                label: "Account") { showAccount = true }
                RoundIconButton(systemName: "info.circle", label: "Data sources") { showDataSources = true }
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
        if case .loaded(let snapshot) = weather {
            Text("Updated \(snapshot.fetchedAt, style: .time)")
        } else {
            Text("Updating…")
        }
    }

    // MARK: Alerts

    @ViewBuilder
    private var alertsSection: some View {
        ForEach(alerts) { alert in
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(alert.isSevere ? Theme.danger : Theme.late)
                VStack(alignment: .leading, spacing: 2) {
                    Text(alert.event)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(alert.headline)
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Theme.ghostBackground)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Weather

    @ViewBuilder
    private var weatherSection: some View {
        switch weather {
        case .loading:
            weatherContent(WeatherSnapshot.placeholder)
                .redacted(reason: .placeholder)
        case .loaded(let snapshot):
            weatherContent(snapshot)
        case .failed(let message):
            ErrorCard(title: "Can't load the weather", message: message, retry: reload)
        }
    }

    private func weatherContent(_ snapshot: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            heroCard(snapshot)
            wearCard(snapshot.advice)
            metricsCard(snapshot)
        }
    }

    private func heroCard(_ snapshot: WeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Current weather")
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
            HStack(alignment: .center) {
                Text("\(snapshot.temperatureF)°")
                    .font(AppFont.display(82))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer()
                Image(systemName: snapshot.symbolName)
                    .font(.system(size: 62, weight: .light))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Theme.teal)
                    .accessibilityHidden(true)
            }
            Text(snapshot.condition)
                .font(AppFont.sectionTitle)
                .foregroundStyle(Theme.ink)
            Text("Feels like \(snapshot.feelsLikeF)°F")
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            Divider()
            HStack {
                Text(place.name)
                Spacer()
                Text("Open-Meteo")
            }
            .font(AppFont.tiny)
            .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Color.white, padding: 18)
        .accessibilityElement(children: .combine)
    }

    private func wearCard(_ advice: ClothingAdvice) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "tshirt")
                .font(.system(size: 22))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(advice.title)
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                Text(advice.detail)
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    private func metricsCard(_ snapshot: WeatherSnapshot) -> some View {
        HStack(spacing: 0) {
            MetricTile(systemName: "wind", label: "Wind", value: "\(snapshot.windMph) mph")
            Divider().frame(height: 60)
            MetricTile(systemName: "drop", label: "Humidity", value: "\(snapshot.humidity)%")
            Divider().frame(height: 60)
            MetricTile(systemName: "cloud.fog", label: "Fog index", value: "\(snapshot.fogIndex) / 100")
        }
        .card(fill: Color.white, padding: 12)
    }

    // MARK: Air quality

    @ViewBuilder
    private var airSection: some View {
        switch air {
        case .loading:
            AirQualityCard(snapshot: AirQualitySnapshot.placeholder)
                .redacted(reason: .placeholder)
        case .loaded(let snapshot):
            NavigationLink {
                AirQualityDetailView(snapshot: snapshot, place: place)
            } label: {
                AirQualityCard(snapshot: snapshot)
            }
            .buttonStyle(.plain)
        case .failed(let message):
            ErrorCard(title: "Can't load air quality", message: message, retry: reload)
        }
    }

    private var sourceNote: some View {
        Text("Weather and air quality: Open-Meteo.com. Alerts: National Weather Service.")
            .font(AppFont.tiny)
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
    }

    // MARK: Loading

    private func loadIfNeeded() {
        if loadedPlace == place, case .loaded = weather, case .loaded = air,
           Date().timeIntervalSince(loadedAt) < 300 {
            return
        }
        reload()
    }

    private func reload() {
        let requested = place
        if loadedPlace != requested {
            weather = .loading
            air = .loading
            alerts = []
        }
        loadedPlace = requested
        loadedAt = Date()

        WeatherService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let snapshot):
                weather = .loaded(snapshot)
            case .failure(let error):
                weather = .failed(APIError.message(for: error))
            }
        }

        AirQualityService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            switch result {
            case .success(let snapshot):
                air = .loaded(snapshot)
            case .failure(let error):
                air = .failed(APIError.message(for: error))
            }
        }

        // Alerts are a bonus. If they fail we just show none.
        WeatherAlertService.fetch(latitude: requested.latitude, longitude: requested.longitude) { result in
            guard requested == place else { return }
            if case .success(let found) = result {
                alerts = found
            } else {
                alerts = []
            }
        }
    }
}

// MARK: - Pieces

private struct MetricTile: View {
    let systemName: String
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemName)
                .font(.system(size: 17))
                .foregroundStyle(Theme.teal)
                .accessibilityHidden(true)
            Text(label)
                .font(AppFont.caption)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .accessibilityElement(children: .combine)
    }
}

struct AirQualityCard: View {
    let snapshot: AirQualitySnapshot

    var body: some View {
        let category = snapshot.category
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Air quality")
                    .font(AppFont.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Pill(
                    text: category.shortTitle,
                    background: Theme.aqiPillBackgrounds[category.index],
                    foreground: Theme.aqiPillTexts[category.index]
                )
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("\(snapshot.usAQI)")
                    .font(AppFont.display(44))
                    .foregroundStyle(Theme.ink)
                Text("US AQI")
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
            }
            AQIScaleBar(aqi: snapshot.usAQI)
            Text(category.advice)
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}
