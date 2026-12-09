#!/bin/bash
set -eu
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
binary="$(mktemp "${TMPDIR:-/tmp}/vatavaran-tests.XXXXXX")"
trap 'rm -f "$binary"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macos26.0" -default-isolation MainActor -parse-as-library \
    RegressionTests.swift \
    VataVaran/Models/MuniStop.swift \
    VataVaran/Models/BartArrival.swift \
    VataVaran/Models/TransitArrival.swift \
    VataVaran/Models/Weather.swift \
    VataVaran/Models/VibeScore.swift \
    VataVaran/Models/Place.swift \
    VataVaran/Models/Restaurant.swift \
    VataVaran/Models/AuthSession.swift \
    VataVaran/Models/GhostReport.swift \
    VataVaran/Models/TransitAgency.swift \
    VataVaran/Models/TransitAlert.swift \
    VataVaran/Services/HTTP.swift \
    VataVaran/Services/Secrets.swift \
    VataVaran/Services/SupabaseService.swift \
    VataVaran/Services/AuthService.swift \
    VataVaran/Services/GhostReportService.swift \
    VataVaran/Services/RestaurantDBService.swift \
    VataVaran/Services/TransitAlertService.swift \
    VataVaran/Services/StopMonitoringService.swift \
    VataVaran/Services/BartService.swift \
    VataVaran/Services/PlaceSearchService.swift \
    VataVaran/Services/RestaurantSearchService.swift \
    -o "$binary"
"$binary" "$@"
