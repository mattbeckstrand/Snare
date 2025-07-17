import SwiftUI
import Supabase

struct NewSongDetailView: View {
    let song: Song
    @State private var userRating: Double = 0
    @State private var userReview: String = ""
    @State private var showCreateReviewSheet = false
    @State private var artistImageURL: String = ""
    @State private var stats: SongStats?
    @State private var isLoadingStats = false
    @State private var showListenersSheet = false
    @State private var showReviewsSheet = false
    @State private var showShareSheet = false
    @State private var reviews: [UserFavorite] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                // 1. Hero Header with Artist Background
                HeroHeaderView(song: song)
                
                // 2. Metadata + album art row (slightly overlaps header)
                InfoRow(song: song)
                .padding(.bottom, 0)
                .offset(y: -20)

                // 3. Action Buttons (play button removed)
                // Action buttons section removed since play button is now on album art
                
                // 4. Ratings Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ratings")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    RatingsView(stats: stats)
                    
                    // Button to open the full review sheet (rating slider removed)
                    Button(action: { showCreateReviewSheet = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: userReview.isEmpty ? "plus.circle" : "pencil.circle")
                            Text(userReview.isEmpty ? "Review this Song" : "Edit Your Review")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PlainButtonStyle())

                }
                .padding(.horizontal)
                .padding(.top, 0) // tighter to album art
                .padding(.bottom, 20) // larger gap before stat boxes
                
                // 5. Stat Boxes (Letterboxd-style)
                if let stats = stats {
                    HStack(spacing: 12) {
                        Button(action: { showListenersSheet = true }) {
                            StatBox(value: formatCount(stats.listenCount), label: "Listens")
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: { showReviewsSheet = true }) {
                            StatBox(value: formatCount(stats.reviewCount), label: "Reviews")
                        }
                        .buttonStyle(PlainButtonStyle())

                        StatBox(value: formatCount(stats.shareCount), label: "Discovers")
                    }
                    .padding(.horizontal)
                }

                // 6. Community Reviews Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Community Reviews")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    if reviews.isEmpty {
                        Text("No reviews yet. Be the first!")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        ForEach(reviews.prefix(3)) { review in
                            NavigationLink(destination: ReviewDetailView(favorite: review, profile: review.user)) {
                                SongReviewRow(review: review)
                            }
                            .buttonStyle(PlainButtonStyle())
                            Divider()
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20) // larger gap before community reviews
            }
        }
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showShareSheet = true }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                }
                .accessibilityLabel("Share Song")
            }
        }
        .ignoresSafeArea(edges: .top)
        .onAppear {
            loadStats()
            loadUserReviewAndRating()
            loadReviews()
        }
        .sheet(isPresented: $showListenersSheet) {
            SongListenersSheet(song: song)
        }
        .sheet(isPresented: $showReviewsSheet) {
            SongReviewsSheet(song: song)
        }
        .sheet(isPresented: $showCreateReviewSheet) {
            UnifiedReviewView.create(for: song, isPresented: $showCreateReviewSheet) {
                loadUserReviewAndRating()
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareDiscoverySheet(song: song)
        }
    }
    
    private func loadReviews() {
        Task {
            do {
                let fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForSong(song)
                await MainActor.run {
                    self.reviews = fetchedReviews
                }
            } catch {
                print("Error loading reviews: \(error)")
            }
        }
    }
    
    private func loadStats() {
        guard !isLoadingStats else { return }
        isLoadingStats = true
        
        Task {
            do {
                let songStats = try await SupabaseService.shared.fetchSongStats(songId: song.id)
                await MainActor.run {
                    self.stats = songStats
                    self.isLoadingStats = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingStats = false
                }
            }
        }
    }

    // MARK: - Load & Save Review
    private func loadUserReviewAndRating() {
        Task {
            let reviewData = await UnifiedReviewService.shared.loadReviewData(for: song)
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
                    for: song,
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

    private func formatDuration(_ duration: Double) -> String {
        let totalSeconds = Int(duration / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Stats Bar
struct StatsBar: View {
    let stats: SongStats
    var onListenersTapped: () -> Void
    var onReviewsTapped: () -> Void

    var body: some View {
        HStack {
            Button(action: onListenersTapped) {
                HStack(spacing: 4) {
                    Image(systemName: "headphones")
                    Text(formatStat(stats.listenCount))
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()

            Button(action: onReviewsTapped) {
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                    Text(formatStat(stats.reviewCount))
                }
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "arrowshape.turn.up.right.fill")
                Text(formatStat(stats.shareCount))
            }
        }
        .font(.subheadline)
        .foregroundColor(.secondary)
        .padding(.vertical, 12)
        .padding(.horizontal, 20)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }

    private func formatStat(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        } else {
            return "\(count)"
        }
    }
}

// MARK: - Song Review Row
struct SongReviewRow: View {
    let review: UserFavorite
    @State private var profile: Profile?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ProfileAvatar(avatarUrl: profile?.avatar_url, size: 40)
                VStack(alignment: .leading) {
                    Text(profile?.displayName ?? "Anonymous")
                        .font(.headline)
                    if let rating = review.rating {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { idx in
                                Image(systemName: Double(idx) < rating ? "star.fill" : "star")
                                    .foregroundColor(.yellow)
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.body)
                    .lineLimit(3)
            }
        }
        .onAppear(perform: loadProfile)
    }
    
    private func loadProfile() {
        Task {
            do {
                if let userId = UUID(uuidString: review.userId) {
                    self.profile = try await ProfileService.shared.fetchUserProfile(userId: userId.uuidString)
                }
            } catch {
                print("Failed to load profile for review: \(error)")
            }
        }
    }
}

struct RatingsView: View {
    let stats: SongStats?
    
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
            
            VStack(spacing: 4) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<10) { index in
                        let isFullStar = (index + 1) % 2 == 0
                        VStack(spacing: 4) {
                            if isFullStar {
                                Image(systemName: "\((index + 1) / 2).star.fill")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(height: ratingsPercentages[index] * 60)
                                .cornerRadius(3)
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

private let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter
}()

// MARK: - StatBox (restored for compatibility with other views)
struct StatBox: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack {
            Text(value)
                .font(.title)
                .fontWeight(.bold)
            Text(label)
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

// MARK: - Hero Header
struct HeroHeaderView: View {
    let song: Song
    @State private var artistImageURL: String = ""
    @State private var isLoadingArtistImage = true
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Artist image or fallback to album artwork
            Group {
                if !artistImageURL.isEmpty {
                    CachedAsyncImage(urlString: artistImageURL) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        // Show a loading state instead of album art
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                            .overlay(
                                ProgressView()
                                    .scaleEffect(1.2)
                                    .foregroundColor(.white)
                            )
                    }
                } else {
                    // Show a loading state instead of album art
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .overlay(
                            ProgressView()
                                .scaleEffect(1.2)
                                .foregroundColor(.white)
                        )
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
            
            // Nothing in bottom overlay now – album art handled below header
        }
        .frame(height: 300)
        .onAppear {
            // Fetch the artist artwork immediately when header appears
            Task {
                let url = await ArtistArtworkService.shared.getArtworkUrl(for: song.artist)
                await MainActor.run { 
                    self.artistImageURL = url
                    self.isLoadingArtistImage = false
                }
            }
        }
    }
}

// MARK: - Info Row (metadata + album art)
private struct InfoRow: View {
    let song: Song
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(song.title)
                    .font(.title).bold()
                Text(song.artist)
                    .font(.title3)
                    .foregroundColor(.secondary)
                Text(song.album)
                    .font(.headline)
                    .foregroundColor(.secondary)
                if let date = song.releaseDate {
                    Text(date, formatter: itemFormatter)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            ZStack(alignment: .bottomTrailing) {
                MusicArtworkView(song: song)
                    .frame(width: 170, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(radius: 6)
                
                Button(action: {
                    Task {
                        do {
                            try await AppleMusicService.shared.playSong(song)
                        } catch {
                        }
                    }
                }) {
                    Image(systemName: "play.fill")
                        .appTextStyle(.body)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.7))
                        .clipShape(Circle())
                }
                .padding(.trailing, 8)
                .padding(.bottom, 8)
            }
        }
        .padding(.horizontal)
    }
}

