import SwiftUI
import Supabase

struct ArtistDetailView: View {
    let artistName: String
    @State private var userRating: Double = 0
    @State private var userReview: String = ""
    @State private var showCreateReviewSheet = false
    @State private var artistImageURL: String = ""
    @State private var stats: ArtistStats?
    @State private var isLoadingStats = false
    @State private var showListenersSheet = false
    @State private var showReviewsSheet = false
    @State private var showShareSheet = false
    @State private var discography: [Album] = []
    @State private var isLoadingDiscography = false
    @State private var topSongs: [Song] = []
    @State private var isLoadingTopSongs = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // 1. Hero Header
                ArtistHeroHeaderView(artistName: artistName)

                // 2. Artist Info Row
                ArtistInfoRow(artistName: artistName)
                    .padding(.bottom, 0)

                // 3. Action Buttons
                HStack(spacing: 0) {
                    Button(action: {
                        Task {
                            do {
                                try await AppleMusicService.shared.playArtist(artistName)
                            } catch {
                                // Handle error
                            }
                        }
                    }) {
                        Label("Play Artist", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .padding(.bottom, 25)

                // 4. Top Songs Section
                if !topSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Popular Songs")
                            .font(.title2)
                            .fontWeight(.bold)
                            .padding(.horizontal)
                        
                        TopSongsView(songs: topSongs)
                    }
                    .padding(.bottom, 20)
                }

                // 5. Discography Section
                if !discography.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Discography")
                            .font(.title2)
                            .fontWeight(.bold)
                            .padding(.horizontal)
                        
                        DiscographyView(albums: discography)
                    }
                    .padding(.bottom, 20)
                }

                // 6. Ratings Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ratings")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    ArtistRatingsView(stats: stats)
                    
                    Divider()
                    
                    VStack(spacing: 12) {
                        Text("Your Rating")
                            .font(.headline)
                        StarRatingSliderView(
                            rating: $userRating,
                            size: 32,
                            onRatingChanged: { newRating in
                                self.userRating = newRating
                                saveReview()
                            }
                        )

                        // Button to open full review modal
                        Button(action: { showCreateReviewSheet = true }) {
                            Text(userReview.isEmpty ? "Leave a Full Review" : "Edit Full Review")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal)
                
                // 7. Stats Boxes
                HStack(spacing: 16) {
                    Button(action: { showListenersSheet = true }) {
                        StatBox(value: stats != nil ? formatCount(stats!.listenCount) : "—", label: "Listens")
                    }
                    .buttonStyle(PlainButtonStyle())
                    Button(action: { showReviewsSheet = true }) {
                        StatBox(value: stats != nil ? formatCount(stats!.reviewCount) : "—", label: "Reviews")
                    }
                    .buttonStyle(PlainButtonStyle())
                    StatBox(value: stats != nil ? formatCount(stats!.shareCount) : "—", label: "Shares")
                }
                .padding(.horizontal)
            }
        }
        .navigationTitle(artistName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showShareSheet = true }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("Share Artist")
            }
        }
        .ignoresSafeArea(edges: .top)
        .onAppear {
            loadStats()
            loadUserReviewAndRating()
            loadDiscography()
            loadTopSongs()
        }
        .sheet(isPresented: $showListenersSheet) {
            ArtistListenersSheet(artistName: artistName)
        }
        .sheet(isPresented: $showReviewsSheet) {
            ArtistReviewsSheet(artistName: artistName)
        }
        .sheet(isPresented: $showCreateReviewSheet) {
            UnifiedReviewView.create(for: artistName, isPresented: $showCreateReviewSheet) {
                loadUserReviewAndRating()
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareDiscoverySheet(artist: artistName)
        }
    }
    
    private func loadStats() {
        guard !isLoadingStats else { return }
        isLoadingStats = true
        
        Task {
            do {
                let artistStats = try await SupabaseService.shared.fetchArtistStats(artistName: artistName)
                await MainActor.run {
                    self.stats = artistStats
                    self.isLoadingStats = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingStats = false
                }
            }
        }
    }
    
    private func loadDiscography() {
        guard !isLoadingDiscography else { return }
        isLoadingDiscography = true
        
        Task {
            do {
                let albums = try await AppleMusicService.shared.getArtistAlbums(artistName: artistName)
                await MainActor.run {
                    self.discography = albums
                    self.isLoadingDiscography = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingDiscography = false
                }
            }
        }
    }
    
    private func loadTopSongs() {
        guard !isLoadingTopSongs else { return }
        isLoadingTopSongs = true
        
        Task {
            do {
                let songs = try await AppleMusicService.shared.getArtistTopSongs(artistName: artistName)
                await MainActor.run {
                    self.topSongs = songs
                    self.isLoadingTopSongs = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingTopSongs = false
                }
            }
        }
    }

    // MARK: - Load & Save Review
    private func loadUserReviewAndRating() {
        Task {
            let reviewData = await UnifiedReviewService.shared.loadReviewData(for: artistName)
            await MainActor.run {
                self.userReview = reviewData.review
                self.userRating = reviewData.rating
            }
        }
    }

    private func saveReview() {
        let trimmedReview = userReview.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            do {
                try await UnifiedReviewService.shared.updateReview(
                    for: artistName,
                    review: trimmedReview.isEmpty ? nil : trimmedReview,
                    rating: userRating == 0 ? nil : userRating
                )

                // Refresh data after save
                await MainActor.run {
                    self.userReview = trimmedReview
                }
            } catch {
                // Error handling could be added later
            }
        }
    }

    private func formatCount(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        } else {
            return "\(count)"
        }
    }
}

// MARK: - Artist Stats Model
struct ArtistStats {
    let listenCount: Int
    let reviewCount: Int
    let shareCount: Int
    let averageRating: Double
    let ratingDistribution: [Double: Int]
}

// MARK: - Artist Ratings View
struct ArtistRatingsView: View {
    let stats: ArtistStats?
    
    private var averageRating: Double {
        stats?.averageRating ?? 0
    }
    private var totalRatings: Int {
        stats?.reviewCount ?? 0
    }
    private let ratingSteps: [Double] = (1...10).map { Double($0) / 2.0 } // [0.5, 1.0 ... 5.0]

    private var ratingsPercentages: [Double] {
        guard let stats = stats, totalRatings > 0 else { return Array(repeating: 0.0, count: 10) }
        return ratingSteps.map { ratingValue in
            Double(stats.ratingDistribution[ratingValue] ?? 0) / Double(totalRatings)
        }
    }
    
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading) {
                Text(String(format: "%.1f", averageRating))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("out of 5")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<10) { index in
                        let isFullStar = (index + 1) % 2 == 0
                        VStack(spacing: 4) {
                            Rectangle()
                                .fill(Color.accentColor.opacity(isFullStar ? 0.6 : 0.3))
                                .frame(height: ratingsPercentages[index] * 60)
                                .cornerRadius(3)
                            if isFullStar {
                                Image(systemName: "\((index + 1) / 2).star.fill")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                
                Rectangle()
                    .frame(height: 1)
                    .foregroundColor(Color(.systemGray4))
            }
        }
    }
}

// MARK: - Artist Hero Header
struct ArtistHeroHeaderView: View {
    let artistName: String
    @State private var artistImageURL: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if !artistImageURL.isEmpty {
                    CachedAsyncImage(urlString: artistImageURL) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        ArtistPlaceholderView()
                    }
                } else {
                    ArtistPlaceholderView()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 300)
            .clipped()
            .overlay(
                LinearGradient(
                    gradient: Gradient(colors: [.clear, Color(.systemBackground)]),
                    startPoint: .center,
                    endPoint: .bottom
                )
            )
        }
        .frame(height: 300)
        .onAppear {
            Task {
                let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                await MainActor.run { self.artistImageURL = url }
            }
        }
    }
}

// MARK: - Artist Info Row
private struct ArtistInfoRow: View {
    let artistName: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(artistName)
                    .font(.title).bold()
                Text("Artist")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
            Spacer()
            ArtistAvatarView(artistName: artistName)
                .frame(width: 170, height: 170)
                .clipShape(Circle())
                .shadow(radius: 6)
                .offset(y: -20)
        }
        .padding(.horizontal)
    }
}

// MARK: - Top Songs View
struct TopSongsView: View {
    let songs: [Song]
    
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(songs.prefix(5).enumerated()), id: \.element.id) { index, song in
                NavigationLink(destination: NewSongDetailView(song: song)) {
                    PopularSongRow(song: song, rank: index + 1)
                }
                .buttonStyle(PlainButtonStyle())
                
                if index < min(songs.count - 1, 4) {
                    Divider()
                        .padding(.horizontal)
                }
            }
        }
        .padding(.horizontal)
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }
}

// MARK: - Popular Song Row
struct PopularSongRow: View {
    let song: Song
    let rank: Int
    
    var body: some View {
        HStack {
            Text("\(rank)")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 20, alignment: .leading)
            
            MusicArtworkView(song: song)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.album)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal)
    }
}

// MARK: - Discography View
struct DiscographyView: View {
    let albums: [Album]
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(albums) { album in
                    NavigationLink(destination: AlbumDetailView(album: album)) {
                        AlbumCard(album: album)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal)
        }
    }
}

// MARK: - Album Card
struct AlbumCard: View {
    let album: Album
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                .frame(width: 140, height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 4)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                if let releaseDate = album.releaseDate {
                    Text(DateFormatter.year.string(from: releaseDate))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 140, alignment: .leading)
        }
    }
}

// MARK: - Artist Avatar View
struct ArtistAvatarView: View {
    let artistName: String
    @State private var artistImageURL: String = ""
    
    var body: some View {
        Group {
            if !artistImageURL.isEmpty {
                CachedAsyncImage(urlString: artistImageURL) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    ArtistPlaceholderView()
                }
            } else {
                ArtistPlaceholderView()
            }
        }
        .onAppear {
            Task {
                let url = await ArtistArtworkService.shared.getArtworkUrl(for: artistName)
                await MainActor.run { self.artistImageURL = url }
            }
        }
    }
}

// MARK: - Artist Placeholder View
struct ArtistPlaceholderView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(.systemGray5))
            .overlay(
                Image(systemName: "person.2.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.gray)
            )
    }
}

// MARK: - Placeholder Sheet Views
struct ArtistListenersSheet: View {
    let artistName: String
    
    var body: some View {
        NavigationView {
            Text("Artist Listeners - Coming Soon")
                .navigationTitle("Listeners")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ArtistReviewsSheet: View {
    let artistName: String
    
    var body: some View {
        NavigationView {
            SimpleReviewFeed.artistReviews(startingWith: artistName, title: "Artist Reviews")
                .navigationTitle("Reviews")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Date Formatter Extension
extension DateFormatter {
    static let year: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter
    }()
}