// Models/TransitAgency.swift
// The three 511 transit agencies the app covers inside San Francisco.

import Foundation

nonisolated enum TransitAgency: String, CaseIterable {
    case muni = "SF"
    case caltrain = "CT"
    case goldenGate = "GG"

    var displayName: String {
        switch self {
        case .muni:       return "Muni"
        case .caltrain:   return "Caltrain"
        case .goldenGate: return "Golden Gate"
        }
    }

    /// How far from the place a stop of this agency can be and still count as
    /// "nearby". Caltrain has very few stops in SF, so its radius is wider.
    var searchRadius: Double {
        switch self {
        case .muni:       return 600
        case .caltrain:   return 1500
        case .goldenGate: return 800
        }
    }
}
