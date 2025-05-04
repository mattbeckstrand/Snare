import SwiftUI

struct ContentView: View {
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    
    var body: some View {
        if !platformAuthViewModel.isSpotifyAuthorized && !platformAuthViewModel.isAppleMusicAuthorized {
            MusicPlatformConnectView()
                .environmentObject(platformAuthViewModel)
        } else {
            NavigationStack {
                TabView {
                    HomeView()
                        .tabItem { Label("Home", systemImage: "house") }
                    DiscoverView()
                        .tabItem { Label("Discover", systemImage: "magnifyingglass") }
                    ProfileView()
                        .tabItem { Label("Profile", systemImage: "person") }
                }
            }
            .environmentObject(platformAuthViewModel)
        }
    }
}

#Preview {
    ContentView()
} 