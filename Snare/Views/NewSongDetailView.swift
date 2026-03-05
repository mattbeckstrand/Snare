import SwiftUI
import Supabase
import UIKit
import Kingfisher

// Global helper to get Apple Music region
fileprivate func userAppleMusicRegion() -> String {
    if let regionCode = Locale.current.region?.identifier.lowercased() {
        return regionCode
    }
    return "us"
}

struct NewSongDetailView: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var platformAuth = MusicPlatformAuthViewModel.shared
    @State private var userRating: Double = 0
    @State private var userReview: String = ""
    @State private var showCreateReviewSheet = false
    @State private var artistImageURL: String = ""
    @State private var stats: SongStats?
    @State private var isLoadingStats = false
    @State private var showListenersSheet = false
    @State private var showReviewsSheet = false
    @State private var showShareSheet = false
    @State private var showActionDialog = false
    @State private var reviews: [UserFavorite] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                // Centered artwork + title + secondary info (match album page style)
                SongInfoHeader(song: song)
                    .padding(.vertical, 10)

                // 3. Action Buttons (play button removed)
                // Action buttons section removed since play button is now on album art
                
                // 4. Primary action row then stats + histogram
                HStack(spacing: 12) {
                    Button(action: { showCreateReviewSheet = true }) {
                        HStack(spacing: 10) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 18, weight: .semibold))
                            Text("Rate Track")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(colorScheme == .light ? Color.black : Color.white)
                        )
                        .foregroundColor(colorScheme == .light ? .white : .black)
                    }
                    .buttonStyle(PlainButtonStyle())

                    OpenInProviderButton(content: .song(song), compact: true)
                        .frame(width: 52)
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 4)

                VStack(alignment: .leading, spacing: 16) {
                    RatingStatsRow(
                        averageRating: stats?.averageRating ?? 0,
                        userRating: userRating > 0 ? userRating : nil
                    )

                    RatingsView(stats: stats)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                
                // Removed stat boxes for listens/reviews/discovers per reviews-only focus
                
                // Removed legacy full-width provider button; compact button is shown next to Rate

                // 7. Community Reviews Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Commentary")
                        .appTextStyle(.sectionTitle)
                    
                    if reviews.filter { ($0.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }.isEmpty {
                        Text("No commentary yet. Be the first!")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        let textReviews = reviews.filter { ($0.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
                        let subset = Array(textReviews.prefix(3))
                        ForEach(subset.indices, id: \.self) { idx in
                            let review = subset[idx]
                            NavigationLink(destination: ReviewDetailView(favorite: review, profile: review.user)) {
                                SongReviewRow(review: review)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.vertical, 4)

                            // Add divider except after the last item
                            if idx < subset.count - 1 {
                                Divider()
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 24)
                .padding(.bottom, 8)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                FrostedIconButton(systemName: "chevron.left", action: { dismiss() })
            }

            ToolbarItem(placement: .navigationBarTrailing) {
                FrostedIconButton(systemName: "square.and.arrow.up", action: { showShareSheet = true })
                    .accessibilityLabel("Share Song")
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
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
        .fullScreenCover(isPresented: $showCreateReviewSheet) {
            UnifiedReviewView.create(for: song, isPresented: $showCreateReviewSheet) {
                // Refresh local state
                loadUserReviewAndRating()

                // Close song detail view
                dismiss()
                // Switch to Home tab to see the new review
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
        }
        .sheet(isPresented: $showShareSheet) {
            // Create a UserFavorite from the song for sharing
            let songFavorite = UserFavorite(
                id: UUID(),
                userId: "",
                itemType: "song",
                itemId: song.id.uuidString,
                displayOrder: 0,
                createdAt: Date(),
                itemMetadata: nil,
                title: song.title,
                artist: song.artist,
                album: song.album,
                review: nil,
                rating: nil,
                user: nil,
                song: song
            )
            NativeShareSheet(
                favorite: songFavorite,
                profile: nil,
                onDismiss: {
                    showShareSheet = false
                },
                onShareToDMs: { recipient in
                    // Handle DM sharing for song details if needed
                }
            )
            .presentationDetents([.fraction(0.35), .medium, .large])
            .presentationDragIndicator(.hidden)
        }
        // Discovery sheet removed per reviews-only focus
    }
    
    private func loadReviews() {
        Task {
            do {
                let fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForSong(song)
                await MainActor.run {
                    self.reviews = fetchedReviews
                }
            } catch {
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

                // Refresh data after save and navigate back to feed
                await MainActor.run {
                    self.userReview = trimmedReview

                    // Close song detail
                    dismiss()
                    // Switch to Home tab
                    NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                    // Dismiss any recent plays overlay
                    NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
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
    
    // MARK: - Open in Provider Button
    @ViewBuilder
    private var openInProviderButton: some View {
        OpenInProviderButton(content: .song(song))
    }
    
    
    // MARK: - Helper Functions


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
    @State private var commentCount: Int = 0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                // Profile avatar (no navigation link to avoid double chevrons)
                ProfileAvatar(avatarUrl: profile?.avatar_url, size: 36)
                
                // Name
                Text(profile?.displayName ?? "Anonymous")
                    .font(.subheadline.bold())
                
                // Rating stars
                if let rating = review.rating {
                    HStack(spacing: 2) {
                        ForEach(0..<5) { idx in
                            Image(systemName: Double(idx) < rating ? "star.fill" : "star")
                                .foregroundColor(.yellow)
                                .font(.system(size: 12))
                        }
                    }
                }
                
                Spacer()
            }
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.callout)
                    .lineLimit(3)
            }
        }
        .onAppear(perform: loadProfile)
        .task { await loadCommentCount() }
    }
    
    private func loadProfile() {
        Task {
            do {
                if let userId = UUID(uuidString: review.userId) {
                    self.profile = try await ProfileService.shared.fetchUserProfile(userId: userId.uuidString)
                }
            } catch {
            }
        }
    }

    private func loadCommentCount() async {
        do {
            let count = try await ReviewCommentService.shared.getCommentCount(for: String(describing: review.id))
            await MainActor.run { commentCount = count }
        } catch {
            // ignore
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
        let barMaxHeight: CGFloat = 50
        HStack(alignment: .bottom, spacing: 8) {
            // 1-star marker (left)
            Image(systemName: "star.fill")
                .foregroundColor(.yellow)
                .font(.system(size: 12))

            // Histogram
            GeometryReader { geo in
                let totalSpacing: CGFloat = 2 * 9 // 10 bars → 9 gaps
                let barWidth: CGFloat = max(12, (geo.size.width - totalSpacing) / 10)

                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<10) { idx in
                        let height = ratingsPercentages[idx] * barMaxHeight
                        Rectangle()
                            .fill(Color(.systemGray))
                            .frame(width: barWidth, height: height)
                            .cornerRadius(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .overlay(
                    Rectangle()
                        .foregroundColor(Color(.systemGray4))
                        .frame(height: 1),
                    alignment: .bottomLeading
                )
            }
            .frame(height: barMaxHeight)

            // 5-star marker (right) — no numeric average
            HStack(spacing: 2) {
                ForEach(0..<5) { _ in
                    Image(systemName: "star.fill")
                        .foregroundColor(.yellow)
                        .font(.system(size: 12))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Song Info Header (centered artwork + title + secondary info)
private struct SongInfoHeader: View {
    let song: Song
    @ObservedObject private var player = MusicServiceManager.shared
    @ObservedObject private var platformAuth = MusicPlatformAuthViewModel.shared
    @Environment(\.heroNamespace) private var heroNamespace

    var body: some View {
        VStack(alignment: .center, spacing: 12) {
            // Artwork centered (match album page sizing)
            ZStack(alignment: .bottomTrailing) {
                if let ns = heroNamespace {
                    ArtworkView(item: .song(song))
                        .frame(width: 260, height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(radius: 6)
                        .matchedGeometryEffect(id: "artwork-song-\(song.id)", in: ns)
                } else {
                    ArtworkView(item: .song(song))
                        .frame(width: 260, height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(radius: 6)
                }

                // Play/Pause overlay button
                let canPlay = player.hasAnyConnection
                let isCurrent: Bool = {
                    if let current = player.currentSong {
                        if current.id == song.id { return player.isPlaying }
                        // Fallback match by title+artist
                        return current.title == song.title && current.artist == song.artist && player.isPlaying
                    }
                    return false
                }()

                Button(action: {
                    Task {
                        if isCurrent {
                            _ = try? await MusicServiceManager.shared.pausePlayback()
                        } else {
                            _ = try? await MusicServiceManager.shared.playSong(song)
                        }
                    }
                }) {
                    Image(systemName: isCurrent ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Color.black.opacity(0.7))
                        .clipShape(Circle())
                        .shadow(radius: 2)
                }
                .disabled(!canPlay)
                .opacity(canPlay ? 1 : 0.4)
                .padding(.trailing, 10)
                .padding(.bottom, 10)
            }
            
            // Title
            Text(song.title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.top, 2)

            // Album • Artist (single line)
            HStack(spacing: 6) {
                NavigationLink(
                    destination: AlbumDetailView(
                        album: Album(
                            id: UUID(),
                            title: song.album,
                            artist: song.artist,
                            artworkUrl: song.albumArtUrl,
                            releaseDate: song.releaseDate,
                            totalTracks: nil,
                            genres: nil,
                            createdAt: Date(),
                            appleMusicId: nil,
                            spotifyId: nil,
                            previewUrl: nil,
                            externalUrls: nil
                        )
                    )
                ) {
                    Text(song.album)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Text("•")
                    .foregroundColor(.secondary)
                NavigationLink(destination: ArtistDetailView(artistName: song.artist)) {
                    Text(song.artist)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if song.isExplicit == true {
                    Text("E")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }
            .multilineTextAlignment(.center)

            // Release date (if available)
            if let date = song.releaseDate {
                Text("Released \(itemFormatter.string(from: date))")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
    }
}

private let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter
}()

// MARK: - StatCard (icon + label + value)
struct StatCard: View {
    let iconName: String
    let label: String
    let value: String
    let color: Color
    var action: (() -> Void)? = nil

    var body: some View {
        Group {
            if let action = action {
                Button(action: action) { content }
                    .buttonStyle(PlainButtonStyle())
            } else {
                content
            }
        }
    }

    private var content: some View {
        VStack(spacing: 6) {
            Image(systemName: iconName)
                .font(.system(size: 20, weight: .semibold))
            Text(label)
                .appTextStyle(.secondary)
            Text(value)
                .appTextStyle(.headline)
        }
        .foregroundColor(color)
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(0.12))
        )
    }
}

// Legacy StatBox (value + label) kept for screens that haven’t migrated to StatCard yet.
    // Replace remaining usages with StatCard and remove this struct.
struct StatBox: View {
    let value: String
    let label: String

    var body: some View {
        VStack {
            Text(value)
                .appTextStyle(.title)
                .fontWeight(.bold)
            Text(label)
                .appTextStyle(.secondary)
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
                if let url = URL(string: artistImageURL) {
                    KFImage(url)
                        .fade(duration: 0.25)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .clipped()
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
            .frame(height: 300)
            .overlay(
                LinearGradient(
                    gradient: Gradient(colors: [.clear, AppColors.background]),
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
    @ObservedObject private var player = MusicServiceManager.shared
    @ObservedObject private var platformAuth = MusicPlatformAuthViewModel.shared
    @Environment(\.openURL) private var openURL
    var body: some View {
        // Observe global player state to reflect play / pause icon
        let canPlay = player.hasAnyConnection
        let isCurrent: Bool = {
            if let current = player.currentSong {
                if current.id == song.id { return player.isPlaying }
                // Fallback: match title & artist in case IDs differ (e.g., cross-platform match)
                return current.title == song.title && current.artist == song.artist && player.isPlaying
            }
            return false
        }()
        
        // Choose URL based on user's connected platforms, prioritizing their registered platform
        let providerURL: URL? = {
            // If user has Spotify connected and song has Spotify ID, prefer Spotify
            if platformAuth.isSpotifyAuthorized, let id = song.spotifyId {
                let deepLink = URL(string: "spotify:track:\(id)")
                if let deepLink, UIApplication.shared.canOpenURL(deepLink) {
                    return deepLink
                } else {
                    return URL(string: "https://open.spotify.com/track/\(id)")
                }
            }
            // If user has Apple Music connected and song has Apple Music ID, use Apple Music
            if platformAuth.isAppleMusicAuthorized, let id = song.appleMusicId {
                return URL(string: "https://music.apple.com/\(userAppleMusicRegion())/song/\(id)")
            }
            // Fallback: try any available ID even if user isn't connected (for songs they might have access to)
            if let id = song.spotifyId {
                let deepLink = URL(string: "spotify:track:\(id)")
                if let deepLink, UIApplication.shared.canOpenURL(deepLink) {
                    return deepLink
                } else {
                    return URL(string: "https://open.spotify.com/track/\(id)")
                }
            }
            if let id = song.appleMusicId {
                return URL(string: "https://music.apple.com/\(userAppleMusicRegion())/song/\(id)")
            }
            if let str = song.externalUrls?.values.first {
                return URL(string: str)
            }
            return nil
        }()

        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(song.title)
                    .appTextStyle(.title)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.6)
                // Album first
                NavigationLink(
                    destination: AlbumDetailView(
                        album: Album(
                            id: UUID(),
                            title: song.album,
                            artist: song.artist,
                            artworkUrl: song.albumArtUrl,
                            releaseDate: song.releaseDate,
                            totalTracks: nil,
                            genres: nil,
                            createdAt: Date(),
                            appleMusicId: nil,
                            spotifyId: nil,
                            previewUrl: nil,
                            externalUrls: nil
                        )
                    )
                ) {
                    Text(song.album)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.7)
                }
                // Artist after album
                NavigationLink(destination: ArtistDetailView(artistName: song.artist)) {
                    Text(song.artist)
                        .appTextStyle(.sectionTitle)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.7)
                }
                if let date = song.releaseDate {
                    Text(date, formatter: itemFormatter)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(item: .song(song))
                    .frame(width: 150, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(radius: 6)
                
                Button(action: {
                    Task {
                        if isCurrent {
                            _ = try? await MusicServiceManager.shared.pausePlayback()
                        } else {
                            _ = try? await MusicServiceManager.shared.playSong(song)
                        }
                    }
                }) {
                    Image(systemName: isCurrent ? "pause.fill" : "play.fill")
                        .appTextStyle(.body)
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.black.opacity(0.7))
                        .clipShape(Circle())
                }
                .disabled(!canPlay)
                .opacity(canPlay ? 1 : 0.4)
                .padding(.trailing, 8)
                .padding(.bottom, 8)
            }
        }
        .padding(.horizontal)
    }
}
