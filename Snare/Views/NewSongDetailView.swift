import SwiftUI
import Supabase
import UIKit

struct NewSongDetailView: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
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
    @State private var showDiscoverySheet = false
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
                        .appTextStyle(.sectionTitle)
                    
                    RatingsView(stats: stats)
                    
                    // Combined Review / Discovery action
                    Button(action: { showActionDialog = true }) {
                        HStack(spacing: 12) {
                            // Icon with subtle background
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.15))
                                    .frame(width: 32, height: 32)
                                Image(systemName: "plus")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.accentColor)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Review or Recommend")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text("Share your thoughts about this song")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color.accentColor.opacity(0.2), lineWidth: 1.5)
                                )
                        )
                        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .confirmationDialog("What would you like to do?", isPresented: $showActionDialog, titleVisibility: .visible) {
                        Button("Review Song") { showCreateReviewSheet = true }
                        Button("Recommend Song") { showDiscoverySheet = true }
                        Button("Cancel", role: .cancel) {}
                    }

                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 8)
                
                // 5. Stat Boxes (Letterboxd-style)
                if let stats = stats {
                    HStack(spacing: 12) {
                        StatCard(iconName: "headphones", label: "Listens", value: formatCount(stats.listenCount), color: .blue) {
                            showListenersSheet = true
                        }
                        StatCard(iconName: "star.fill", label: "Reviews", value: formatCount(stats.reviewCount), color: .green) {
                            showReviewsSheet = true
                        }
                        StatCard(iconName: "sparkles", label: "Discovers", value: formatCount(stats.shareCount), color: .purple)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 16)
                }
                
                // 6. Open in Music Provider Button
                openInProviderButton
                    .padding(.horizontal)
                    .padding(.bottom, 4)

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
        .ignoresSafeArea(edges: .top)
        .swipeToGoBack()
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
            ReviewShareSheet(
                review: songFavorite,
                onDismiss: {
                    showShareSheet = false
                }
            )
        }
        .sheet(isPresented: $showDiscoverySheet) {
            ShareDiscoverySheet(song: song) {
                showDiscoverySheet = false
                // Close song detail view and switch to Home tab to see the new recommendation
                dismiss()
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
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
        // Choose URL and platform name based on user's connected platforms
        let (providerURL, platformName): (URL?, String) = {
            // If user has Spotify connected and song has Spotify ID, prefer Spotify
            if platformAuth.isSpotifyAuthorized, let id = song.spotifyId {
                let url: URL? = {
                    if let deep = URL(string: "spotify:track:\(id)"), UIApplication.shared.canOpenURL(deep) {
                        return deep
                    } else {
                        return URL(string: "https://open.spotify.com/track/\(id)")
                    }
                }()
                return (url, "Spotify")
            }
            // If user has Apple Music connected and song has Apple Music ID, use Apple Music
            if platformAuth.isAppleMusicAuthorized, let id = song.appleMusicId {
                return (URL(string: "https://music.apple.com/us/song/\(id)"), "Apple Music")
            }
            // Fallback: try any available ID even if user isn't connected
            if let id = song.spotifyId {
                let url: URL? = {
                    if let deep = URL(string: "spotify:track:\(id)"), UIApplication.shared.canOpenURL(deep) {
                        return deep
                    } else {
                        return URL(string: "https://open.spotify.com/track/\(id)")
                    }
                }()
                return (url, "Spotify")
            }
            if let id = song.appleMusicId {
                return (URL(string: "https://music.apple.com/us/song/\(id)"), "Apple Music")
            }
            return (nil, "Music App")
        }()
        
        if let url = providerURL {
            Button(action: {
                openURL(url)
            }) {
                HStack(spacing: 12) {
                    // Platform-specific icon
                    Image(systemName: platformName == "Spotify" ? "dot.radiowaves.left.and.right" : "applelogo")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(platformName == "Spotify" ? .green : .primary)
                    
                    Text("Open in \(platformName)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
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
    @State private var commentCount: Int = 0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                if let profile = profile, let userID = UUID(uuidString: profile.id) {
                    NavigationLink(destination: UserProfileView(userID: userID)) {
                        ProfileAvatar(avatarUrl: profile.avatar_url, size: 36)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    ProfileAvatar(avatarUrl: profile?.avatar_url, size: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile?.displayName ?? "Anonymous")
                        .font(.subheadline.bold())
                    if let rating = review.rating {
                        HStack(spacing: 2) {
                            ForEach(0..<5) { idx in
                                Image(systemName: Double(idx) < rating ? "star.fill" : "star")
                                    .foregroundColor(.yellow)
                                    .font(.system(size: 10))
                            }
                        }
                    }
                }
                Spacer()
                // comment badge
                if commentCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "bubble.right")
                            .font(.system(size: 11))
                        Text("\(commentCount)")
                            .appTextStyle(.caption)
                    }
                    .foregroundColor(.secondary)
                }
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
            // 1-star marker
            Image(systemName: "star.fill")
                .foregroundColor(.accentColor)
                .font(.system(size: 12))
            
            // Histogram
            GeometryReader { geo in
                let totalSpacing: CGFloat = 2 * 9 // 10 bars → 9 gaps
                let barWidth: CGFloat = max(12, (geo.size.width - totalSpacing) / 10)

                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<10) { idx in
                        let height = ratingsPercentages[idx] * barMaxHeight
                        Rectangle()
                            .fill(Color.accentColor)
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
            
            // Average rating + 5-star marker
            VStack(alignment: .center, spacing: 4) {
                Text(String(format: "%.1f", averageRating))
                    .font(.title3.bold())
                HStack(spacing: 2) {
                    ForEach(0..<5) { _ in
                        Image(systemName: "star.fill")
                            .foregroundColor(.accentColor)
                            .font(.system(size: 9))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
// TODO: Replace remaining usages with StatCard and remove this struct.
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
                if let deep = URL(string: "spotify:track:\(id)"), UIApplication.shared.canOpenURL(deep) {
                    return deep
                } else {
                    return URL(string: "https://open.spotify.com/track/\(id)")
                }
            }
            // If user has Apple Music connected and song has Apple Music ID, use Apple Music
            if platformAuth.isAppleMusicAuthorized, let id = song.appleMusicId {
                return URL(string: "https://music.apple.com/us/song/\(id)")
            }
            // Fallback: try any available ID even if user isn't connected (for songs they might have access to)
            if let id = song.spotifyId {
                if let deep = URL(string: "spotify:track:\(id)"), UIApplication.shared.canOpenURL(deep) {
                    return deep
                } else {
                    return URL(string: "https://open.spotify.com/track/\(id)")
                }
            }
            if let id = song.appleMusicId {
                return URL(string: "https://music.apple.com/us/song/\(id)")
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
                NavigationLink(destination: ArtistDetailView(artistName: song.artist)) {
                    Text(song.artist)
                        .appTextStyle(.sectionTitle)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.7)
                }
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
                        .appTextStyle(.headline)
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
                MusicArtworkView(song: song)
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

