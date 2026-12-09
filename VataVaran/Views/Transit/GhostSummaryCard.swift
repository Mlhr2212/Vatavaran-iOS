import SwiftUI

struct GhostSummaryCard: View {
    let arrivals: [TransitArrival]
    var onReport: (() -> Void)?

    var body: some View {
        let summary = GhostSummary(arrivals: arrivals)
        if summary.count > 0 {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.ghostText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Possible ghost buses")
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                    Text("\(summary.count) flagged \(summary.count == 1 ? "prediction" : "predictions") · Routes \(summary.routes.joined(separator: ", "))")
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(Theme.ghostText)
                    Text("A bus on the schedule, not on the street.")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.ink)
                    Text("These predictions are overdue or have stopped updating. Detection is experimental, not confirmation that a bus is missing.")
                        .font(AppFont.caption)
                        .foregroundStyle(Theme.muted)
                    if let onReport {
                        Button("Report a ghost bus →", action: onReport)
                            .font(AppFont.secondary.weight(.semibold))
                            .foregroundStyle(Theme.link)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(fill: Theme.ghostBackground)
            .accessibilityElement(children: .combine)
        } else if let onReport {
            Button("Report a ghost bus →", action: onReport)
                .font(AppFont.secondary.weight(.semibold))
                .foregroundStyle(Theme.link)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
