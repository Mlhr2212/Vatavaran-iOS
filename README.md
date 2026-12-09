# Vatavaran (iOS)

A SwiftUI iPhone app that shows what is happening around you in the Bay Area: the weather and air quality where you are, the buses and trains arriving at nearby stops, and a map of the Bay Area's restaurants. It is the iOS version of our Vatavaran web app (<https://github.com/Mlhr2212/vatavaran>), rebuilt for the phone and extended from San Francisco to the whole Bay Area.

CSC 680/780 final project, Fall 2026.

## Team

| Name | GitHub |
| --- | --- |
| Malhar Kansara | [@Mlhr2212](https://github.com/Mlhr2212) |
| Manan (add your last name) | (add your GitHub handle) |

> Manan: please add your full name and GitHub handle to the table above and push that change to `main`. This is the Milestone 1 "everyone edits the README" check.

## What the app does

The app has four tabs and a handful of screens behind them.

- **Explore:** a Bay Area map with layer chips (Restaurants, Transit), city shortcuts, and a summary card with weather, air quality, and the Vibe score.
- **Conditions:** temperature, "feels like", what to wear, wind, humidity, a fog index, air quality, and weather alerts, with detail screens for air quality and the Vibe score.
- **Transit:** live arrivals for every SF Muni stop, plus Caltrain and Golden Gate Transit stops inside San Francisco (511 SF Bay), BART departures across the Bay Area, an agency filter, ghost-bus detection, community ghost-bus reports, service alerts, and a stop detail screen.
- **Restaurants:** 8,397 Bay Area restaurants from OpenStreetMap, with search, cuisine and city filters, a clustered map, and a detail screen. Reviews are not shown in the app: the detail screen sends you to Google Maps.
- **Accounts:** email and password sign-up (with email confirmation), sign-in, sign-out, and password reset. You can browse without an account. You need one to report a ghost bus.

## Proposal

### Must-have features

1. Tab navigation: Explore, Conditions, Transit, Restaurants.
2. Location: permission screen, current location, and a location picker (Bay Area cities, search, or a dropped pin) shared by every tab.
3. Conditions: current weather, feels like, what to wear, wind / humidity / fog, and air quality, all from Open-Meteo.
4. Air quality detail (pollutants) and Vibe detail (0-100 score built from weather and transit reliability).
5. Transit: 511 arrivals for all agencies, agency filter, stop detail, BART departures, ghost-bus indicator, and service alerts.
6. Restaurants: search, cuisine filter, city filter, list, map with clustering, and a detail screen that links to Google reviews and Apple Maps directions.
7. Explore map with layer chips and city shortcuts.
8. Sign-in, account creation, and password reset (email and password).
9. Report a ghost bus (signed-in users), stored in our backend.
10. Loading, error, empty, and offline states on every screen that loads data.

### Nice-to-have features

- Legacy-business badge and filter (the web app has a curated San Francisco list).
- Favorite restaurants saved to the account.
- Dark mode.
- A home-screen widget for current conditions.
- Community ghost-bus counts shown next to each route.

### Scope change: transit coverage

The proposal (must-have 5 above) promised 511 arrivals for **all** Bay Area agencies. We did not finish that. On the due date we chose to make transit complete inside San Francisco instead of thin everywhere:

- **Delivered:** every SF Muni stop (3,240), Caltrain and Golden Gate Transit stops inside San Francisco (6 and 72), and BART stations across the whole Bay Area. Arrivals, the agency filter, stop details, ghost detection, and 511 service alerts work for all of these.
- **Not delivered:** AC Transit, VTA, SamTrans, and the other Bay Area operators that 511 covers. Outside San Francisco, the Transit tab shows BART only, and the app says so on screen.

The rest of the app (weather, air quality, restaurants, maps, accounts) still covers the whole Bay Area. We are listing this change here rather than editing the original must-have list, so graders can see exactly what changed.

### Implementation status

| # | Must-have | Status |
| --- | --- | --- |
| 1 | Tab navigation | Done |
| 2 | Location | Done: current location (system permission prompt), search, and Bay Area city shortcuts. No dedicated permission screen and no dropped-pin picker. |
| 3 | Conditions | Done |
| 4 | Air quality and Vibe detail | Done |
| 5 | Transit | **Partial:** San Francisco plus Bay-wide BART only (see scope change above). |
| 6 | Restaurants | Done. The city filter uses the city in each OpenStreetMap address, which about 55% of entries have. "San Francisco" uses the county instead, so it includes every SF restaurant. |
| 7 | Explore map | Done: Restaurants and Transit layers and city shortcuts. No Weather layer and no map search. |
| 8 | Sign-in, account creation, password reset | Done (Supabase Auth) |
| 9 | Report a ghost bus | Done: signed-in users only, stored in Supabase with row-level security |
| 10 | Loading, error, empty, and offline states | Done on every screen that loads data |

Nice-to-have shipped: community ghost-bus counts next to each route (last 3 hours). Not started: legacy-business filter, favorites, dark mode, widget.

### Wireframes

The designs live in Figma: <https://www.figma.com/design/I9BaKT6IfYHSN649LUTB18/CSC-680>. Exported copies are in [`docs/wireframes`](docs/wireframes).

| Main screens | |
| --- | --- |
| Explore | ![Explore](docs/wireframes/1_Explore.png) |
| Conditions | ![Conditions](docs/wireframes/2_Conditions.png) |
| Transit | ![Transit](docs/wireframes/3_Transit.png) |
| Restaurants | ![Restaurants](docs/wireframes/4_Restaurants.png) |

More screens: [sign-in and password reset](docs/wireframes/5_sign-in-and-password-reset.png), [onboarding and restaurants](docs/wireframes/6_onboarding-and-restaurants.png), [transit detail screens](docs/wireframes/7_transit-detail-screens.png).

## Tech

- **App:** SwiftUI, targeting the iPhone. Models are structs and `Codable`. Network calls use `URLSession` with completion handlers, as taught in class.
- **Maps:** MapKit.
- **Backend:** Supabase (free tier). It holds the restaurant table, user accounts, and ghost-bus reports. A server function that would relay and cache 511 requests (so the 511 key stays off the phone) is **planned but not built**. Today the app calls 511 directly with the key from `Secrets.plist`, and caches results in memory to stay inside 511's rate limit of about 60 requests an hour.
- **Data sources:**
  - OpenStreetMap: restaurants and map data (c) OpenStreetMap contributors, ODbL.
  - Open-Meteo: weather and air quality, CC BY 4.0.
  - 511 SF Bay: transit stops, arrivals, and service alerts. The stop list is bundled in the app; `scripts/generate_transit_stops.py` regenerates it.
  - BART: train departures.
  - Google Maps: reviews, opened by link only. No Google data is shown in the app.

## Running it

1. Open the Xcode project and run the `VataVaran` scheme on an iPhone simulator.
2. Copy `VataVaran/Secrets.example.plist` to `Secrets.plist` in the same folder and fill in the keys you have (`API_511_KEY` for transit; `SUPABASE_HOST` and `SUPABASE_ANON_KEY` for accounts and restaurants). `Secrets.plist` is ignored by git, so your keys never get committed.
3. Backend setup is in [`backend/README.md`](backend/README.md).

The app launches without any keys. A screen whose key is missing shows an error state instead of crashing.

## Notes for graders

We used an AI coding assistant as a development tool alongside our own design, direction, and review. It wrote a substantial share of the code, and both teammates are expected to be able to explain any part of it. The ghost-bus and Vibe score logic is ported from our Vatavaran web app.

### Contributions

Vatavaran (iOS), CSC 680/780 final project, Fall 2026
Team: Malhar Kansara and Manan

We built the app with help from Devin, an AI coding assistant, which also made many of the commits.

#### Feature ownership (50-50)

We worked on the features together, so we divided them randomly for ownership. The owner of an area reviews it, tests it, fixes bugs, and explains it in the demo. Hours are size estimates, not logged time.

##### Malhar (35 hours)

| Area | Must-have | Hours | Main files |
| --- | --- | --- | --- |
| Transit: arrivals, agency filter, stop detail, BART, ghost indicator, service alerts | 5 | 14 | `StopMonitoringService`, `BartService`, `BartAdvisoryService`, `TransitAlertService`, `Views/Transit` |
| Accounts: sign-up, sign-in, password reset | 8 | 10 | `AuthService`, `KeychainStore`, `SupabaseService`, `Views/Account` |
| Tabs and shared location | 1, 2 | 7 | `ContentView`, `LocationService`, `PlaceSearchService`, `LocationPickerView` |
| Air quality detail and Vibe detail | 4 | 4 | `AirQualityDetailView`, `AirQualityService`, `VibeDetailView`, `VibeScore` |

##### Manan (35 hours)

| Area | Must-have | Hours | Main files |
| --- | --- | --- | --- |
| Ghost-bus reports and community counts | 9 | 6 | `ReportGhostView`, `GhostSummaryCard`, `GhostReportService` |
| Loading, error, and offline states, plus regression checks | 10 | 5 | `LoadState`, `HTTP`, `RegressionTests.swift` |
| Restaurants: search, filters, list, clustered map, detail, data import | 6 | 12 | `Views/Restaurants`, `RestaurantDBService`, `ClusterMapView`, `import_restaurants.py` |
| Explore map | 7 | 6 | `ExploreView`, `ExploreSummaryCard` |
| Conditions and weather alerts | 3 | 6 | `ConditionsView`, `WeatherService`, `WeatherAlertService` |