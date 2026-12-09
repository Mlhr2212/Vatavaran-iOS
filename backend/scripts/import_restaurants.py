#!/usr/bin/env python3
"""Download Bay Area restaurants from OpenStreetMap into restaurants.csv.

Uses the public Overpass API (free, no key). One query per county so no single request is huge.
Output columns match the public.restaurants table in backend/supabase/migrations/0001_init.sql,
so the CSV can be imported from the Supabase dashboard (Table Editor > restaurants > Import data).

Usage:
    python3 backend/scripts/import_restaurants.py            # all nine counties
    python3 backend/scripts/import_restaurants.py Marin Napa  # only some counties

Notes:
- OpenStreetMap is volunteer-edited. Coverage is good but not complete, and some entries are out of date.
- Please be kind to the free Overpass servers: the script waits between requests and retries politely.
"""
import csv
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ENDPOINT = "https://overpass-api.de/api/interpreter"
USER_AGENT = "VatavaranStudentProject/1.0 (CSC 680 final project)"
COUNTIES = [
    "Alameda", "Contra Costa", "Marin", "Napa", "San Francisco",
    "San Mateo", "Santa Clara", "Solano", "Sonoma",
]
OUT_FILE = "restaurants.csv"
COLUMNS = [
    "id", "name", "cuisine", "lat", "lng", "housenumber", "street", "city",
    "postcode", "county", "phone", "website", "opening_hours", "is_legacy",
]

QUERY = """[out:json][timeout:180];
area["name"="California"]["admin_level"="4"]->.ca;
rel(area.ca)["boundary"="administrative"]["admin_level"="6"]["name"~"^(City and County of )?{county}( County)?$"];
map_to_area->.county;
nwr["amenity"="restaurant"]["name"](area.county);
out center tags;
"""


def fetch(county, attempts=4):
    body = urllib.parse.urlencode({"data": QUERY.format(county=county)}).encode()
    for attempt in range(1, attempts + 1):
        request = urllib.request.Request(ENDPOINT, data=body, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(request, timeout=240) as response:
                return json.load(response)["elements"]
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as error:
            wait = 20 * attempt
            print(f"  {county}: attempt {attempt} failed ({error}); waiting {wait}s", file=sys.stderr)
            time.sleep(wait)
    raise SystemExit(f"Giving up on {county}")


def to_row(element, county):
    tags = element.get("tags", {})
    if element["type"] == "node":
        lat, lng = element.get("lat"), element.get("lon")
    else:
        center = element.get("center") or {}
        lat, lng = center.get("lat"), center.get("lon")
    if lat is None or lng is None or not tags.get("name"):
        return None
    return {
        "id": f"{element['type']}/{element['id']}",
        "name": tags["name"].strip(),
        "cuisine": tags.get("cuisine", "").strip(),
        "lat": round(lat, 6),
        "lng": round(lng, 6),
        "housenumber": tags.get("addr:housenumber", ""),
        "street": tags.get("addr:street", ""),
        "city": tags.get("addr:city", ""),
        "postcode": tags.get("addr:postcode", ""),
        "county": county,
        "phone": tags.get("phone", tags.get("contact:phone", "")),
        "website": tags.get("website", tags.get("contact:website", "")),
        "opening_hours": tags.get("opening_hours", ""),
        "is_legacy": "false",
    }


def main():
    counties = sys.argv[1:] or COUNTIES
    unknown = [c for c in counties if c not in COUNTIES]
    if unknown:
        raise SystemExit(f"Unknown county: {', '.join(unknown)}. Choose from: {', '.join(COUNTIES)}")
    rows = {}
    for index, county in enumerate(counties):
        if index:
            time.sleep(10)
        print(f"Fetching {county}...")
        elements = fetch(county)
        added = 0
        for element in elements:
            row = to_row(element, county)
            if row and row["id"] not in rows:
                rows[row["id"]] = row
                added += 1
        print(f"  {county}: {len(elements)} elements, {added} usable restaurants")
    with open(OUT_FILE, "w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=COLUMNS)
        writer.writeheader()
        writer.writerows(rows.values())
    print(f"Wrote {len(rows)} restaurants to {OUT_FILE}")
    if not rows:
        print("Nothing found. Check your network and the county names.", file=sys.stderr)


if __name__ == "__main__":
    main()
