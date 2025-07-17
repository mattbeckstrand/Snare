import SwiftUI

struct StatsView: View {
    @State private var selectedRange: RangeType = .allTime
    @State private var topSongs: [SongWithPlays] = []
    @State private var topAlbums: [AlbumWithPlays] = []
    @State private var topArtists: [ArtistWithPlays] = []
    @State private var isLoading = false
    @State private var error: String? = nil
    @State private var isSyncing = false
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showSongsSheet = false
    @State private var showAlbumsSheet = false
    @State private var showArtistsSheet = false
    @Environment(\.dismiss) private var dismiss
    
    enum RangeType: String, CaseIterable, Identifiable {
        case allTime = "All Time"
        case year = "This Year"
        case month = "This Month"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(.systemBackground),
                        Color(.systemGray6).opacity(0.3)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Header Section
                        headerSection
                        
                        // Time Range Picker
                        timeRangeSection
                        
                        // Sync Status
                        if isSyncing {
                            syncStatusView
                        }
                        
                        // Content
                        if isLoading {
                            loadingView
                        } else if let error = error {
                            errorView(error: error)
                        } else {
                            statsContent
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .onAppear { 
            loadStats()
            // Trigger sync when modal opens
            Task {
                await ListeningHistoryService.shared.syncAllPlatforms()
                await MainActor.run {
                    loadStats() // Reload stats after sync
                }
            }
        }
        .onChange(of: selectedRange) { _ in loadStats() }
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Listening Stats")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text("Your music journey in numbers")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                }
                Spacer()
                
                // Stats icon
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [.blue, .purple]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 60, height: 60)
                    
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(.white)
                }
            }
        }
    }
    
    // MARK: - Time Range Section
    private var timeRangeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Time Period")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Picker("Range", selection: $selectedRange) {
                ForEach(RangeType.allCases) { range in
                    Text(range.rawValue).tag(range)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
    }
    
    // MARK: - Sync Status View
    private var syncStatusView: some View {
        HStack(spacing: 12) {
            ProgressView()
                .scaleEffect(0.8)
                .tint(.blue)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Syncing Music Data")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Text("Updating your listening history...")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.2)
                .tint(.blue)
            
            Text("Loading your stats...")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
    
    // MARK: - Error View
    private func errorView(error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
            
            Text("Oops! Something went wrong")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(error)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button(action: { loadStats() }) {
                Text("Try Again")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.blue)
                    .cornerRadius(12)
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
        )
    }
    
    // MARK: - Stats Content
    private var statsContent: some View {
        VStack(spacing: 20) {
            // Summary Cards
            summaryCardsSection
            
            // Detailed Stats
            detailedStatsSection
        }
    }
    
    // MARK: - Summary Cards Section
    private var summaryCardsSection: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 16) {
            SummaryCard(
                title: "Total Songs",
                value: "\(topSongs.count)",
                icon: "music.note.list",
                color: .blue
            )
            
            SummaryCard(
                title: "Total Albums",
                value: "\(topAlbums.count)",
                icon: "opticaldisc",
                color: .purple
            )
            
            SummaryCard(
                title: "Top Artists",
                value: "\(topArtists.count)",
                icon: "person.2.fill",
                color: .green
            )
            
            SummaryCard(
                title: "Total Plays",
                value: "\(totalPlays)",
                icon: "play.circle.fill",
                color: .orange
            )
        }
    }
    
    // MARK: - Detailed Stats Section
    private var detailedStatsSection: some View {
        VStack(spacing: 16) {
            // Top Songs Card
            StatsCard(
                title: "Top Songs",
                subtitle: "Your most played tracks",
                icon: "music.note.list",
                color: .blue,
                itemCount: topSongs.count,
                action: { showSongsSheet = true }
            )
            .sheet(isPresented: $showSongsSheet) {
                StatsListSheet(title: "Top Songs", items: topSongs.map { .song($0) })
            }
            
            // Top Albums Card
            StatsCard(
                title: "Top Albums",
                subtitle: "Your favorite albums",
                icon: "opticaldisc",
                color: .purple,
                itemCount: topAlbums.count,
                action: { showAlbumsSheet = true }
            )
            .sheet(isPresented: $showAlbumsSheet) {
                StatsListSheet(title: "Top Albums", items: topAlbums.map { .album($0) })
            }
            
            // Top Artists Card
            StatsCard(
                title: "Top Artists",
                subtitle: "Your most listened artists",
                icon: "person.2.fill",
                color: .green,
                itemCount: topArtists.count,
                action: { showArtistsSheet = true }
            )
            .sheet(isPresented: $showArtistsSheet) {
                StatsListSheet(title: "Top Artists", items: topArtists.map { .artist($0) })
            }
        }
    }
    
    // MARK: - Computed Properties
    private var totalPlays: Int {
        let songPlays = topSongs.reduce(0) { $0 + $1.playCount }
        let albumPlays = topAlbums.reduce(0) { $0 + $1.playCount }
        let artistPlays = topArtists.reduce(0) { $0 + $1.playCount }
        return songPlays + albumPlays + artistPlays
    }
    
    // MARK: - Helper Methods
    private func loadStats() {
        print("[StatsView] 🔄 loadStats started for range: \(selectedRange)")
        guard let userId = authViewModel.user?.id else {
            return
        }
        let (since, limit) = rangeParams(for: selectedRange)
        isLoading = true
        Task {
            do {
                let topSongs = try await ListeningStatsService.shared.getTopSongs(userId: userId, since: since, limit: limit)
                let topAlbums = try await ListeningStatsService.shared.getTopAlbums(userId: userId, since: since, limit: limit)
                let topArtists = try await ListeningStatsService.shared.getTopArtists(userId: userId, since: since, limit: limit)
                await MainActor.run {
                    self.topSongs = topSongs
                    self.topAlbums = topAlbums
                    self.topArtists = topArtists
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.error = error.localizedDescription
                }
            }
        }
    }
    
    private func rangeParams(for range: RangeType) -> (Date?, Int) {
        let now = Date()
        var calendar = Calendar.current
        switch range {
        case .allTime:
            return (nil, 10)
        case .year:
            let startOfYear = calendar.date(from: calendar.dateComponents([.year], from: now))!
            return (startOfYear, 10)
        case .month:
            let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
            return (startOfMonth, 10)
        }
    }
}

// MARK: - Summary Card Component
struct SummaryCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.1))
                    .frame(width: 48, height: 48)
                
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(color)
            }
            
            VStack(spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
}

// MARK: - Stats Card Component
struct StatsCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let itemCount: Int
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                // Icon
                ZStack {
                    Circle()
                        .fill(color.opacity(0.1))
                        .frame(width: 48, height: 48)
                    
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(color)
                }
                
                // Content
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text(subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.secondary)
                    
                    if itemCount > 0 {
                        Text("\(itemCount) items")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(color)
                    }
                }
                
                Spacer()
                
                // Chevron
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    StatsView()
        .environmentObject(AuthViewModel())
} 