// Views/Transit/TransitArrivalRow.swift
// One arrival in the Transit list: route badge, name, and either the minutes
// left or a "Ghost" pill when the live feed can't back up the schedule.

import SwiftUI

/// The dark rounded square showing a route's short name, like "14R".
struct RouteBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(AppFont.rowTitle.weight(.bold))
            .foregroundStyle(Color.white)
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .frame(width: 48, height: 48)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct TransitArrivalRow: View {
    let arrival: TransitArrival

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            RouteBadge(text: arrival.routeShortName)

            VStack(alignment: .leading, spacing: 3) {
                Text(arrival.routeLongName)
                    .font(AppFont.rowTitle)
                    .foregroundStyle(Theme.ink)
                Text(arrival.destination)
                    .font(AppFont.secondary)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Text(TransitAgency(rawValue: arrival.agency)?.displayName ?? arrival.agency)
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
                statusLine
            }

            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: Pieces

    /// The small line under the destination: lateness, or community reports for a ghost.
    @ViewBuilder
    private var statusLine: some View {
        switch arrival.ghostStatus {
        case .delayed where arrival.minutesLate > 0:
            Text("\(arrival.minutesLate) min late")
                .font(AppFont.caption)
                .foregroundStyle(Theme.late)
        case .ghost where arrival.ghostReports > 0:
            Text("· \(arrival.ghostReports) \(arrival.ghostReports == 1 ? "report" : "reports") in 3h")
                .font(AppFont.caption)
                .foregroundStyle(Theme.ghostText)
        case _ where arrival.ghostReports > 0:
            Text("· \(arrival.ghostReports) \(arrival.ghostReports == 1 ? "report" : "reports") in 3h")
                .font(AppFont.caption)
                .foregroundStyle(Theme.ghostText)
        default:
            EmptyView()
        }
    }

    /// The right side: a "Ghost" pill with no prediction, or the minutes remaining.
    @ViewBuilder
    private var trailing: some View {
        if arrival.ghostStatus == .ghost {
            VStack(alignment: .trailing, spacing: 4) {
                Pill(text: "Ghost", background: Theme.ghostPill, foreground: Theme.ghostText)
                Text("No prediction")
                    .font(AppFont.tiny)
                    .foregroundStyle(Theme.muted)
            }
        } else {
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(arrival.predictedMinutes ?? arrival.scheduledMinutes)")
                    .font(AppFont.display(32))
                    .foregroundStyle(Theme.ink)
                Text("min")
                    .font(AppFont.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    /// One spoken sentence for VoiceOver instead of reading each label separately.
    private var accessibilityText: String {
        let route = "\(arrival.routeLongName) toward \(arrival.destination)"
        switch arrival.ghostStatus {
        case .ghost:
            return "\(route). Ghost bus, no live prediction."
        case .delayed where arrival.minutesLate > 0:
            return "\(route). Arriving in \(arrival.predictedMinutes ?? arrival.scheduledMinutes) minutes, \(arrival.minutesLate) minutes late."
        default:
            return "\(route). Arriving in \(arrival.predictedMinutes ?? arrival.scheduledMinutes) minutes."
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        TransitArrivalRow(arrival: TransitArrival(
            id: "1", routeShortName: "14R", routeLongName: "Mission Rapid",
            destination: "Mission & Daly City", stopName: "Mission St & 24th St", stopCode: "15728",
            scheduledMinutes: 4, predictedMinutes: 6, ghostStatus: .delayed, ghostReports: 0))
        Divider()
        TransitArrivalRow(arrival: TransitArrival(
            id: "2", routeShortName: "49", routeLongName: "Van Ness / Mission",
            destination: "City College", stopName: "Mission St & 16th St", stopCode: "15732",
            scheduledMinutes: 3, predictedMinutes: nil, ghostStatus: .ghost, ghostReports: 7))
    }
    .padding()
}
