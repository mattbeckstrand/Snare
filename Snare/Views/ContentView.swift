import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    var userProfile: Profile?
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    
    var body: some View {
        NavigationStack {
            TabView {
                HomeView()
                    .tabItem { Label("Home", systemImage: "house") }
                DiscoverView()
                    .tabItem { Label("Discover", systemImage: "magnifyingglass") }
                ProfileView(homeViewModel: HomeViewModel())
                    .tabItem { Label("Profile", systemImage: "person") }
            }
        }
        .environmentObject(platformAuthViewModel)
    }
}

#Preview {
    ContentView()
} 