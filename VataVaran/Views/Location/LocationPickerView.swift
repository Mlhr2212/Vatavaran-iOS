// Views/Location/LocationPickerView.swift
// A sheet for choosing the place every tab looks up: current location,
// a typed search, or one of the Bay Area city shortcuts.

import SwiftUI
import UIKit

// MARK: - The button that opens the picker

/// A compact "location row" for a page header. Drop it in and it brings its own
/// picker sheet, so every tab can change the shared place the same way.
struct LocationButton: View {
    @Binding var place: Place
    @State private var showingPicker = false

    var body: some View {
        Button {
            showingPicker = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.caption2)
                Text(place.fullName)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .font(AppFont.secondary)
            .foregroundStyle(Theme.muted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change location")
        .accessibilityValue(place.fullName)
        .accessibilityHint("Opens the location picker")
        .sheet(isPresented: $showingPicker) {
            LocationPickerView(place: $place)
        }
    }
}

// MARK: - The picker sheet

/// Lets the user set the shared place. Writing to `place` and dismissing is all
/// it does; the tabs reload themselves when the place changes.
struct LocationPickerView: View {
    @Binding var place: Place
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [Place] = []
    @State private var locating = false
    @State private var locationError: LocationError?
    @State private var locator = LocationService()

    var body: some View {
        NavigationStack {
            List {
                currentLocationSection
                if !results.isEmpty { searchSection }
                citiesSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Choose a location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(AppFont.body)
                        .foregroundStyle(Theme.link)
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search for a place"
            )
            .onChange(of: query) { runSearch() }
        }
        .tint(Theme.link)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Sections

    private var currentLocationSection: some View {
        Section {
            Button(action: useCurrentLocation) {
                HStack(spacing: 12) {
                    Image(systemName: "location.fill")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("Use current location")
                        .font(AppFont.rowTitle)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if locating { ProgressView() }
                }
            }
            .disabled(locating)
            .accessibilityHint("Finds your location and uses it")

            if let locationError {
                VStack(alignment: .leading, spacing: 8) {
                    Label(locationError.message, systemImage: "exclamationmark.triangle.fill")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.danger)
                        .symbolRenderingMode(.multicolor)
                    #if targetEnvironment(simulator)
                    if case .unavailable = locationError {
                        Text("On the simulator, choose Features ▸ Location ▸ a location first.")
                            .font(AppFont.secondary)
                            .foregroundStyle(Theme.muted)
                    }
                    #endif
                    if case .denied = locationError {
                        Button("Open Settings", action: openSettings)
                            .font(AppFont.body.weight(.semibold))
                            .foregroundStyle(Theme.link)
                    }
                }
            }
        }
        .listRowBackground(Theme.surface)
    }

    private var searchSection: some View {
        Section("Search results") {
            ForEach(results, id: \.self) { placeRow($0) }
        }
        .listRowBackground(Theme.surface)
    }

    private var citiesSection: some View {
        Section("Bay Area cities") {
            ForEach(BayAreaCity.all, id: \.self) { placeRow($0) }
        }
        .listRowBackground(Theme.surface)
    }

    private func placeRow(_ item: Place) -> some View {
        Button {
            choose(item)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "mappin.circle.fill")
                    .foregroundStyle(Theme.teal)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(AppFont.rowTitle)
                        .foregroundStyle(Theme.ink)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(AppFont.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                if isCurrent(item) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent(item) ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Actions

    /// True when a row matches the place that is already selected.
    private func isCurrent(_ item: Place) -> Bool {
        item.name == place.name && item.subtitle == place.subtitle
    }

    private func choose(_ item: Place) {
        place = item
        dismiss()
    }

    private func useCurrentLocation() {
        locationError = nil
        locating = true
        locator.requestCurrentPlace { result in
            locating = false
            switch result {
            case .success(let found):
                choose(found)
            case .failure(let error):
                locationError = error
            }
        }
    }

    private func runSearch() {
        let requested = query
        results = []
        PlaceSearchService.search(requested) { found in
            guard requested == query else { return }
            results = found
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

#Preview {
    LocationPickerView(place: .constant(.mission))
}
