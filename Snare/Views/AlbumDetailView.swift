import SwiftUI
import Kingfisher
import Supabase
import UIKit

// MARK: - Album Detail
struct AlbumDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var platformAuth = MusicPlatformAuthViewModel.shared
    let album: Album
    @State private var userRating: Double = 0
    @State private var userReview: String = ""
    @State private var showCreateReviewSheet = false
    @State private var artistImageURL: String = ""
    @State private var stats: AlbumStats?
    @State private var coverArtUrl: String = ""
    @State private var isLoadingStats = false
    @State private var showListenersSheet = false
    @State private var showReviewsSheet = false
    @State private var showShareSheet = false
    @State private var showActionDialog = false
    @State private var showDiscoverySheet = false
    @State private var tracklist: [Song] = []
    @State private var isLoadingTracklist = false
    @State private var reviews: [UserFavorite] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Album info (title + artwork)
                AlbumInfoRow(album: album)
                    .padding(.vertical, 10)

                // Ratings Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ratings")
                        .appTextStyle(.sectionTitle)

                    RatingHistogramView(
                        averageRating: stats?.averageRating ?? 0,
                        totalRatings: stats?.reviewCount ?? 0,
                        ratingDistribution: stats?.ratingDistribution ?? [:]
                    )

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
                                Text("Share your thoughts about this album")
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
                        Button("Review Album") { showCreateReviewSheet = true }
                        Button("Share Recommendation") { showDiscoverySheet = true }
                        Button("Cancel", role: .cancel) {}
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 8)

                // Stats Cards (modern style)
                HStack(spacing: 12) {
                    StatCard(iconName: "headphones", label: "Listens", value: stats != nil ? formatCount(stats!.listenCount) : "—", color: .blue) {
                        showListenersSheet = true
                    }
                    StatCard(iconName: "star.fill", label: "Reviews", value: stats != nil ? formatCount(stats!.reviewCount) : "—", color: .green) {
                        showReviewsSheet = true
                    }
                    StatCard(iconName: "sparkles", label: "Discovers", value: stats != nil ? formatCount(stats!.shareCount) : "—", color: .purple)
                }
                .padding(.horizontal)
                .padding(.bottom, 16)
                
                // Open in Music Provider Button
                openInProviderButton
                    .padding(.horizontal)
                    .padding(.bottom, 4)

                // 4. Tracklist Section
                if !tracklist.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Tracklist")
                            .font(.title2)
                            .fontWeight(.bold)
                            .padding(.horizontal)
                        
                        TracklistView(tracks: tracklist)
                    }
                    .padding(.bottom, 8)
                }

                // 7. Community Reviews Section (Commentary) - moved to end
                VStack(alignment: .leading, spacing: 16) {
                    Text("Commentary")
                        .appTextStyle(.sectionTitle)
                    
                    if reviews.filter { (($0.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) }.isEmpty {
                        Text("No commentary yet. Be the first!")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        let textReviews = reviews.filter { (($0.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) }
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
                .accessibilityLabel("Share Album")
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .swipeToGoBack()
        .onAppear {
            loadStats()
            loadUserReviewAndRating()
            loadTracklist()
            loadReviews()
        }
        .sheet(isPresented: $showListenersSheet) {
            AlbumListenersSheet(album: album)
        }
        .sheet(isPresented: $showReviewsSheet) {
            AlbumReviewsSheet(album: album)
        }
        .sheet(isPresented: $showCreateReviewSheet) {
            UnifiedReviewView.create(for: album, isPresented: $showCreateReviewSheet) {
                loadUserReviewAndRating()

                dismiss()
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
        }
        .sheet(isPresented: $showShareSheet) {
            // Create a UserFavorite from the album for sharing
            let albumFavorite = UserFavorite(
                id: UUID(),
                userId: "",
                itemType: "album",
                itemId: album.id.uuidString,
                displayOrder: 0,
                createdAt: Date(),
                itemMetadata: nil,
                title: album.title,
                artist: album.artist,
                album: album.title,
                review: nil,
                rating: nil,
                user: nil,
                song: nil
            )
            NativeShareSheet(
                favorite: albumFavorite,
                profile: nil,
                onDismiss: {
                    showShareSheet = false
                },
                onShareToDMs: { recipient in
                    // Handle DM sharing for album details if needed
                }
            )
            .presentationDetents([.fraction(0.35), .medium, .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showDiscoverySheet) {
            ShareDiscoverySheet(album: album) {
                showDiscoverySheet = false
                // Close album detail view and switch to Home tab to see the new recommendation
                dismiss()
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .listeningHistorySynced)) { _ in
            loadStats()
        }
    }
    
    private func loadStats() {
        guard !isLoadingStats else {
            return
        }
        isLoadingStats = true
        
        Task {
            do {
                // Call the specific overload that takes title and artist
                let albumStats = try await SupabaseService.shared.fetchAlbumStats(
                    albumTitle: album.title, 
                    albumArtist: album.artist
                )
                await MainActor.run {
                    self.stats = albumStats
                    self.isLoadingStats = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingStats = false
                }
            }
        }
    }
    
    private func loadTracklist() {
        guard !isLoadingTracklist else { return }
        isLoadingTracklist = true
        
        Task {
            do {
                // Ensure Apple Music authorization
                if await AppleMusicAuthService.shared.isAuthorized() == false {
                    let status = await AppleMusicAuthService.shared.requestAuthorization()
                    guard status == .authorized else {
                        await MainActor.run { self.isLoadingTracklist = false }
                        return
                    }
                }
                
                let tracks: [Song]
                if let appleMusicId = album.appleMusicId, !appleMusicId.isEmpty {
                    tracks = try await AppleMusicService.shared.getAlbumTracks(albumId: appleMusicId)
                } else {
                    tracks = try await AppleMusicService.shared.getAlbumTracks(albumName: album.title, artistName: album.artist)
                }
                await MainActor.run {
                    self.tracklist = tracks

                    // Quick fix: if album artwork URL missing, cache artwork from first track so hero header shows image.
                    if self.coverArtUrl.isEmpty,
                       self.album.artworkUrl.isEmpty,
                       let first = tracks.first, !first.albumArtUrl.isEmpty {
                        self.coverArtUrl = first.albumArtUrl
                    }
                    self.isLoadingTracklist = false
                }
            } catch {
                await MainActor.run {
                    self.isLoadingTracklist = false
                }
            }
        }
    }

    private func loadReviews() {
        Task {
            do {
                let fetched = try await UnifiedReviewService.shared.fetchReviewsForAlbum(album)
                await MainActor.run { self.reviews = fetched }
            } catch {
            }
        }
    }

    // MARK: - Load & Save Review
    private func loadUserReviewAndRating() {
        Task {
            let reviewData = await UnifiedReviewService.shared.loadReviewData(for: album)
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
                    for: album,
                    review: trimmedReview.isEmpty ? nil : trimmedReview,
                    rating: userRating == 0 ? nil : userRating
                )

                await MainActor.run {
                    self.userReview = trimmedReview

                    dismiss()
                    NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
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
    
    // MARK: - Open in Provider Button
    @ViewBuilder
    private var openInProviderButton: some View {
        OpenInProviderAlbumButtonView(album: album)
    }
}

// MARK: - Album Stats Model
struct AlbumStats {
    let listenCount: Int
    let reviewCount: Int
    let shareCount: Int
    let averageRating: Double
    let ratingDistribution: [Double: Int]
}

// MARK: - Album Ratings View
struct AlbumRatingsView: View {
    let stats: AlbumStats?
    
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

// MARK: - Album Hero Header
struct AlbumHeroHeaderView: View {
    let album: Album
    let overrideArtworkUrl: String?
    @State private var artistImageURL: String = ""
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Base layer: artist backdrop (if available) for a nice fallback
            if !artistImageURL.isEmpty {
                KFImage(URL(string: artistImageURL))
                    .placeholder {
                        Color(.systemGray5)
                    }
                    .fade(duration: 0.25)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }

            // Foreground: album artwork view – replaces backdrop once it resolves/caches
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: overrideArtworkUrl?.isEmpty == false ? overrideArtworkUrl : album.artworkUrl)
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
        .frame(height: 300)
        .onAppear {
            Task {
                let url = await ArtistArtworkService.shared.getArtworkUrl(for: album.artist)
                await MainActor.run { self.artistImageURL = url }
            }
        }
    }
}

// MARK: - Album Info Row
private struct AlbumInfoRow: View {
    let album: Album
    
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // Left column: Title & metadata
            VStack(alignment: .leading, spacing: 6) {
                Text(album.title)
                    .font(.title).bold()
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                NavigationLink(destination: ArtistDetailView(artistName: album.artist)) {
                    Text(album.artist)
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                if let date = album.releaseDate {
                    Text(date, formatter: itemFormatter)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                if let trackCount = album.totalTracks {
                    Text("\(trackCount) tracks")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                if let genre = album.genre {
                    Text(genre)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right column: Artwork
            AlbumArtworkView(albumName: album.title, artistName: album.artist, artworkUrl: album.artworkUrl)
                .frame(width: 170, height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 6)
        }
        .padding(.horizontal)
    }
} 

// MARK: - Tracklist View
struct TracklistView: View {
    let tracks: [Song]
    
    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                NavigationLink(destination: NewSongDetailView(song: track)) {
                    TrackRow(track: track, trackNumber: index + 1)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - Track Row
struct TrackRow: View {
    let track: Song
    let trackNumber: Int
    @ObservedObject private var player = MusicServiceManager.shared
    
    var body: some View {
        // Determine playback and release states upfront
        let isReleased: Bool = {
            if let date = track.releaseDate, date > Date() { return false }
            if track.previewUrl?.isEmpty == false { return true }
            if track.duration > 0 { return true }
            return false
        }()
        let canPlay = player.hasAnyConnection
        let isCurrent = player.currentSong?.id == track.id && player.isPlaying

        return HStack(spacing: 12) {
            // Track number
            Text("\(trackNumber)")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
                .frame(width: 24, alignment: .leading)
            
            // Title & optional duration
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.body.weight(.medium))
                    .foregroundColor(isReleased ? .primary : .secondary)
                    .lineLimit(1)
                // No unreleased tag per latest requirement
            }
            
            Spacer()
            
            // Play / Pause button
            Button(action: {
                Task {
                    _ = try? await MusicServiceManager.shared.playSong(track)
                }
            }) {
                Image(systemName: isCurrent ? "pause.fill" : "play.fill")
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(6)
                    .background(Circle().fill(Color.accentColor))
            }
            .disabled(!canPlay || !isReleased)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.thinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
        )
        .opacity(isReleased ? 1 : 0.5)
    }
    
    private func formatDuration(_ durationMs: Double) -> String? {
        guard durationMs > 0 else { return nil }
        let totalSeconds = Int(durationMs / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}



// MARK: - Placeholder Sheet Views
struct AlbumListenersSheet: View {
    let album: Album
    @Environment(\.dismiss) private var dismiss
    @State private var listeners: [Profile] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    
    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView("Loading listeners…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if listeners.isEmpty {
                    Text("No listeners yet")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    List(listeners) { profile in
                        if let userID = UUID(uuidString: profile.id) {
                            NavigationLink(destination: UserProfileView(userID: userID)) {
                                HStack {
                                    ProfileAvatar.small(avatarUrl: profile.avatar_url)
                                    Text(profile.display_name ?? profile.username ?? "Unknown")
                                }
                            }
                        } else {
                            HStack {
                                ProfileAvatar.small(avatarUrl: profile.avatar_url)
                                Text(profile.display_name ?? profile.username ?? "Unknown")
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Listeners")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear(perform: loadListeners)
    }
    
    private func loadListeners() {
        Task {
            do {
                let fetched = try await SupabaseService.shared.fetchListenersForAlbum(albumTitle: album.title, albumArtist: album.artist, limit: 100)
                await MainActor.run {
                    self.listeners = fetched
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
}

struct AlbumReviewsSheet: View {
    let album: Album
    @Environment(\.dismiss) private var dismiss
    @State private var reviews: [UserFavorite] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    // Toggle to show only reviews from users the current user follows
    @State private var showFollowingOnly = false
    // Cache of following user IDs for fast lookup
    @State private var followingUserIDs: Set<String> = []
    
    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView("Loading reviews…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else if displayedReviews.isEmpty {
                    Text("No reviews yet")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    List(displayedReviews) { review in
                        NavigationLink(destination: ReviewDetailView(favorite: review, profile: review.user)) {
                            AlbumReviewRow(review: review)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Reviews")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showFollowingOnly.toggle() }) {
                        Text(showFollowingOnly ? "All" : "Following")
                    }
                }
            }
        }
        .onAppear(perform: loadReviews)
    }
    
    private var displayedReviews: [UserFavorite] {
        if showFollowingOnly {
            return reviews.filter { review in
                guard let userID = review.user?.id else { return false }
                return followingUserIDs.contains(userID)
            }
        } else {
            return reviews
        }
    }
    
    private func loadReviews() {
        Task {
            do {
                print("🎵 Loading reviews for album: '\(album.title)' by '\(album.artist)' (ID: \(album.id))")
                
                // Try to load reviews by album ID first
                var fetchedReviews: [UserFavorite] = []
                do {
                    fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForAlbum(album)
                    print("✅ Found \(fetchedReviews.count) reviews by ID")
                    
                    // If no reviews found by ID, try by title/artist as fallback
                    if fetchedReviews.isEmpty {
                        print("🔄 No reviews found by ID, trying by title/artist...")
                        do {
                            fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForAlbumByTitle(album)
                            print("✅ Found \(fetchedReviews.count) reviews by title/artist")
                        } catch {
                            print("❌ Failed to load reviews by title/artist: \(error)")
                        }
                    }
                } catch {
                    // If ID search fails completely, try to load by title and artist as fallback
                    print("❌ Failed to load reviews by ID, trying by title/artist: \(error)")
                    do {
                        fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForAlbumByTitle(album)
                        print("✅ Found \(fetchedReviews.count) reviews by title/artist")
                    } catch {
                        print("❌ Failed to load reviews by title/artist: \(error)")
                        throw error
                    }
                }
                
                // Load following profiles separately (don't fail if this fails)
                var followingProfiles: [Profile] = []
                do {
                    if let currentUser = AuthService.shared.session?.user {
                        followingProfiles = try await RelationshipService.shared.fetchFollowing(for: currentUser.id)
                    }
                } catch {
                    // Don't fail the entire function if following fails
                    print("Failed to load following profiles: \(error)")
                }

                await MainActor.run {
                    self.reviews = fetchedReviews
                    self.followingUserIDs = Set(followingProfiles.map { $0.id })
                    self.isLoading = false
                    print("🎯 Final result: \(fetchedReviews.count) reviews loaded")
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load reviews: \(error.localizedDescription)"
                    self.isLoading = false
                    print("💥 Error loading reviews: \(error)")
                }
            }
        }
    }
}

// MARK: - Album Review Row
private struct AlbumReviewRow: View {
    let review: UserFavorite
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                // Profile avatar (no navigation link to avoid double chevrons)
                ProfileAvatar.small(avatarUrl: review.user?.avatar_url ?? "")
                
                // Name
                Text(review.user?.display_name ?? review.user?.username ?? "Unknown")
                    .font(.headline)
                
                // Rating stars
                if let rating = review.rating, rating > 0 {
                    HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { index in
                            let lower = Double(index)
                            let symbol: String = {
                                if rating >= lower + 1.0 {
                                    return "star.fill"
                                } else if rating >= lower + 0.5 {
                                    return "star.leadinghalf.filled"
                                } else {
                                    return "star"
                                }
                            }()
                            Image(systemName: symbol)
                                .font(.system(size: 12))
                                .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
                        }
                    }
                }
                
                Spacer()
            }
            if let reviewText = review.review, !reviewText.isEmpty {
                Text(reviewText)
                    .font(.body)
                    .foregroundColor(.primary)
            }
        }
        .padding(.vertical, 8)
    }
}



private let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter
}()
