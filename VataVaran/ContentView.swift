import SwiftUI

enum AppTab: Hashable {
    case explore
    case conditions
    case transit
    case restaurants
}

/// The root of the app: four tabs that share one selected place, plus the
/// signed-in Supabase session (restored from the Keychain, persisted on change).
struct ContentView: View {
    @State private var selectedTab: AppTab = .conditions
    @State private var place: Place = ContentView.savedPlace ?? .mission
    @State private var session: AuthSession? = KeychainStore.load()
    @State private var recoverySession: AuthSession?
    @State private var authMessage: String?
    @State private var showAuthAlert = false

    var body: some View {
        TabView(selection: $selectedTab) {
            ExploreView(place: $place)
                .tabItem { Label("Explore", systemImage: "map") }
                .tag(AppTab.explore)

            ConditionsView(place: $place, session: $session)
                .tabItem { Label("Conditions", systemImage: "cloud") }
                .tag(AppTab.conditions)

            TransitView(place: $place, session: $session)
                .tabItem { Label("Transit", systemImage: "bus") }
                .tag(AppTab.transit)

            RestaurantsView(place: $place)
                .tabItem { Label("Restaurants", systemImage: "fork.knife") }
                .tag(AppTab.restaurants)
        }
        .tint(Theme.accent)
        .onChange(of: place) {
            if let data = try? JSONEncoder().encode(place) {
                UserDefaults.standard.set(data, forKey: "selectedPlace")
            }
        }
        .onChange(of: session) {
            if let session {
                KeychainStore.save(session)
            } else {
                KeychainStore.delete()
            }
        }
        .onOpenURL { url in
            guard AuthSession.fromCallback(url) != nil else { return }
            AuthService.completeCallback(url) { result in
                switch result {
                case .success(let callback):
                    if callback.isRecovery {
                        recoverySession = callback.session
                    } else {
                        session = callback.session
                        authMessage = "You're signed in."
                        showAuthAlert = true
                    }
                case .failure(let error):
                    authMessage = APIError.message(for: error)
                    showAuthAlert = true
                }
            }
        }
        .sheet(item: $recoverySession) { recovery in
            ResetPasswordView(session: $session, recoverySession: recovery)
        }
        .alert("Account", isPresented: $showAuthAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(authMessage ?? "")
        }
    }
}

private extension ContentView {
    /// The place the user last picked, restored across launches.
    static var savedPlace: Place? {
        guard let data = UserDefaults.standard.data(forKey: "selectedPlace") else { return nil }
        return try? JSONDecoder().decode(Place.self, from: data)
    }
}

#Preview {
    ContentView()
}
