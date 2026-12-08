#!/bin/bash
set -eu
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
binary="$(mktemp "${TMPDIR:-/tmp}/vatavaran-tests.XXXXXX")"
trap 'rm -f "$binary"' EXIT
xcrun swiftc -default-isolation MainActor -parse-as-library \
    RegressionTests.swift \
    VataVaran/Models/MuniStop.swift \
    VataVaran/Models/BartArrival.swift \
    VataVaran/Models/TransitArrival.swift \
    VataVaran/Models/Weather.swift \
    VataVaran/Models/VibeScore.swift \
    VataVaran/Services/HTTP.swift \
    VataVaran/Services/Secrets.swift \
    VataVaran/Services/StopMonitoringService.swift \
    VataVaran/Services/BartService.swift \
    -o "$binary"
"$binary" "$@"
