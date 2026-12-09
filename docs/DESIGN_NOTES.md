# Design notes

Source of truth: the Figma file <https://www.figma.com/design/I9BaKT6IfYHSN649LUTB18/CSC-680>. These notes record the values from it so the code can match even when Figma is not open.

## Screens (402 x 874 iPhone frames)

| Group | Screens |
| --- | --- |
| Tabs | Explore, Conditions, Transit, Restaurants |
| Account | Sign in, Create account, Forgot password, Check your email, Set new password, Password updated, Account, Data sources |
| Onboarding | Location permission, Location picker |
| Restaurants | Restaurant map (clustered), Restaurant detail, Cuisine picker, City picker |
| Transit | Stop detail, Service alerts, Report a ghost bus |
| Conditions | Air quality detail, Vibe detail |

Not designed yet: a wrong-password error state, and the buttons that open Account, Service alerts and Vibe detail from the existing screens. Defaults until we decide otherwise: a profile icon in each page header opens Account, a bell icon on Transit opens Service alerts, and tapping the Vibe number on Explore opens Vibe detail.

## Colors

| Token | Hex | Use |
| --- | --- | --- |
| ink | `#202322` | Text, dark chips, primary buttons |
| muted | `#686c69` | Secondary text |
| accent | `#c74d29` | Active tab, pins, progress |
| link | `#aa4e2c` | Text links |
| surface | `#f3f4f0` | Cards, input fields |
| divider | `#e6e7e3` | Row dividers |
| teal | `#133c50` | Status bar, AQI marker |
| ghost background | `#fbf1ea` / `#fcede3` | Ghost-bus card / pill |
| ghost text | `#a84620` | Ghost pill text |
| late | `#a75c18` | "2 min late" |
| good background | `#e6f1e7` | "Good" air quality pill |
| good text | `#2f6b44` | "Good" pill text |
| danger | `#bd4747` | Sign out, BART Richmond line |

Air quality scale bands, in order: `#6dad7e`, `#d6bc55`, `#e59857`, `#cb6d63`, `#9c7ca8`, `#82556b`.

## Type and shape

- Figma uses Inter. The app will use the system font (SF Pro) so there is nothing to bundle. Sizes follow the Figma: 30 bold page titles, 16-18 semibold row titles, 12-14 body, 10-11 captions.
- Corner radius: 8 for small cards, 10 for inputs, 12 for cards and buttons, 20 for chips, 24 for the top of sheets.
- Tab bar: Explore, Conditions, Transit, Restaurants.

## Decisions

- **Map:** MapKit. The Figma shows OpenStreetMap tiles; Apple's own tiles are free and allowed in apps, while OpenStreetMap's public tile server limits heavy app use.
- **Restaurant clustering:** SwiftUI's `Map` does not cluster pins by itself as far as we know, so the restaurant map is likely an `MKMapView` wrapped for SwiftUI. To be confirmed when we build it.
- **Pollen:** left out of Air quality. Open-Meteo's pollen data covers Europe only, as far as we know.
- **Reviews:** never shown in the app. "See reviews on Google" opens Google Maps.
- **Location entry point:** the shared place is changed from a tappable location row (`LocationButton`) in each page header, which opens the Location picker as a sheet (current location, a typed search, or a Bay Area city). There is no full-screen onboarding permission gate for now; the system permission prompt appears when the user taps "Use current location". The Figma "Location permission" onboarding frame is kept for later if we want it.
- **Restaurant data (for now): Apple Maps / MapKit**, not OpenStreetMap+Supabase yet. The Supabase dataset needs the backend set up first (project created, SQL run, import run). The app queries `MKLocalSearch` for nearby food; only `RestaurantSearchService.swift` changes when we switch to the real dataset. Note: Apple's `pointOfInterestFilter` and `MKLocalPointsOfInterestRequest` return nothing in practice, so we use a plain natural-language query.
- **Clustered map:** one shared `ClusterMapView` (an `MKMapView` wrapped for SwiftUI) is used by both Restaurants and Explore. It shows the user-location dot, clusters pins, and reports taps by pin id. The Restaurants tab uses a List/Map toggle so the map gets its own full area (a map inside a scroll view is hard to pan).
- **Service alerts: BART advisories + NWS weather alerts** only. 511's service-alerts feed is GTFS-Realtime (protobuf), which would need a third-party decoder we're not allowed to add, so it's left out.
- **Vibe score:** 0–100 = weather (≤50: temperature 25, fog 15, wind 10) + transit reliability (≤50). Reachable by tapping the vibe on the Explore summary. Formula in `VibeScore.swift`, matching the web app.
