//
//  ContentView.swift
//  Snare
//
//  Created by Jack Cook on 3/28/25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    
    var body: some View {
        if authViewModel.isAuthenticated && authViewModel.authState == .complete {
            // Main app tabs
            TabView {
                HomeView()
                    .tabItem {
                        Label("Home", systemImage: "house")
                    }
                
                DiscoverView()
                    .tabItem {
                        Label("Discover", systemImage: "magnifyingglass")
                    }
                
                CommunitiesView()
                    .tabItem {
                        Label("Communities", systemImage: "person.3")
                    }
                
                ProfileView()
                    .tabItem {
                        Label("Profile", systemImage: "person")
                    }
            }
        } else {
            // Auth flow (includes music platform selection)
            AuthView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
}
