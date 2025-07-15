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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // 1. Hero Header
                HeroHeaderView(song: song)

                // 2. Metadata + album art row (slightly overlaps header)
                InfoRow(song: song)
                .padding(.bottom, 0)

                // 3. Action Buttons (remove share button from here)
                HStack(spacing: 0) {
                    Button(action: {
                        Task {
                            do {
                                try await AppleMusicService.shared.playSong(song)
                            } catch {
                            }
                        }
                    }) {
                        Label("Play Song", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .padding(.bottom, 25)

                // 4. Description (optional)
                // VStack(alignment: .leading, spacing: 8) {
                //     Text("About This Song")
                //         .font(.title2)
                //         .fontWeight(.bold)
                //     Text("This is a placeholder for the song description. More details about the song's background, production, and meaning would go here.")
                //         .font(.body)
                // }
                // .padding(.horizontal)

                // 5. Ratings Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ratings")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    RatingsView(stats: stats)
                    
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
                
                // 6. Stats Boxes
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


                // 7. Related News
                // VStack(alignment: .leading, spacing: 8) {
                //     Text("Related News")
                //         .font(.title2)
                //         .fontWeight(.bold)
                    
                //     Text("Placeholder for related news articles.")
                //         .font(.body)
                //         .foregroundColor(.secondary)

                // }
                // .padding(.horizontal)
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

private let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter
}()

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
            MusicArtworkView(song: song)
                .frame(width: 170, height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 6)
                .offset(y: -20)
        }
        .padding(.horizontal)
    }
}

