import SwiftUI
import Kingfisher
import Supabase
import UIKit

// MARK: - Artist Detail
struct ArtistDetailView: View {
    let artistName: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var platformAuth = MusicPlatformAuthViewModel.shared
    @State private var userRating: Double = 0
    @State private var userReview: String = ""
    @State private var showCreateReviewSheet = false
    @State private var artistImageURL: String = ""
    @State private var stats: ArtistStats?
    @State private var isLoadingStats = false
    @State private var showListenersSheet = false
    @State private var showReviewsSheet = false
    @State private var showShareSheet = false
    @State private var showActionDialog = false
    @State private var showDiscoverySheet = false
    @State private var discography: [Album] = []
    @State private var isLoadingDiscography = false
    @State private var topSongs: [Song] = []
    @State private var isLoadingTopSongs = false
    @State private var reviews: [UserFavorite] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // 1. Hero Header
                ArtistHeroHeaderView(artistName: artistName)

                // 2. Artist Info Row (simple name & type)
                VStack(alignment: .leading, spacing: 6) {
                    Text(artistName)
                        .font(.title).bold()
                    Text("Artist")
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal)

                // 4. Top Songs Section (first content block)
                if !topSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Top Songs")
                            .font(.title2)
                            .padding(.horizontal)
                        
                        TopSongsView(songs: topSongs)
                    }
                    .padding(.bottom, 8)
                }

                // 5. Albums Section (renamed)
                if !discography.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Albums")
                            .font(.title2)
                            .padding(.horizontal)
                        
                        DiscographyView(albums: discography)
                    }
                    .padding(.bottom, 8)
                }

                // 6. Ratings Section (matches Song Detail layout)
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
                                Text("Share your thoughts about this artist")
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
                        Button("Review Artist") { showCreateReviewSheet = true }
                        Button("Share Recommendation") { showDiscoverySheet = true }
                        Button("Cancel", role: .cancel) {}
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 8)

                // 8. Stats Cards (modern style)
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
                
                // Open in Music Provider Button
                openInProviderButton
                    .padding(.horizontal)
                    .padding(.bottom, 4)

                // 9. Community Reviews Section (Commentary) - moved to end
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
                        ForEach(subset.indices, id: \ .self) { idx in
                            let review = subset[idx]
                            NavigationLink(destination: ReviewDetailView(favorite: review, profile: review.user)) {
                                SongReviewRow(review: review)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(.vertical, 4)
                            if idx < subset.count - 1 { Divider() }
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
                    .accessibilityLabel("Share Artist")
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .ignoresSafeArea(edges: .top)
        .swipeToGoBack()
        .onAppear {
            loadStats()
            loadUserReviewAndRating()
            loadDiscography()
            loadTopSongs()
            loadReviews()
        }
        .sheet(isPresented: $showListenersSheet) {
            ArtistListenersSheet(artistName: artistName)
        }
        .sheet(isPresented: $showReviewsSheet) {
            ArtistReviewsSheet(artistName: artistName)
        }
        .sheet(isPresented: $showCreateReviewSheet) {
            UnifiedReviewView.create(for: artistName, isPresented: $showCreateReviewSheet) {
                // Refresh local state
                loadUserReviewAndRating()

                // Close artist detail and jump to Home feed
                dismiss()
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
        }
        .sheet(isPresented: $showShareSheet) {
            // Create a UserFavorite from the artist for sharing
            let artistFavorite = UserFavorite(
                id: UUID(),
                userId: "",
                itemType: "artist",
                itemId: artistName,
                displayOrder: 0,
                createdAt: Date(),
                itemMetadata: nil,
                title: artistName,
                artist: artistName,
                album: nil,
                review: nil,
                rating: nil,
                user: nil,
                song: nil
            )
            NativeShareSheet(
                favorite: artistFavorite,
                profile: nil,
                onDismiss: {
                    showShareSheet = false
                },
                onShareToDMs: { recipient in
                    // Handle DM sharing for artist details if needed
                }
            )
            .presentationDetents([.fraction(0.35), .medium, .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showDiscoverySheet) {
            ShareDiscoverySheet(artist: artistName) {
                showDiscoverySheet = false
                // Close artist detail view and switch to Home tab to see the new recommendation
                dismiss()
                NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])
                NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
            }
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

    private func loadReviews() {
        Task {
            do {
                let fetched = try await UnifiedReviewService.shared.fetchReviewsForArtist(artistName)
                await MainActor.run { self.reviews = fetched }
            } catch { }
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

                // Refresh data after save and navigate to Home feed
                await MainActor.run {
                    self.userReview = trimmedReview

                    // Close the artist detail view so Home feed is visible
                    dismiss()
                    // 🔄 Switch to Home tab to show the new review just like songs/albums
                    NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])

                    // Ask any RecentPlays sheet / story view to close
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
        OpenInProviderArtistButtonView(artistName: artistName)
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
                    KFImage(URL(string: artistImageURL))
                        .placeholder {
                            ArtistPlaceholderView()
                        }
                        .fade(duration: 0.25)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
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

// MARK: - Artist Info Row no longer needed (carousel removed)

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
        .contentShape(Rectangle())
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
                        AlbumCard(album: album, width: 140, height: 140)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal)
        }
    }
}

// MARK: - Album Card (using shared component)
// AlbumCard is defined in Views/Shared/Components.swift

// MARK: - Artist Avatar View
struct ArtistAvatarView: View {
    let artistName: String
    @State private var artistImageURL: String = ""
    
    var body: some View {
        Group {
            if !artistImageURL.isEmpty {
                KFImage(URL(string: artistImageURL))
                    .placeholder {
                        ArtistPlaceholderView()
                    }
                    .fade(duration: 0.25)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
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
                let fetched = try await SupabaseService.shared.fetchListenersForArtist(artistName: artistName)
                await MainActor.run {
                    self.listeners = fetched
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load listeners"
                    self.isLoading = false
                }
            }
        }
    }
}

struct ArtistReviewsSheet: View {
    let artistName: String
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
                            ArtistReviewRow(review: review)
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
                print("🎵 Loading reviews for artist: '\(artistName)'")
                
                // Try to load reviews by artist name
                let fetchedReviews = try await UnifiedReviewService.shared.fetchReviewsForArtist(artistName)
                print("✅ Found \(fetchedReviews.count) reviews for artist")
                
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

// MARK: - Artist Review Row
private struct ArtistReviewRow: View {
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

// MARK: - Date Formatter Extension
extension DateFormatter {
    static let year: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter
    }()
}
