// Views/Restaurants/RestaurantDetailView.swift
// One restaurant's details. We never show ratings or reviews; the screen only
// links out to Apple Maps and Google Maps.

import SwiftUI
import MapKit

struct RestaurantDetailView: View {
    let restaurant: Restaurant
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                miniMap
                titleBlock
                infoCard
                linksCard
                reviewsNote
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle(restaurant.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Pieces

    private var miniMap: some View {
        Map(initialPosition: .region(MKCoordinateRegion(
            center: restaurant.coordinate,
            latitudinalMeters: 500,
            longitudinalMeters: 500
        ))) {
            Marker(restaurant.name, systemImage: "fork.knife", coordinate: restaurant.coordinate)
                .tint(Theme.accent)
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(restaurant.name)
                .font(AppFont.sectionTitle)
                .foregroundStyle(Theme.ink)
            if let category = restaurant.category {
                Pill(text: category, background: Theme.surface, foreground: Theme.muted)
            }
        }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let address = restaurant.address {
                infoRow(icon: "mappin.and.ellipse", text: address)
            }
            if let hours = restaurant.openingHours {
                infoRow(icon: "clock", text: hours)
            }
            if let phone = restaurant.phone, let telURL = restaurant.telURL {
                Button { openURL(telURL) } label: {
                    infoRow(icon: "phone", text: phone, isLink: true)
                }
                .buttonStyle(.plain)
            }
            if let website = restaurant.website {
                Button { openURL(website) } label: {
                    infoRow(icon: "globe", text: website.host ?? "Website", isLink: true)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func infoRow(icon: String, text: String, isLink: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Theme.teal)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(AppFont.body)
                .foregroundStyle(isLink ? Theme.link : Theme.ink)
            Spacer(minLength: 0)
        }
    }

    private var linksCard: some View {
        VStack(spacing: 10) {
            Button { if let url = restaurant.appleMapsURL { openURL(url) } } label: {
                linkLabel("Open in Apple Maps", icon: "map", filled: true)
            }
            Button { if let url = restaurant.googleMapsURL { openURL(url) } } label: {
                linkLabel("See reviews on Google", icon: "star.bubble", filled: false)
            }
        }
    }

    private func linkLabel(_ title: String, icon: String, filled: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(title).font(AppFont.body.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .foregroundStyle(filled ? Color.white : Theme.link)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(filled ? Theme.ink : Theme.surface)
        )
    }

    private var reviewsNote: some View {
        Text("Vatavaran never shows ratings or reviews. Tap “See reviews on Google” to read them on Google Maps.")
            .font(AppFont.tiny)
            .foregroundStyle(Theme.muted)
    }
}
