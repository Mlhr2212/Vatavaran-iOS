import SwiftUI

enum AppTab: Hashable {
    case explore
    case conditions
    case transit
    case restaurants
}

/// The root of the app: four tabs that share one selected place.
struct ContentView: View {
    @State private var selectedTab: AppTab = .conditions
    @State private var place = Place.mission

    var body: some View {
        TabView(selection: $selectedTab) {
            ExploreView(place: $place)
                .tabItem { Label("Explore", systemImage: "map") }
                .tag(AppTab.explore)

            ConditionsView(place: $place)
                .tabItem { Label("Conditions", systemImage: "cloud") }
                .tag(AppTab.conditions)

            TransitView(place: $place)
                .tabItem { Label("Transit", systemImage: "bus") }
                .tag(AppTab.transit)

            RestaurantsView(place: $place)
                .tabItem { Label("Restaurants", systemImage: "fork.knife") }
                .tag(AppTab.restaurants)
        }
        .tint(Theme.accent)
    }
}

#Preview {
    ContentView()
}
