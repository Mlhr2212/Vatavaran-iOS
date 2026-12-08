// Views/Restaurants/RestaurantRow.swift
// One restaurant in the list: icon, name, category and distance.

import SwiftUI

struct RestaurantRow: View {
    let restaurant: Restaurant
    let place: Place

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "fork.knife")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
                .background(Theme.surface, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(restaurant.name)
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(AppFont.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "Café · 0.3 mi" — category and distance, whichever parts we have.
    private var subtitle: String {
        let miles = restaurant.distance(from: place) / 1609.34
        let distanceText = miles < 10 ? String(format: "%.1f mi", miles) : nil
        return [restaurant.category, distanceText].compactMap { $0 }.joined(separator: " · ")
    }
}
