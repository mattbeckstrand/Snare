import SwiftUI

struct ReviewYourMusicView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedSong: Song? = nil
    @State private var showActionDialog = false
    @State private var showReviewModal = false
    @State private var showDiscoverySheet = false
    
    // Search functionality
    @State private var searchText = ""
    @State private var searchResults: [Song] = []
    @State private var isSearching = false
    @State private var showSearchResults = false
    private let musicServiceManager = MusicServiceManager.shared
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Review Your Music")
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundColor(.primary)
                                
                                Text("Search for songs or select from your recent listening history")
                                    .appTextStyle(.body)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Button(action: { dismiss() }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        // Search Bar
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                                .font(.system(size: 16, weight: .medium))
                            
                            TextField("Search for songs...", text: $searchText)
                                .textFieldStyle(PlainTextFieldStyle())
                                .font(.system(size: 16))
                                .submitLabel(.search)
                                .onSubmit {
                                    performSearch()
                                }
                            
                            if !searchText.isEmpty {
                                Button(action: {
                                    searchText = ""
                                    searchResults = []
                                    showSearchResults = false
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                        .font(.system(size: 16))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemGray6))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(showSearchResults ? Color.blue : Color.clear, lineWidth: 1)
                        )
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Content
                    if showSearchResults {
                        searchResultsView
                    } else if viewModel.isLoading {
                        loadingView
                    } else if viewModel.listeningHistory.isEmpty {
                        emptyStateView
                    } else {
                        recentlyPlayedList
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .fullScreenCover(item: $selectedSongForDetail) { song in
            NavigationView {
                NewSongDetailView(song: song)
                    .environmentObject(authViewModel)
            }
        }
        .sheet(isPresented: $showDiscoverySheet) {
            if let song = selectedSong {
                ShareDiscoverySheet(song: song) {
                    showDiscoverySheet = false
                }
            }
        }
        .sheet(isPresented: $showReviewModal) {
            if let song = selectedSong {
                UnifiedReviewView.create(
                    for: song,
                    isPresented: $showReviewModal,
                    onSuccess: {
                        // Refresh data after review is added
                        Task {
                            await viewModel.fetchListeningHistory()
                        }
                    }
                )
            }
        }
        .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
            Button("Review Song") {
                showReviewModal = true
            }
            Button("Recommend Song") { 
                showDiscoverySheet = true 
            }
            Button("Cancel", role: .cancel) { }
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.isEmpty {
                searchResults = []
                showSearchResults = false
            } else if newValue.count >= 2 {
                // Auto-search after 2 characters
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 second delay
                    if searchText == newValue { // Make sure search text hasn't changed
                        performSearch()
                    }
                }
            }
        }
        .onAppear {
            // Load user profile and listening history when view appears
            Task {
                print("🎵 [ReviewYourMusicView] View appeared, loading data...")
                // Ensure user profile is loaded first
                if viewModel.user == nil {
                    print("🎵 [ReviewYourMusicView] Loading user profile...")
                    await viewModel.fetchUserProfile()
                }
                // Then load listening history
                print("🎵 [ReviewYourMusicView] Loading listening history...")
                await viewModel.fetchListeningHistory()
                print("🎵 [ReviewYourMusicView] Data loading complete. History count: \(viewModel.listeningHistory.count)")
            }
        }
    }
    
    // MARK: - Sub-views
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("Loading your recent music...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundColor(.gray.opacity(0.5))
            Text("No recent listening history")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.gray)
            Text("Start listening to music to see your recent songs here")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var recentlyPlayedList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(Array(viewModel.listeningHistory.prefix(50).enumerated()), id: \.element.id) { index, entry in
                    if let song = entry.song {
                        recentlyPlayedRow(song: song, timestamp: entry.timestamp, index: index)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .refreshable {
            print("🎵 [ReviewYourMusicView] Pull-to-refresh triggered")
            await viewModel.fetchListeningHistory()
        }
    }
    
    private func recentlyPlayedRow(song: Song, timestamp: Date, index: Int) -> some View {
        HStack(spacing: 16) {
            // Song artwork
            MusicArtworkView(song: song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text(formatTimestamp(timestamp))
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            print("🎵 Row tapped for song: \(song.title)")
            selectedSong = song
            showActionDialog = true
        }
        .onLongPressGesture {
            print("📱 Long press for song: \(song.title)")
            selectedSong = song
            showActionDialog = true
        }
    }
    
    private func formatTimestamp(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    // MARK: - Search Functionality
    
    private var searchResultsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Search Results")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                if isSearching {
                    ProgressView()
                        .scaleEffect(0.8)
                }
                
                Spacer()
                
                Button("Back to History") {
                    searchText = ""
                    searchResults = []
                    showSearchResults = false
                }
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 24)
            
            if searchResults.isEmpty && !isSearching {
                VStack(spacing: 16) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 48))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("No songs found")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.gray)
                    Text("Try searching with different keywords")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(searchResults.enumerated()), id: \.element.id) { index, song in
                            searchResultRow(song: song, index: index)
                                .padding(.horizontal, 20)
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
        }
    }
    
    private func searchResultRow(song: Song, index: Int) -> some View {
        HStack(spacing: 16) {
            // Song artwork
            MusicArtworkView(song: song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Song info
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .appTextStyle(.body)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                Text(song.artist)
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                if !song.album.isEmpty {
                    Text(song.album)
                        .appTextStyle(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            // Platform indicator
            HStack(spacing: 4) {
                if song.spotifyId != nil {
                    Image(systemName: "music.note")
                        .font(.system(size: 12))
                        .foregroundColor(.green)
                }
                if song.appleMusicId != nil {
                    Image(systemName: "music.note")
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            print("🎵 Search result tapped for song: \(song.title)")
            selectedSong = song
            showActionDialog = true
        }
    }
    
    private func performSearch() {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        
        Task {
            isSearching = true
            showSearchResults = true
            
            do {
                print("🔍 [ReviewYourMusicView] Searching for: \(searchText)")
                let results = try await musicServiceManager.search(query: searchText)
                
                await MainActor.run {
                    searchResults = results
                    isSearching = false
                    print("🔍 [ReviewYourMusicView] Found \(results.count) search results")
                }
            } catch {
                await MainActor.run {
                    searchResults = []
                    isSearching = false
                    print("❌ [ReviewYourMusicView] Search error: \(error)")
                }
            }
        }
    }
}

#Preview {
    ReviewYourMusicView(viewModel: ProfileViewModel.shared)
        .environmentObject(AuthViewModel())
} 