//
//  ModernListeningHistoryView.swift
//  Snare
//
//  Created by Matt Beck on 11/14/23.
//

import SwiftUI

// MARK: - Modern Listening History View
struct ModernListeningHistoryView<ViewModel: ListeningHistoryViewModelProtocol>: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ViewModel
    @StateObject private var loadingStateManager = LoadingStateManager.shared
    @StateObject private var musicServiceManager = MusicServiceManager.shared
    @State private var showDebugView = false
    @State private var showFilterSheet = false
    @State private var showShareSheet = false
    @State private var selectedSongForSharing: Song? = nil
    @State private var selectedAlbumForSharing: Album? = nil
    @State private var selectedArtistForSharing: String? = nil
    @State private var selectedSongForDetail: Song? = nil
    
    init(viewModel: ViewModel) {
        self.viewModel = viewModel
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.white.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    simplifiedHeaderSection
                    
                    // Content
                    if loadingStateManager.isLoading {
                        enhancedLoadingView
                    } else if let errorMessage = loadingStateManager.error {
                        enhancedErrorView(errorMessage: errorMessage)
                    } else if getDisplayItemsCount() == 0 {
                        enhancedEmptyStateView
                    } else {
                        simplifiedContentSection
                    }
                    // NavigationLink for song detail navigation
                    NavigationLink(
                        destination: Group {
                            if let song = selectedSongForDetail {
                                NewSongDetailView(song: song)
                            } else {
                                EmptyView()
                            }
                        },
                        isActive: Binding(
                            get: { selectedSongForDetail != nil },
                            set: { if !$0 { selectedSongForDetail = nil } }
                        )
                    ) {
                        EmptyView()
                    }
                    .hidden()
                }
                .ignoresSafeArea(edges: .top) // Ensure content starts at the very top
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await loadListeningHistory()
            }
        }
        .onChange(of: viewModel.selectedTimePeriod) { newValue in
            viewModel.updateSelectedFilters(timePeriod: newValue, contentType: nil)
        }
        .onChange(of: viewModel.selectedContentType) { newValue in
            viewModel.updateSelectedFilters(timePeriod: nil, contentType: newValue)
        }
        .sheet(isPresented: $showDebugView) {
            MusicHistoryDebugView()
        }
        .sheet(isPresented: $showFilterSheet) {
            FilterSheetView(
                selectedTimePeriod: $viewModel.selectedTimePeriod,
                selectedContentType: $viewModel.selectedContentType
            )
        }
        .sheet(isPresented: $showShareSheet) {
            if let song = selectedSongForSharing {
                ShareDiscoverySheet(song: song) {
                    selectedSongForSharing = nil
                }
            } else if let album = selectedAlbumForSharing {
                ShareDiscoverySheet(album: album) {
                    selectedAlbumForSharing = nil
                }
            } else if let artist = selectedArtistForSharing {
                ShareDiscoverySheet(artist: artist) {
                    selectedArtistForSharing = nil
                }
            }
        }
    }
    
    // MARK: - Simplified Header Section
    private var simplifiedHeaderSection: some View {
        VStack(spacing: 0) {
            // Main Header
            VStack(spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Music Stats")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text(getEnhancedStatsText())
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    
                    // Single Filter Button
                    Button(action: { showFilterSheet = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 14, weight: .medium))
                            Text("Filter")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 20)
                                .fill(Color(.systemGray6))
                        )
                    }
                    
                    // Close Button
                    Button(action: { dismiss() }) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 36, height: 36)
                            
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.primary)
                        }
                    }
                }
                
                // Current Filter Display
                currentFilterDisplay
            }
            .padding(.horizontal, 24)
            .padding(.top, 16) // Add some top padding
            .padding(.bottom, 12)
            
            // Summary Stats Cards (only if data exists)
            if getDisplayItemsCount() > 0 {
                simplifiedSummaryStatsSection
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
            }
        }
        .background(Color.white)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color(.systemGray5)),
            alignment: .bottom
        )
    }
    
    // MARK: - Current Filter Display
    private var currentFilterDisplay: some View {
        HStack(spacing: 12) {
            // Time Period Badge
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 12, weight: .medium))
                Text(viewModel.selectedTimePeriod.rawValue)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [.black, .gray]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            
            // Content Type Badge
            HStack(spacing: 4) {
                Image(systemName: getContentTypeIcon(viewModel.selectedContentType))
                    .font(.system(size: 12, weight: .medium))
                Text(viewModel.selectedContentType.rawValue)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [.black, .gray]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            
            Spacer()
        }
    }
    
    // MARK: - Simplified Summary Stats Section
    private var simplifiedSummaryStatsSection: some View {
        HStack(spacing: 16) {
            // Total Items
            VStack(spacing: 8) {
                Text("\(getDisplayItemsCount())")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(getCurrentItemLabel())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
            )
            
            // Total Plays
            VStack(spacing: 8) {
                Text("\(getGlobalTotalPlays())")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("Plays")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
            )
        }
    }

    // Helper for dynamic label
    private func getCurrentItemLabel() -> String {
        switch viewModel.selectedContentType {
        case .songs: return "Songs"
        case .albums: return "Albums"
        case .artists: return "Artists"
        }
    }

    // MARK: - Enhanced Loading View
    private var enhancedLoadingView: some View {
        VStack(spacing: 32) {
            // Animated loading indicator
            ZStack {
                Circle()
                    .stroke(Color(.systemGray5), lineWidth: 4)
                    .frame(width: 80, height: 80)
                
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [.black, .gray]),
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .frame(width: 80, height: 80)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: UUID())
            }
            
            VStack(spacing: 12) {
                Text(loadingStateManager.loadingMessage.isEmpty ? "Analyzing Your Music" : loadingStateManager.loadingMessage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                if loadingStateManager.loadingMessage.isEmpty {
                    Text("Discovering your listening patterns and favorite tracks...")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Enhanced Error View
    private func enhancedErrorView(errorMessage: String) -> some View {
        VStack(spacing: 32) {
            // Error icon with animation
            ZStack {
                Circle()
                    .fill(Color(.systemGray6))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundColor(.orange)
            }
            
            VStack(spacing: 16) {
                Text("Unable to Load History")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                
                Text(errorMessage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            Button(action: {
                Task {
                    await loadListeningHistory()
                }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .medium))
                    Text("Try Again")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 32)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [.black, .gray]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    // MARK: - Enhanced Empty State View
    private var enhancedEmptyStateView: some View {
        VStack(spacing: 32) {
            // Empty state icon
            ZStack {
                Circle()
                    .fill(Color(.systemGray6))
                    .frame(width: 100, height: 100)
                
                Image(systemName: getEmptyStateIcon())
                    .font(.system(size: 40, weight: .light))
                    .foregroundColor(.secondary)
            }
            
            VStack(spacing: 16) {
                Text("No \(viewModel.selectedContentType.rawValue.lowercased()) found")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("Connect your music platforms and start listening to see your personalized music statistics here.")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            // Action button
            Button(action: {
                // Could navigate to music platform settings
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 16, weight: .medium))
                    Text("Connect Music Platforms")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 32)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [.black, .gray]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    // MARK: - Simplified Content Section
    @State private var scrollViewId = UUID()
    private var simplifiedContentSection: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                switch viewModel.selectedContentType {
                case .songs:
                    ForEach(Array(viewModel.songDisplayItems.enumerated()), id: \.element.id) { index, item in
                        createSimplifiedSongCard(item, rank: index + 1)
                            .padding(.horizontal, 20)
                    }
                case .albums:
                    ForEach(Array(viewModel.albumDisplayItems.enumerated()), id: \.element.id) { index, item in
                        createSimplifiedAlbumCard(item, rank: index + 1)
                            .padding(.horizontal, 20)
                    }
                case .artists:
                    ForEach(Array(viewModel.artistDisplayItems.enumerated()), id: \.element.id) { index, item in
                        createSimplifiedArtistCard(item, rank: index + 1)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.vertical, 20)
        }
        .id(scrollViewId)
        .onChange(of: viewModel.selectedTimePeriod) { _ in
            scrollViewId = UUID()
        }
        .onChange(of: viewModel.selectedContentType) { _ in
            scrollViewId = UUID()
        }
        .refreshable {
            await loadListeningHistory()
        }
    }
    
    // MARK: - Simplified Card Creators
    @ViewBuilder
    private func createSimplifiedSongCard(_ item: SongDisplayItem, rank: Int) -> some View {
        HStack(spacing: 16) {
            // Rank Badge
            ZStack {
                Circle()
                    .fill(rankColor(for: rank).opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(rankColor(for: rank))
            }
            MusicArtworkView(song: item.song)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .onTapGesture {
                    selectedSongForDetail = item.song
                }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(item.song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(item.song.artist)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text("\(item.playCount) plays")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text(formatDate(item.lastPlayed))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
            
            // Share Button
            Button(action: {
                selectedSongForSharing = item.song
                showShareSheet = true
            }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(8)
                    .background(
                        Circle()
                            .fill(Color(.systemGray6))
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createSimplifiedAlbumCard(_ item: AlbumDisplayItem, rank: Int) -> some View {
        HStack(spacing: 16) {
            // Rank Badge
            ZStack {
                Circle()
                    .fill(rankColor(for: rank).opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(rankColor(for: rank))
            }
            
            // Album Art - Create a Song object from album data for MusicArtworkView
            let albumSong = Song(
                id: UUID(),
                title: item.albumName,
                artist: item.artistName,
                album: item.albumName,
                albumArtUrl: item.albumArtUrl,
                duration: 0,
                genre: nil,
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil
            )
            MusicArtworkView(song: albumSong)
                .frame(width: 56, height: 56)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .onTapGesture {
                    // Create a Song object from album data for navigation
                    let songForNavigation = Song(
                        id: UUID(),
                        title: item.albumName,
                        artist: item.artistName,
                        album: item.albumName,
                        albumArtUrl: item.albumArtUrl,
                        duration: 0,
                        genre: nil,
                        releaseDate: nil,
                        createdAt: Date(),
                        spotifyId: nil,
                        appleMusicId: nil,
                        previewUrl: nil,
                        externalUrls: nil,
                        playedAt: nil,
                        isrc: nil
                    )
                    selectedSongForDetail = songForNavigation
                }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(item.albumName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(item.artistName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text("\(item.playCount) plays")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text(formatDate(item.lastPlayed))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
            
            // Share Button
            Button(action: {
                let album = Album(
                    id: UUID(),
                    title: item.albumName,
                    artist: item.artistName,
                    artworkUrl: item.albumArtUrl,
                    releaseDate: nil,
                    totalTracks: nil,
                    genres: nil,
                    createdAt: Date(),
                    appleMusicId: nil,
                    spotifyId: nil,
                    previewUrl: nil,
                    externalUrls: nil
                )
                selectedAlbumForSharing = album
                showShareSheet = true
            }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(8)
                    .background(
                        Circle()
                            .fill(Color(.systemGray6))
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createSimplifiedArtistCard(_ item: ArtistDisplayItem, rank: Int) -> some View {
        HStack(spacing: 16) {
            // Rank Badge
            ZStack {
                Circle()
                    .fill(rankColor(for: rank).opacity(0.1))
                    .frame(width: 40, height: 40)
                
                Text("\(rank)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(rankColor(for: rank))
            }
            
            // Artist Avatar - Use ArtistArtworkView for consistent artwork handling
            ArtistArtworkView(artistName: item.artistName)
                .frame(width: 56, height: 56)
                .cornerRadius(28) // Make it circular
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .onTapGesture {
                    // Create a Song object from artist data for navigation
                    let songForNavigation = Song(
                        id: UUID(),
                        title: item.topSong,
                        artist: item.artistName,
                        album: "",
                        albumArtUrl: "",
                        duration: 0,
                        genre: nil,
                        releaseDate: nil,
                        createdAt: Date(),
                        spotifyId: nil,
                        appleMusicId: nil,
                        previewUrl: nil,
                        externalUrls: nil,
                        playedAt: nil,
                        isrc: nil
                    )
                    selectedSongForDetail = songForNavigation
                }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(item.artistName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text("Top song: \(item.topSong)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text("\(item.playCount) plays")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text(formatDate(item.lastPlayed))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Spacer()
                }
            }
            
            Spacer()
            
            // Share Button
            Button(action: {
                selectedArtistForSharing = item.artistName
                showShareSheet = true
            }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(8)
                    .background(
                        Circle()
                            .fill(Color(.systemGray6))
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    // MARK: - Helper Views
    private func placeholderView(icon: String, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(
                LinearGradient(
                    gradient: Gradient(colors: [color.opacity(0.1), color.opacity(0.05)]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .light))
                    .foregroundColor(color)
            )
    }
    
    // MARK: - Helper Methods
    private func getContentTypeIcon(_ type: ListeningHistoryContentType) -> String {
        switch type {
        case .songs:
            return "music.note"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.circle"
        }
    }
    
    private func rankColor(for rank: Int) -> Color {
        switch rank {
        case 1: return .black
        case 2: return .gray
        case 3: return .gray
        default: return .black
        }
    }
    
    private func getEnhancedStatsText() -> String {
        let filteredCount = getDisplayItemsCount()
        let timePeriodText = viewModel.selectedTimePeriod.rawValue.lowercased()
        let contentTypeText = viewModel.selectedContentType.rawValue.lowercased()
        
        return "\(filteredCount) \(contentTypeText) • \(timePeriodText)"
    }
    
    private func getDisplayItemsCount() -> Int {
        switch viewModel.selectedContentType {
        case .songs:
            return viewModel.songDisplayItems.count
        case .albums:
            return viewModel.albumDisplayItems.count
        case .artists:
            return viewModel.artistDisplayItems.count
        }
    }
    
    private func getTotalPlays() -> Int {
        switch viewModel.selectedContentType {
        case .songs:
            return viewModel.songDisplayItems.reduce(0) { $0 + $1.playCount }
        case .albums:
            return viewModel.albumDisplayItems.reduce(0) { $0 + $1.playCount }
        case .artists:
            return viewModel.artistDisplayItems.reduce(0) { $0 + $1.playCount }
        }
    }
    
    // Helper for global play count
    private func getGlobalTotalPlays() -> Int {
        // Return the total count from the database, regardless of filters
        return viewModel.totalListeningHistoryCount
    }
    
    private func getEmptyStateIcon() -> String {
        switch viewModel.selectedContentType {
        case .songs:
            return "music.note.list"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.2"
        }
    }
    
    private func loadListeningHistory() async {
        loadingStateManager.startHistoryLoading()
        
        do {
            // Only sync if we don't have much data already
            if viewModel.listeningHistory.count < 50 {
                await musicServiceManager.quickSync()
            }
            
            // Always fetch to ensure we have the latest data
            await viewModel.fetchListeningHistory()
            
            loadingStateManager.stopHistoryLoading()
        } catch {
            loadingStateManager.setError("Failed to load listening history: \(error.localizedDescription)", for: "history")
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let displayFormatter = DateFormatter()
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)
        
        if timeInterval < 60 { // Less than 1 minute
            return "Just now"
        } else if timeInterval < 3600 { // Less than 1 hour
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 { // Less than 1 day
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else if timeInterval < 604800 { // Less than 1 week
            let days = Int(timeInterval / 86400)
            return "\(days)d ago"
        } else {
            displayFormatter.dateStyle = .short
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }
    }
    
    private func getSourceDisplayName(_ source: String) -> String? {
        switch source.lowercased() {
        case "apple_music":
            return "AM"
        case "spotify":
            return "SP"
        default:
            return nil
        }
    }
    
    private func getSourcesDisplayText(_ sources: Set<String>) -> String {
        let sourceEmojis = sources.compactMap { getSourceDisplayName($0) }
        return sourceEmojis.joined(separator: " ")
    }
}

// MARK: - Filter Sheet View
struct FilterSheetView: View {
    @Binding var selectedTimePeriod: ListeningHistoryTimePeriod
    @Binding var selectedContentType: ListeningHistoryContentType
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                TimePeriodSection(selectedTimePeriod: $selectedTimePeriod)
                ContentTypeSection(selectedContentType: $selectedContentType)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Filter Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black)
                }
            }
        }
    }
}

private struct TimePeriodSection: View {
    @Binding var selectedTimePeriod: ListeningHistoryTimePeriod
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Time Period")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.primary)
            LazyVGrid(columns: [GridItem(.flexible())], spacing: 12) {
                ForEach(ListeningHistoryTimePeriod.allCases, id: \.self) { period in
                    TimePeriodButton(period: period, selectedTimePeriod: $selectedTimePeriod)
                }
            }
        }
    }
}

private struct TimePeriodButton: View {
    let period: ListeningHistoryTimePeriod
    @Binding var selectedTimePeriod: ListeningHistoryTimePeriod
    var body: some View {
        Button(action: { selectedTimePeriod = period }) {
            HStack {
                Text(period.rawValue)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(selectedTimePeriod == period ? .white : .primary)
                Spacer()
                if selectedTimePeriod == period {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        selectedTimePeriod == period ?
                            AnyShapeStyle(LinearGradient(
                                gradient: Gradient(colors: [.black, .gray]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )) :
                            AnyShapeStyle(Color(.systemGray6))
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

private struct ContentTypeSection: View {
    @Binding var selectedContentType: ListeningHistoryContentType
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Content Type")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.primary)
            LazyVGrid(columns: [GridItem(.flexible())], spacing: 12) {
                ForEach(ListeningHistoryContentType.allCases, id: \.self) { type in
                    ContentTypeButton(type: type, selectedContentType: $selectedContentType)
                }
            }
        }
    }
}

private struct ContentTypeButton: View {
    let type: ListeningHistoryContentType
    @Binding var selectedContentType: ListeningHistoryContentType
    var body: some View {
        Button(action: { selectedContentType = type }) {
            HStack {
                Image(systemName: getContentTypeIcon(type))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(selectedContentType == type ? .white : .primary)
                Text(type.rawValue)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(selectedContentType == type ? .white : .primary)
                Spacer()
                if selectedContentType == type {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        selectedContentType == type ?
                            AnyShapeStyle(LinearGradient(
                                gradient: Gradient(colors: [.black, .gray]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )) :
                            AnyShapeStyle(Color(.systemGray6))
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
    private func getContentTypeIcon(_ type: ListeningHistoryContentType) -> String {
        switch type {
        case .songs:
            return "music.note"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.circle"
        }
    }
}

#Preview {
    ModernListeningHistoryView(viewModel: ProfileViewModel.shared)
} 
