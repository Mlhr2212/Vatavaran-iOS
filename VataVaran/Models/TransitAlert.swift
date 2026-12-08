// Models/TransitAlert.swift
// A single service alert shown on the Service alerts screen, from any source.

import Foundation

struct TransitAlert: Identifiable, Equatable {
    let id: String
    let source: String      // "BART" or "Weather"
    let title: String
    let message: String
    let isSevere: Bool
}
