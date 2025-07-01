//
//  MusicHistoryDebugView.swift
//  Snare
//
//  Created by Matt Beck on 11/14/23.
//

import SwiftUI

// MARK: - Debug Music History View
struct MusicHistoryDebugView: View {
    @ObservedObject private var viewModel = ProfileViewModel.shared
    @StateObject private var platformAuthViewModel = MusicPlatformAuthViewModel.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var isDebugging = false
    @State private var debugInfo: [String] = []
    @State private var platformConnections: [PlatformConnection] = []
    @State private var showConnectPlatforms = false
    
    var body: some View {
        NavigationView {
            List {
                Section("Platform Status") {
                    HStack {
                        Text("Spotify Authorized")
                        Spacer()
                        Text(platformAuthViewModel.isSpotifyAuthorized ? "✅" : "❌")
                    }
                    
                    HStack {
                        Text("Apple Music Authorized")
                        Spacer()
                        Text(platformAuthViewModel.isAppleMusicAuthorized ? "✅" : "❌")
                    }
                    
                    HStack {
                        Text("Platform Connections")
                        Spacer()
                        Text("\(platformConnections.count)")
                    }
                    
                    Button("Connect Music Platforms") {
                        showConnectPlatforms = true
                    }
                    .buttonStyle(.bordered)
                }
                
                Section("Listening History") {
                    HStack {
                        Text("History Count")
                        Spacer()
                        Text("\(viewModel.listeningHistory.count)")
                    }
                    
                    Button("Run Full Debug Check") {
                        Task {
                            await runDebugCheck()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Test Spotify Connection") {
                        Task {
                            await testSpotifyConnection()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Test Apple Music Connection") {
                        Task {
                            await testAppleMusicConnection()
                        }
                    }
                    .disabled(isDebugging)
                    
                    Button("Reset Apple Music Cache") {
                        Task {
                            await resetAppleMusicCache()
                        }
                    }
                    .disabled(isDebugging)
                    
                    if isDebugging {
                        ProgressView("Debugging...")
                    }
                }
                
                if !debugInfo.isEmpty {
                    Section("Debug Info") {
                        ForEach(debugInfo, id: \.self) { info in
                            Text(info)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                if !platformConnections.isEmpty {
                    Section("Platform Connections") {
                        ForEach(platformConnections, id: \.id) { connection in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Platform: \(connection.platformId)")
                                    .font(.caption)
                                Text("Active: \(connection.isActive ? "Yes" : "No")")
                                    .font(.caption)
                                    .foregroundColor(connection.isActive ? .green : .red)
                                if let expires = connection.tokenExpiresAt {
                                    Text("Expires: \(expires.formatted())")
                                        .font(.caption)
                                        .foregroundColor(expires > Date() ? .green : .red)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Debug Music History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            Task {
                await loadPlatformConnections()
            }
        }
        .sheet(isPresented: $showConnectPlatforms) {
            MusicPlatformConnectView(context: .profile) {
                // Refresh platform connections after connection
                Task {
                    await loadPlatformConnections()
                }
            }
            .environmentObject(platformAuthViewModel)
        }
    }
    
    private func loadPlatformConnections() async {
        do {
            let connections = try await SupabaseService.shared.fetchUserPlatformConnectionsAsync()
            await MainActor.run {
                self.platformConnections = connections
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to load platform connections: \(error.localizedDescription)")
            }
        }
    }
    
    private func runDebugCheck() async {
        isDebugging = true
        debugInfo = []
        
        // Step 1: Check platform authorizations
        await MainActor.run {
            debugInfo.append("🔍 Checking platform authorizations...")
            debugInfo.append("Spotify: \(platformAuthViewModel.isSpotifyAuthorized ? "✅" : "❌")")
            debugInfo.append("Apple Music: \(platformAuthViewModel.isAppleMusicAuthorized ? "✅" : "❌")")
        }
        
        // Step 2: Check platform connections in database
        do {
            let connections = try await SupabaseService.shared.fetchUserPlatformConnectionsAsync()
            await MainActor.run {
                platformConnections = connections
                debugInfo.append("📊 Platform connections in DB: \(connections.count)")
                for connection in connections {
                    debugInfo.append("  - Platform \(connection.platformId): \(connection.isActive ? "Active" : "Inactive")")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch platform connections: \(error.localizedDescription)")
            }
        }
        
        // Step 3: Test Spotify access
        if platformAuthViewModel.isSpotifyAuthorized {
            do {
                let accessToken = await SpotifyAuthService.shared.getAccessToken()
                await MainActor.run {
                    debugInfo.append(accessToken != nil ? "✅ Spotify access token available" : "❌ No Spotify access token")
                }
                
                if accessToken != nil {
                    let recentTracks = try await SpotifyService.shared.getRecentlyPlayed(limit: 5)
                    await MainActor.run {
                        debugInfo.append("🎵 Spotify recent tracks: \(recentTracks.count)")
                    }
                }
            } catch {
                await MainActor.run {
                    debugInfo.append("❌ Spotify API error: \(error.localizedDescription)")
                }
            }
        }
        
        // Step 4: Test Apple Music access
        if platformAuthViewModel.isAppleMusicAuthorized {
            do {
                let recentTracks = try await AppleMusicService.shared.getRecentlyPlayed(limit: 5)
                await MainActor.run {
                    debugInfo.append("🎵 Apple Music recent tracks: \(recentTracks.count)")
                }
            } catch {
                await MainActor.run {
                    debugInfo.append("❌ Apple Music API error: \(error.localizedDescription)")
                }
            }
        }
        
        // Step 5: Test database query
        do {
            await viewModel.fetchListeningHistory()
            await MainActor.run {
                debugInfo.append("📊 Current listening history in DB: \(viewModel.listeningHistory.count)")
                for (index, item) in viewModel.listeningHistory.prefix(3).enumerated() {
                    debugInfo.append("  \(index + 1). \(item.song?.title ?? "Unknown") - \(item.timestamp.formatted())")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch listening history: \(error.localizedDescription)")
            }
        }
        
        // Step 6: Try a sync
        await MainActor.run {
            debugInfo.append("🔄 Attempting platform sync...")
        }
        
        await ListeningHistoryService.shared.syncAllPlatforms()
        
        // Step 7: Check if sync added new data
        do {
            await viewModel.fetchListeningHistory()
            await MainActor.run {
                debugInfo.append("📊 Listening history after sync:")
                debugInfo.append("   Raw entries: \(viewModel.listeningHistory.count)")
                debugInfo.append("   Unique songs: \(viewModel.listeningHistoryDisplay.count)")
                
                // Show top 5 most played songs
                let topSongs = viewModel.listeningHistoryDisplay.prefix(5)
                if !topSongs.isEmpty {
                    debugInfo.append("🎵 Top played songs:")
                    for (index, item) in topSongs.enumerated() {
                        debugInfo.append("   \(index + 1). \(item.song.title) - \(item.playCount) plays")
                    }
                }
                
                debugInfo.append("✅ Debug check complete!")
            }
        } catch {
            await MainActor.run {
                debugInfo.append("❌ Failed to fetch after sync: \(error.localizedDescription)")
            }
        }
        
        isDebugging = false
    }
    
    private func testSpotifyConnection() async {
        await MainActor.run {
            debugInfo.append("🎵 Testing Spotify connection...")
        }
        
        // Step 1: Check authorization status
        let isAuthorized = platformAuthViewModel.isSpotifyAuthorized
        await MainActor.run {
            debugInfo.append("  Authorization status: \(isAuthorized ? "✅" : "❌")")
        }
        
        if !isAuthorized {
            await MainActor.run {
                debugInfo.append("  ❌ Not authorized - please connect Spotify first")
            }
            return
        }
        
        // Step 2: Check for tokens in database
        do {
            let tokens = try await SpotifyAuthService.shared.getTokens()
            if let connection = tokens {
                await MainActor.run {
                    debugInfo.append("  ✅ Tokens found in database")
                    debugInfo.append("    Platform ID: \(connection.platformId)")
                    debugInfo.append("    Active: \(connection.isActive)")
                    if let expires = connection.tokenExpiresAt {
                        debugInfo.append("    Expires: \(expires.formatted())")
                        debugInfo.append("    Valid: \(expires > Date() ? "✅" : "❌ Expired")")
                    }
                }
            } else {
                await MainActor.run {
                    debugInfo.append("  ❌ No tokens found in database")
                    debugInfo.append("  💡 Try connecting Spotify again from Settings")
                }
                return
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ Error fetching tokens: \(error.localizedDescription)")
            }
            return
        }
        
        // Step 3: Test API access
        do {
            let accessToken = await SpotifyAuthService.shared.getAccessToken()
            if accessToken != nil {
                await MainActor.run {
                    debugInfo.append("  ✅ Access token available")
                }
                
                // Test API call
                let tracks = try await SpotifyService.shared.getRecentlyPlayed(limit: 3)
                await MainActor.run {
                    debugInfo.append("  ✅ API call successful: \(tracks.count) tracks")
                    for (index, track) in tracks.enumerated() {
                        debugInfo.append("    \(index + 1). \(track.title) - \(track.artist)")
                    }
                }
            } else {
                await MainActor.run {
                    debugInfo.append("  ❌ No access token available")
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ API test failed: \(error.localizedDescription)")
            }
        }
    }
    
    private func testAppleMusicConnection() async {
        await MainActor.run {
            debugInfo.append("🍎 Testing Apple Music connection...")
        }
        
        // Step 1: Check authorization status
        let isAuthorized = platformAuthViewModel.isAppleMusicAuthorized
        await MainActor.run {
            debugInfo.append("  Authorization status: \(isAuthorized ? "✅" : "❌")")
        }
        
        if !isAuthorized {
            await MainActor.run {
                debugInfo.append("  ❌ Not authorized - please connect Apple Music first")
                debugInfo.append("  💡 Go to Settings > Apple Music and sign in")
            }
            return
        }
        
        // Step 2: Check detailed authorization status
        let detailedStatus = await AppleMusicAuthService.shared.getCurrentAuthStatus()
        await MainActor.run {
            debugInfo.append("  Detailed status: \(detailedStatus)")
        }
        
        // Step 3: Test API access
        do {
            let tracks = try await AppleMusicService.shared.getRecentlyPlayed(limit: 3)
            await MainActor.run {
                if tracks.isEmpty {
                    debugInfo.append("  ⚠️ API call successful but no tracks returned")
                    debugInfo.append("  💡 This could mean:")
                    debugInfo.append("    - No recent playback in Apple Music app")
                    debugInfo.append("    - Using Spotify instead of Apple Music")
                    debugInfo.append("    - Privacy settings blocking access")
                    debugInfo.append("    - No active Apple Music subscription")
                } else {
                    debugInfo.append("  ✅ API call successful: \(tracks.count) tracks")
                    for (index, track) in tracks.enumerated() {
                        debugInfo.append("    \(index + 1). \(track.title) - \(track.artist)")
                    }
                }
            }
        } catch {
            await MainActor.run {
                debugInfo.append("  ❌ API test failed: \(error.localizedDescription)")
            }
        }
    }
    
    private func resetAppleMusicCache() async {
        await MainActor.run {
            debugInfo.append("🔄 Resetting Apple Music sync cache...")
        }
        
        ListeningHistoryService.shared.resetAppleMusicHeuristicCache()
        
        await MainActor.run {
            debugInfo.append("✅ Apple Music cache reset successfully")
            debugInfo.append("💡 Try running sync again to reprocess all tracks")
        }
    }
} 