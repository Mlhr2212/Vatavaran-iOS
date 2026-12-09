#!/usr/bin/env python3
"""Downloads every transit stop 511 knows about for SF Muni, Caltrain and
Golden Gate Transit, then writes VataVaran/VataVaran/Resources/TransitStops.json.

Caltrain and Golden Gate run beyond San Francisco, so their lists are clipped
to the San Francisco bounding box. The 511 key comes from Secrets.plist and is
never printed.

Usage: python3 scripts/generate_transit_stops.py
"""

import gzip
import json
import plistlib
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SECRETS = ROOT / "VataVaran" / "Secrets.plist"
OUTPUT = ROOT / "VataVaran" / "Resources" / "TransitStops.json"

# Muni only serves San Francisco, so its full list is kept as-is. Caltrain and
# Golden Gate span the whole Bay Area; we keep only stops inside the city.
SF_BOX = (37.70, 37.84, -122.52, -122.35)  # lat min/max, lng min/max
AGENCIES = {
    "SF": False,   # keep every stop
    "CT": True,    # clip to the SF box
    "GG": True,
}


def fetch_stops(agency: str, key: str) -> list[dict]:
    url = (
        "https://api.511.org/transit/stops"
        f"?api_key={key}&operator_id={agency}&format=json"
    )
    # urllib gets an unexplained 406 from this endpoint; curl does not.
    # The URL (which carries the API key) goes through stdin config, not argv,
    # so it never shows up in `ps`.
    config = f'url = "{url}"\nheader = "Accept: application/json"\n'
    result = subprocess.run(
        ["curl", "-sf", "--compressed", "-K", "-"],
        input=config.encode(), capture_output=True, check=True,
    )
    data = result.stdout
    if data[:2] == b"\x1f\x8b":
        data = gzip.decompress(data)
    if data[:3] == b"\xef\xbb\xbf":
        data = data[3:]
    doc = json.loads(data)
    return doc["Contents"]["dataObjects"]["ScheduledStopPoint"]


def in_sf_box(lat: float, lng: float) -> bool:
    return SF_BOX[0] <= float(lat) <= SF_BOX[1] and SF_BOX[2] <= float(lng) <= SF_BOX[3]


def main() -> None:
    secrets = plistlib.load(open(SECRETS, "rb"))
    key = secrets["API_511_KEY"].strip()

    stops = []
    for agency, clip in AGENCIES.items():
        raw = fetch_stops(agency, key)
        kept = 0
        for stop in raw:
            location = stop.get("Location") or {}
            lat = location.get("Latitude")
            lng = location.get("Longitude")
            name = (stop.get("Name") or "").strip()
            stop_id = str(stop.get("id") or "").strip()
            if lat is None or lng is None or not name or not stop_id:
                continue
            if clip and not in_sf_box(lat, lng):
                continue
            stops.append({
                "id": stop_id,
                "name": name,
                "lat": round(float(lat), 5),
                "lng": round(float(lng), 5),
                "agency": agency,
            })
            kept += 1
        print(f"{agency}: kept {kept} of {len(raw)} stops")

    stops.sort(key=lambda s: (s["agency"], s["id"]))
    OUTPUT.write_text(json.dumps(stops, separators=(",", ":")) + "\n")
    print(f"wrote {len(stops)} stops -> {OUTPUT} ({OUTPUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
