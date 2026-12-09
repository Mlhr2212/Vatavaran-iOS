// Models/TransitArrival.swift
// One predicted transit arrival, plus the "ghost bus" verdict for it.

import Foundation

struct GhostSummary: Equatable {
    let count: Int
    let routes: [String]

    init(arrivals: [TransitArrival]) {
        let ghosts = arrivals.filter { $0.ghostStatus == .ghost }
        count = ghosts.count
        routes = Set(ghosts.map { $0.routeShortName }).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
    }
}

/// How trustworthy a predicted arrival looks right now. Ported from the web app:
/// a "ghost" is a bus the schedule promises but the live feed can't back up.
enum GhostStatus {
    case onTime
    case delayed
    case ghost

    /// Short label for the status pill. On-time arrivals don't show a pill.
    var label: String {
        switch self {
        case .onTime:  return "On time"
        case .delayed: return "Delayed"
        case .ghost:   return "Ghost"
        }
    }
}

/// A single arrival at a nearby stop, after we turn the raw 511 feed into something
/// the UI can show. Mirrors the web app's TransitArrival shape.
struct TransitArrival: Identifiable, Equatable {
    let id: String
    let routeShortName: String      // e.g. "14R" — shown in the route badge
    let routeLongName: String       // e.g. "Mission Rapid"
    let destination: String         // e.g. "Mission & Daly City"
    let stopName: String
    let stopCode: String
    var agency: String = "SF"     // 511 operator code the arrival came from
    let scheduledMinutes: Int       // minutes until the timetable says it should arrive
    let predictedMinutes: Int?      // minutes until the live prediction, nil for a ghost
    let ghostStatus: GhostStatus
    let ghostReports: Int           // community ghost reports (wired up in a later step)

    /// How many minutes late the live prediction runs, when it's behind schedule.
    var minutesLate: Int {
        guard let predicted = predictedMinutes else { return 0 }
        return max(0, predicted - scheduledMinutes)
    }

    /// A copy with community ghost-report counts (keyed by route short name)
    /// merged in from the backend.
    func withGhostReports(_ counts: [String: Int]) -> TransitArrival {
        TransitArrival(
            id: id,
            routeShortName: routeShortName,
            routeLongName: routeLongName,
            destination: destination,
            stopName: stopName,
            stopCode: stopCode,
            agency: agency,
            scheduledMinutes: scheduledMinutes,
            predictedMinutes: predictedMinutes,
            ghostStatus: ghostStatus,
            ghostReports: counts[routeShortName] ?? 0
        )
    }

    /// Gray rows shown (blurred) while the real arrivals load.
    static let placeholders: [TransitArrival] = (0..<3).map { i in
        TransitArrival(
            id: "placeholder-\(i)",
            routeShortName: "00",
            routeLongName: "Route name",
            destination: "Toward somewhere",
            stopName: "Nearby stop",
            stopCode: "0",
            scheduledMinutes: 5,
            predictedMinutes: 5,
            ghostStatus: .onTime,
            ghostReports: 0
        )
    }
}
