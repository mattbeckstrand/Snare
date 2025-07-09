import SwiftUI
import UIKit
import Combine

// MARK: - Vertical Scroll Review Feed
struct SimpleReviewFeed: View {
    // MARK: - Configuration
    enum Filter {
        case all
        case songs
        case albums
        case artists
        case user(String)
        case userSongs(String)
        case userAlbums(String)
        case userArtists(String)
    }
    
    enum StartingItem {
        case song(Song)
        case album(Album)
        case artist(String)
    }
    
    // MARK: - Properties
    let filter: Filter
    let title: String?
    let onReviewTapped: ((UserFavorite, Profile?) -> Void)?
    let onUserTapped: ((Profile) -> Void)?
    let onReviewUpdated: (() -> Void)?
    let initialIndex: Int?
    let startingItem: StartingItem?
    
    // MARK: - State
    @StateObject private var reviewService = UnifiedReviewService.shared
    @State private var reviews: [UserFavorite] = []
    @State private var profiles: [String: Profile] = [:]
    @State private var isLoading = false
    @State private var hasMoreData = true
    @State private var currentPage = 0
    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var currentIndex: Int
    @State private var targetReviewId: String?
    @State private var isInitialLoad = true
    @State private var dataLoaded = false
    @State private var shouldScrollToTarget = false
    @GestureState private var dragOffset: CGSize = .zero
    @State private var didTriggerHorizontalDismiss = false
    
    private let pageSize = 20
    
    // MARK: - Initializers
    init(
        filter: Filter = .all,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil,
        initialIndex: Int? = nil,
        startingItem: StartingItem? = nil
    ) {
        self.filter = filter
        self.title = title
        self.onReviewTapped = onReviewTapped
        self.onUserTapped = onUserTapped
        self.onReviewUpdated = onReviewUpdated
        self.initialIndex = initialIndex
        self.startingItem = startingItem
        _currentIndex = State(initialValue: initialIndex ?? 0)
    }
    
    // MARK: - Body
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Background gradient for more professional look
            LinearGradient(
                gradient: Gradient(colors: [Color.white, Color.gray.opacity(0.02)]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            if isLoading && reviews.isEmpty {
                loadingView
            } else if reviews.isEmpty {
                emptyView
            } else {
                pagedVerticalFeed
            }
            // Removed custom back button for swipe-to-dismiss UX
        }
        .gesture(
            DragGesture()
                .updating($dragOffset) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    guard !didTriggerHorizontalDismiss else { return }
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    if abs(horizontal) > 80 && abs(horizontal) > abs(vertical) {
                        didTriggerHorizontalDismiss = true
                        presentationMode.wrappedValue.dismiss()
                    }
                }
        )
        .onAppear {
            if isInitialLoad {
                loadReviews()
                isInitialLoad = false
            }
            didTriggerHorizontalDismiss = false
        }
    }
    
    // MARK: - Enhanced Loading View
    private var loadingView: some View {
        VStack(spacing: 24) {
            // Animated loading indicator
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 4)
                    .frame(width: 60, height: 60)
                
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 60, height: 60)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: UUID())
            }
            
            VStack(spacing: 8) {
                Text("Loading Reviews")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("Finding the best music recommendations")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Enhanced Empty View
    private var emptyView: some View {
        VStack(spacing: 24) {
            // Enhanced empty state icon
            ZStack {
                Circle()
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "music.note.list")
                    .font(.system(size: 48, weight: .light))
                    .foregroundColor(.gray.opacity(0.6))
            }
            
            VStack(spacing: 12) {
                Text("No Reviews Yet")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("Be the first to share your thoughts on this music!")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    // MARK: - Paged Vertical Feed (TikTok/Reels style, improved)
    @ViewBuilder
    private var pagedVerticalFeed: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(reviews.enumerated()), id: \.element.id) { index, review in
                            let profile = profiles[review.userId]
                            VerticalReviewCard(
                                review: review,
                                profile: profile,
                                isCurrentUser: review.userId == authViewModel.user?.id,
                                onCardTapped: { onReviewTapped?(review, profile) },
                                onReviewUpdated: onReviewUpdated,
                                enableShowMore: true // Only enable here
                            )
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .id(review.id)
                            .onAppear {
                                if index == reviews.count - 1 && hasMoreData {
                                    loadMoreReviews()
                                }
                            }
                        }
                    }
                }
                .onAppear {
                    // Only scroll if we have data and a target
                    if dataLoaded, let targetId = targetReviewId, !reviews.isEmpty {
                        shouldScrollToTarget = true
                    }
                }
                .onChange(of: shouldScrollToTarget) { shouldScroll in
                    if shouldScroll, let targetId = targetReviewId, !reviews.isEmpty {
                        // Scroll instantly, no animation, as soon as possible
                        DispatchQueue.main.async {
                            proxy.scrollTo(targetId, anchor: .top)
                        }
                        shouldScrollToTarget = false
                    }
                }
            }
            .scrollTargetBehavior(.paging)
            .frame(width: geometry.size.width, height: geometry.size.height)
            .ignoresSafeArea()
        }
    }

    
    // MARK: - Data Loading
    private func loadReviews() {
        guard !isLoading else { return }
        
        isLoading = true
        
        Task {
            do {
                // Load a large batch to ensure we find the target review
                let searchLimit = startingItem != nil ? pageSize * 15 : pageSize * 3 // Load up to 300 reviews when searching
                let newReviews = try await fetchReviews(page: 0, limit: searchLimit)
                let newProfiles = await loadProfiles(for: newReviews)
                
                await MainActor.run {
                    self.reviews = newReviews
                    self.profiles = newProfiles
                    self.currentPage = 0
                    self.hasMoreData = newReviews.count >= searchLimit
                    
                    // Find the target review and set it as the scroll target
                    if let startingItem = self.startingItem {
                        let targetIndex = findIndexForStartingItem(startingItem, in: newReviews)
                        if targetIndex < newReviews.count {
                            let targetReview = newReviews[targetIndex]
                            self.targetReviewId = targetReview.id
                        } else {
                        }
                    }
                    
                    self.dataLoaded = true
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                }
            }
        }
    }
    
    private func findIndexForStartingItem(_ startingItem: StartingItem, in reviews: [UserFavorite]) -> Int {
        switch startingItem {
        case .song(let song):
            
            // Try multiple matching strategies for songs
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "song" && review.itemId == song.id.uuidString
            }) {
                return index
            }
            
            // Fallback: match by title and artist (case-insensitive)
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "song" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == song.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) && 
                review.artist?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == song.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                return index
            }
            
            // Additional fallback: partial matching
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "song" && 
                (review.title?.lowercased().contains(song.title.lowercased()) == true ||
                 song.title.lowercased().contains(review.title?.lowercased() ?? "")) &&
                (review.artist?.lowercased().contains(song.artist.lowercased()) == true ||
                 song.artist.lowercased().contains(review.artist?.lowercased() ?? ""))
            }) {
                return index
            }
            
            return 0
            
        case .album(let album):
            
            // Try multiple matching strategies for albums
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "album" && review.itemId == album.id.uuidString
            }) {
                return index
            }
            
            // Fallback: match by title and artist (case-insensitive)
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "album" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == album.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) && 
                review.artist?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == album.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                return index
            }
            
            // Additional fallback: partial matching
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "album" && 
                (review.title?.lowercased().contains(album.title.lowercased()) == true ||
                 album.title.lowercased().contains(review.title?.lowercased() ?? "")) &&
                (review.artist?.lowercased().contains(album.artist.lowercased()) == true ||
                 album.artist.lowercased().contains(review.artist?.lowercased() ?? ""))
            }) {
                return index
            }
            
            return 0
            
        case .artist(let artist):
            
            // For artists, match by title (artist name) - case-insensitive
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "artist" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                return index
            }
            
            // Fallback: partial matching for artists
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "artist" && 
                (review.title?.lowercased().contains(artist.lowercased()) == true ||
                 artist.lowercased().contains(review.title?.lowercased() ?? ""))
            }) {
                return index
            }
            
            return 0
        }
    }
    
    private func loadMoreReviews() {
        guard !isLoading && hasMoreData else { return }
        
        isLoading = true
        
        Task {
            do {
                let newReviews = try await fetchReviews(page: currentPage + 1, limit: pageSize)
                let newProfiles = await loadProfiles(for: newReviews)
                
                await MainActor.run {
                    self.reviews.append(contentsOf: newReviews)
                    self.profiles.merge(newProfiles) { _, new in new }
                    self.currentPage += 1
                    self.hasMoreData = newReviews.count >= pageSize
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    // Handle error
                }
            }
        }
    }
    
    // MARK: - Data Fetching
    private func fetchReviews(page: Int, limit: Int? = nil) async throws -> [UserFavorite] {
        let actualLimit = limit ?? pageSize
        let offset = page * pageSize
        
        switch filter {
        case .all:
            return try await reviewService.fetchAllReviews(limit: actualLimit, offset: offset)
        case .songs:
            // Filter for songs only
            let allReviews = try await reviewService.fetchAllReviews(limit: actualLimit * 2, offset: offset)
            return allReviews.filter { $0.itemType == "song" }
        case .albums:
            // Filter for albums only
            let allReviews = try await reviewService.fetchAllReviews(limit: actualLimit * 2, offset: offset)
            return allReviews.filter { $0.itemType == "album" }
        case .artists:
            // Filter for artists only
            let allReviews = try await reviewService.fetchAllReviews(limit: actualLimit * 2, offset: offset)
            return allReviews.filter { $0.itemType == "artist" }
        case .user(let userId):
            return try await reviewService.fetchUserReviews(userId: userId, limit: actualLimit, offset: offset)
        case .userSongs(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: actualLimit * 2, offset: offset)
            return userReviews.filter { $0.itemType == "song" }
        case .userAlbums(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: actualLimit * 2, offset: offset)
            return userReviews.filter { $0.itemType == "album" }
        case .userArtists(let userId):
            let userReviews = try await reviewService.fetchUserReviews(userId: userId, limit: actualLimit * 2, offset: offset)
            return userReviews.filter { $0.itemType == "artist" }
        }
    }
    
    private func loadProfiles(for reviews: [UserFavorite]) async -> [String: Profile] {
        var profiles: [String: Profile] = [:]
        
        for review in reviews {
            if let user = review.user {
                profiles[review.userId] = user
            }
        }
        
        return profiles
    }
}

// MARK: - Vertical Review Card
struct VerticalReviewCard: View {
    let review: UserFavorite
    let profile: Profile?
    let isCurrentUser: Bool
    let onCardTapped: () -> Void
    let onReviewUpdated: (() -> Void)?
    let enableShowMore: Bool // NEW
    @State private var imageLoaded = false
    
    // Modal editing state
    @State private var isEditing = false
    
    // Social interaction state
    @State private var isLiked = false
    @State private var likeCount = 0
    @State private var commentCount = 0
    @State private var isLoadingLike = false
    @State private var showComments = false
    @State private var showShareSheet = false
    @State private var showFullReview = false
    @State private var isReviewTruncated = false

    @StateObject private var supabaseService = SupabaseService.shared
    @StateObject private var reviewCommentService = ReviewCommentService.shared

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomTrailing) {
                Color.white
                
                VStack(spacing: 0) {
                    headerSection
                        .padding(.horizontal, 24)
                        .padding(.top, 90)
                        .padding(.bottom, 20)
                    albumArtworkSection
                        .padding(.horizontal, 24)
                        .frame(height: 280)
                    VStack(spacing: 12) {
                        titleArtistSection
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                        if let rating = review.rating, rating > 0 {
                            displayRatingStars(rating: rating)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(height: 80)
                    
                    // Review text section - extends to bottom with 8pt padding
                    VStack {
                        ReviewTextWithShowMore(
                            text: review.review ?? "",
                            isTruncated: $isReviewTruncated,
                            showFullReview: $showFullReview,
                            isCurrentUser: isCurrentUser,
                            onEdit: { isEditing = true },
                            availableHeight: 200, // Will be calculated dynamically
                            enableShowMore: enableShowMore
                        )
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                        Spacer()
                    }
                    .frame(maxHeight: .infinity)
                }
                // Social icons overlay, moved up slightly (about 40px higher)
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Button(action: toggleLike) {
                            if isLoadingLike {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(isLiked ? .red : .primary)
                                    .scaleEffect(isLiked ? 1.2 : 1.0)
                                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isLiked)
                                    .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(isLoadingLike)
                        if likeCount > 0 {
                            Text("\(likeCount)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.primary)
                        }
                    }
                    VStack(spacing: 4) {
                        Button(action: { showComments = true }) {
                            Image(systemName: "message")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.primary)
                                .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                        }
                        .buttonStyle(PlainButtonStyle())
                        if commentCount > 0 {
                            Text("\(commentCount)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.primary)
                        }
                    }
                    VStack(spacing: 4) {
                        Button(action: { showShareSheet = true }) {
                            Image(systemName: "paperplane")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.primary)
                                .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.trailing, 24)
                .padding(.bottom, 60) // moved up ~40px from previous 20
                
                // Show full review modal
                .sheet(isPresented: $showFullReview) {
                    NavigationView {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                // Header with title and artist
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(review.title ?? "Unknown")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(.primary)
                                    
                                    if let artist = review.artist, !artist.isEmpty {
                                        Text(artist)
                                            .font(.system(size: 18, weight: .medium))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 20)
                                
                                // Rating if available
                                if let rating = review.rating, rating > 0 {
                                    HStack(spacing: 6) {
                                        ForEach(0..<5, id: \.self) { index in
                                            let lower = Double(index)
                                            let symbol: String = {
                                                if rating >= lower + 1 {
                                                    return "star.fill"
                                                } else if rating >= lower + 0.5 {
                                                    return "star.leadinghalf.filled"
                                                } else {
                                                    return "star"
                                                }
                                            }()
                                            Image(systemName: symbol)
                                                .font(.system(size: 20, weight: .medium))
                                                .foregroundColor(symbol == "star" ? .gray.opacity(0.2) : .yellow)
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                }
                                
                                Divider()
                                    .padding(.horizontal, 20)
                                
                                // Full review text
                                Text(review.review ?? "")
                                    .font(.system(size: 16, weight: .regular))
                                    .foregroundColor(.primary)
                                    .multilineTextAlignment(.leading)
                                    .padding(.horizontal, 20)
                                    .padding(.bottom, 40)
                            }
                        }
                        .navigationTitle("Full Review")
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationBarItems(trailing: Button("Done") { showFullReview = false })
                    }
                }
                // Sheets for edit/comments/share
                .sheet(isPresented: $isEditing) {
                    ReviewEditSheet(
                        review: review,
                        onDismiss: { isEditing = false },
                        onSave: { newText, newRating in
                            isEditing = false
                            onReviewUpdated?()
                        }
                    )
                }
                .sheet(isPresented: $showComments) {
                    ReviewCommentsSheet(
                        review: review,
                        commentCount: $commentCount,
                        onDismiss: { showComments = false }
                    )
                }
                .sheet(isPresented: $showShareSheet) {
                    ReviewShareSheet(
                        review: review,
                        onDismiss: { showShareSheet = false }
                    )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .onTapGesture {
                onCardTapped()
            }
            .onAppear {
                loadSocialData()
            }
        }
    }
    
    // MARK: - Enhanced Header Section
    private var headerSection: some View {
        HStack(spacing: 16) {
            // User info with enhanced styling
            VStack(alignment: .leading, spacing: 6) {
                Text(reviewLabel)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text(formatDate(review.createdAt))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Enhanced item type indicator
            itemTypeIndicator
        }
    }
    
    private var itemTypeIndicator: some View {
        HStack(spacing: 8) {
            Image(systemName: getItemTypeIcon())
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
            
            Text(getItemTypeText().uppercased())
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .tracking(0.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [getItemTypeColor(), getItemTypeColor().opacity(0.8)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: getItemTypeColor().opacity(0.3), radius: 4, x: 0, y: 2)
    }
    
    // MARK: - Enhanced Album Artwork Section
    private var albumArtworkSection: some View {
        VStack(spacing: 20) {
            albumArtworkView
                .frame(width: 260, height: 260)
                .shadow(color: .black.opacity(0.15), radius: 20, x: 0, y: 10)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(
                            LinearGradient(
                                gradient: Gradient(colors: [Color.white.opacity(0.3), Color.clear]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .scaleEffect(imageLoaded ? 1.0 : 0.95)
                .animation(.easeOut(duration: 0.3), value: imageLoaded)
        }
    }
    
    private var albumArtworkView: some View {
        ZStack {
            // Enhanced background with gradient
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        gradient: Gradient(colors: [Color.gray.opacity(0.1), Color.gray.opacity(0.05)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Song review: use MusicArtworkView if Song object is available
            if review.itemType == "song", let song = review.toSong() {
                MusicArtworkView(song: song)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
            } else {
                // Try to extract artwork URL from metadata
                let artUrl: String? = {
                    if let metadata = review.itemMetadata,
                       let data = metadata.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        if review.itemType == "album" {
                            if let albumArtUrl = json["albumArtUrl"] as? String, !albumArtUrl.isEmpty {
                                return albumArtUrl
                            }
                            return json["artworkUrl"] as? String
                        } else if review.itemType == "artist" {
                            return json["artistArtUrl"] as? String
                        } else if review.itemType == "song" {
                            return json["albumArtUrl"] as? String
                        }
                    }
                    return nil
                }()

                if let url = artUrl, !url.isEmpty {
                    if review.itemType == "artist" {
                        // Use ArtistArtworkView for artist reviews
                        ArtistArtworkView(
                            artistName: review.title ?? review.artist ?? "Unknown Artist",
                            artworkUrl: url
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                        .onAppear { imageLoaded = true }
                    } else {
                        CachedAsyncImage(urlString: url) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .onAppear { imageLoaded = true }
                        } placeholder: {
                            placeholderView
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                    }
                } else {
                    if review.itemType == "artist" {
                        // Use ArtistArtworkView for artist reviews without URL
                        ArtistArtworkView(
                            artistName: review.title ?? review.artist ?? "Unknown Artist"
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                        .onAppear { imageLoaded = true }
                    } else {
                        placeholderView
                    }
                }
            }
        }
    }
    
    private var placeholderView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.gray.opacity(0.1))
                    .frame(width: 80, height: 80)
                
                Image(systemName: getPlaceholderIcon())
                    .font(.system(size: 36, weight: .light))
                    .foregroundColor(.gray.opacity(0.5))
            }
            
            Text(getPlaceholderText())
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Enhanced Title and Artist Section
    private var titleArtistSection: some View {
        VStack(spacing: 12) {
            Text(review.title ?? "Unknown")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .shadow(color: .black.opacity(0.1), radius: 1, x: 0, y: 1)
            
            if let artist = review.artist, !artist.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "music.mic")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    Text(artist)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 8)
    }
    
    // MARK: - Enhanced Review Text Section
    private var reviewTextDisplay: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                if let text = review.review, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(text)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.primary)
                        .padding(.top, 4)
                } else {
                    Text("No review text yet.")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.secondary)
                        .italic()
                        .padding(.top, 4)
                }
            }
            
            Spacer()
            
            // Edit button - restored to old style
            if isCurrentUser {
                Button(action: { isEditing = true }) {
                    Image(systemName: "pencil.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.blue)
                }
                .padding(.top, 4)
                .accessibilityLabel("Edit Review")
            }
        }
        .padding(.horizontal, 24)
    }
    
    // Show full review text (no truncation)
    private var reviewTextDisplayFull: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                if let text = review.review, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(text)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.primary)
                        .padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true) // Allow full text
                } else {
                    Text("No review text yet.")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.secondary)
                        .italic()
                        .padding(.top, 4)
                }
            }
            Spacer()
            if isCurrentUser {
                Button(action: { isEditing = true }) {
                    Image(systemName: "pencil.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.blue)
                }
                .padding(.top, 4)
                .accessibilityLabel("Edit Review")
            }
        }
        .padding(.horizontal, 24)
    }
    
    // MARK: - Display Rating Stars
    private func displayRatingStars(rating: Double) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { index in
                let lower = Double(index)
                let symbol: String = {
                    if rating >= lower + 1 {
                        return "star.fill"
                    } else if rating >= lower + 0.5 {
                        return "star.leadinghalf.filled"
                    } else {
                        return "star"
                    }
                }()
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(symbol == "star" ? .gray.opacity(0.2) : .yellow)
                    .shadow(color: symbol == "star" ? .clear : .yellow.opacity(0.3), radius: 2, x: 0, y: 1)
            }
        }
    }
    
    // MARK: - Helper Methods
    private var reviewLabel: String {
        if isCurrentUser {
            return "Your Review"
        } else {
            let name = profile?.displayName ?? profile?.username ?? "User"
            return "\(name)'s Review"
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
    
    private func getPlaceholderIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "opticaldisc"
        case "artist":
            return "person.2.fill"
        default:
            return "music.note"
        }
    }
    
    private func getPlaceholderText() -> String {
        switch review.itemType {
        case "song":
            return "Song"
        case "album":
            return "Album"
        case "artist":
            return "Artist"
        default:
            return "Music"
        }
    }
    
    private func getItemTypeIcon() -> String {
        switch review.itemType {
        case "song":
            return "music.note"
        case "album":
            return "opticaldisc"
        case "artist":
            return "person.2.fill"
        default:
            return "music.note"
        }
    }
    
    private func getItemTypeText() -> String {
        switch review.itemType {
        case "song":
            return "Song"
        case "album":
            return "Album"
        case "artist":
            return "Artist"
        default:
            return "Music"
        }
    }
    
    private func getItemTypeColor() -> Color {
        switch review.itemType {
        case "song":
            return Color.blue
        case "album":
            return Color.purple
        case "artist":
            return Color.orange
        default:
            return Color.gray
        }
    }
    
    // MARK: - Social Interaction Methods
    private func loadSocialData() {
        Task {
            await loadLikeStatus()
            await loadLikeCount()
            await loadCommentCount()
        }
    }
    
    private func loadLikeStatus() async {
        do {
            let liked = try await supabaseService.hasLikedReview(review.id)
            await MainActor.run {
                isLiked = liked
            }
        } catch {
            print("Error loading like status: \(error)")
        }
    }
    
    private func loadLikeCount() async {
        do {
            let count = try await supabaseService.getLikeCount(for: review.id)
            await MainActor.run {
                likeCount = count
            }
        } catch {
            print("Error loading like count: \(error)")
        }
    }
    
    private func loadCommentCount() async {
        do {
            let count = try await reviewCommentService.getCommentCount(for: review.id)
            await MainActor.run {
                commentCount = count
            }
        } catch {
            print("Error loading comment count: \(error)")
        }
    }
    
    private func toggleLike() {
        guard !isLoadingLike else { return }
        
        isLoadingLike = true
        let wasLiked = isLiked
        
        // Optimistic update
        isLiked.toggle()
        likeCount += isLiked ? 1 : -1
        
        Task {
            do {
                if wasLiked {
                    try await supabaseService.unlikeReview(review.id)
                } else {
                    try await supabaseService.likeReview(review.id)
                }
                
                // Reload actual count from server
                await loadLikeCount()
                
                await MainActor.run {
                    isLoadingLike = false
                }
            } catch {
                // Revert optimistic update on error
                await MainActor.run {
                    isLiked = wasLiked
                    likeCount += wasLiked ? 1 : -1
                    isLoadingLike = false
                }
                print("Error toggling like: \(error)")
            }
        }
    }
}

// MARK: - Review Edit Sheet
struct ReviewEditSheet: View {
    let review: UserFavorite
    var onDismiss: () -> Void
    var onSave: (String, Double?) -> Void
    @State private var editedReviewText: String
    @State private var editedRating: Double
    @State private var isSaving = false
    @StateObject private var reviewService = UnifiedReviewService.shared
    @Environment(\.presentationMode) private var presentationMode
    
    init(review: UserFavorite, onDismiss: @escaping () -> Void, onSave: @escaping (String, Double?) -> Void) {
        self.review = review
        self.onDismiss = onDismiss
        self.onSave = onSave
        _editedReviewText = State(initialValue: review.review ?? "")
        _editedRating = State(initialValue: review.rating ?? 0)
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Star rating with half steps
                    StarRatingSliderView(
                        rating: $editedRating,
                        size: 32,
                        onRatingChanged: { _ in }
                    )
                    .padding(.top, 32)
                    .frame(maxWidth: .infinity, alignment: .center)
                    
                    // Text editor
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $editedReviewText)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundColor(.primary)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.white)
                                    .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
                            )
                            .frame(minHeight: 120)
                        if editedReviewText.isEmpty {
                            Text("Write your review...")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundColor(.secondary)
                                .padding(.leading, 20)
                                .padding(.top, 20)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
                .padding()
                .background(Color.white.ignoresSafeArea())
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button("Cancel") {
                        onDismiss()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                    )
                    Spacer()
                    Button(action: saveReview) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 32)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color.blue)
                                )
                        }
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .background(Color.white.ignoresSafeArea())
            }
            .navigationBarHidden(true)
        }
    }
    
    private func saveReview() {
        isSaving = true
        Task {
            do {
                let trimmedText = editedReviewText.trimmingCharacters(in: .whitespacesAndNewlines)
                switch review.itemType {
                case "song":
                    if let song = review.toSong() {
                        try await reviewService.updateReview(for: song, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                case "album":
                    if let album = review.toAlbum() {
                        try await reviewService.updateReview(for: album, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                case "artist":
                    if let artist = review.title {
                        try await reviewService.updateReview(for: artist, review: trimmedText, rating: editedRating > 0 ? editedRating : nil)
                    }
                default:
                    break
                }
                await MainActor.run {
                    isSaving = false
                    onSave(trimmedText, editedRating > 0 ? editedRating : nil)
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                }
            }
        }
    }
}

// MARK: - Review Comments Sheet
struct ReviewCommentsSheet: View {
    let review: UserFavorite
    @Binding var commentCount: Int
    let onDismiss: () -> Void

    @State private var comments: [ReviewComment] = []
    @State private var newComment = ""
    @State private var isLoading = false
    @State private var isPostingComment = false
    @State private var keyboardHeight: CGFloat = 0
    @State private var replyingTo: ReviewComment? = nil
    @State private var replyParent: ReviewComment? = nil // Track the top-level comment for reply
    @State private var keyboardWillShow: NSObjectProtocol? = nil
    @State private var keyboardWillHide: NSObjectProtocol? = nil
    @State private var expandedComments: Set<UUID> = [] // Track which comments have their replies shown
    @State private var repliesShown: [UUID: Int] = [:] // Track how many replies are shown per comment
    @State private var inputBarHeight: CGFloat = 44 // Approximate height of input bar only

    @StateObject private var reviewCommentService = ReviewCommentService.shared
    @EnvironmentObject private var authViewModel: AuthViewModel

    private var replyPrefix: String {
        if let replyingTo = replyingTo, let replyParent = replyParent, replyingTo.id != replyParent.id {
            return "@\(replyingTo.author?.username ?? replyingTo.author?.display_name ?? "user") "
        }
        return ""
    }

    var body: some View {
        VStack(spacing: 0) {
            // Drag indicator & header
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.gray.opacity(0.25))
                    .frame(width: 40, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                HStack {
                    Spacer()
                    Text("Comments")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .background(Color(.systemBackground).opacity(0.98))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: 1)
            Divider()
            // Comments list
            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        let grouped = Dictionary<UUID?, [ReviewComment]>(grouping: comments, by: { comment in
                            if let pid = comment.parentId, !(pid.uuidString.isEmpty) {
                                return pid
                            } else {
                                return nil
                            }
                        })
                        let topLevel = grouped[nil] ?? []
                        Group {
                            if isLoading {
                                VStack {
                                    Spacer()
                                    ProgressView()
                                    Text("Loading comments...")
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                        .padding(.top, 8)
                                    Spacer()
                                }
                            } else if comments.isEmpty {
                                VStack {
                                    Spacer()
                                    Image(systemName: "message")
                                        .font(.system(size: 48))
                                        .foregroundColor(.gray.opacity(0.5))
                                    Text("No comments yet")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .padding(.top, 12)
                                    Text("Be the first to comment!")
                                        .font(.system(size: 14))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                            } else {
                                LazyVStack(spacing: 20) {
                                    ForEach(topLevel) { comment in
                                        IGCommentRowView(comment: comment, onReply: {
                                            replyingTo = comment
                                            replyParent = comment
                                            if newComment.isEmpty {
                                                newComment = ""
                                            }
                                            DispatchQueue.main.async {
                                                scrollProxy.scrollTo(comment.id, anchor: .center)
                                            }
                                        }) {
                                            if let index = comments.firstIndex(where: { $0.id == comment.id }) {
                                                comments.remove(at: index)
                                                commentCount = max(0, commentCount - 1)
                                            }
                                        }
                                        .id(comment.id)
                                        if let replies = grouped[comment.id], !replies.isEmpty {
                                            let shown = repliesShown[comment.id] ?? replies.count
                                            let toShow = expandedComments.contains(comment.id) ? min(shown, replies.count) : 0
                                            let visibleReplies = Array(replies.prefix(toShow))
                                            ForEach(visibleReplies) { reply in
                                                IGCommentRowView(comment: reply, onReply: {
                                                    replyingTo = reply
                                                    replyParent = comment
                                                    if newComment.isEmpty || !newComment.hasPrefix("@\(reply.author?.username ?? reply.author?.display_name ?? "user") ") {
                                                        newComment = "@\(reply.author?.username ?? reply.author?.display_name ?? "user") "
                                                    }
                                                    DispatchQueue.main.async {
                                                        scrollProxy.scrollTo(reply.id, anchor: .center)
                                                    }
                                                }) {
                                                    if let index = comments.firstIndex(where: { $0.id == reply.id }) {
                                                        comments.remove(at: index)
                                                        commentCount = max(0, commentCount - 1)
                                                    }
                                                }
                                                .padding(.leading, 32)
                                                .id(reply.id)
                                            }
                                            // ... view/hide replies buttons ...
                                        }
                                    }
                                    // Scroll-to-bottom anchor
                                    Color.clear.frame(height: 1).id("BottomAnchor")
                                }
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                                .padding(.bottom, 8)
                            }
                        }
                        .background(Color(.systemBackground).opacity(0.98))
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ScrollToBottomComment"))) { _ in
                        withAnimation {
                            scrollProxy.scrollTo("BottomAnchor", anchor: .bottom)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxHeight: .infinity)
            }
            // Input bar only (no emoji bar)
            HStack(alignment: .bottom, spacing: 10) {
                if let avatarUrl = authViewModel.user?.avatar_url {
                    ProfileAvatar.small(avatarUrl: avatarUrl)
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 32, height: 32)
                }
                ZStack(alignment: .leading) {
                    if newComment.isEmpty {
                        Text(replyingTo == nil ? "Add a comment for \(review.title ?? "...")" : replyPrefix)
                            .foregroundColor(.secondary)
                            .opacity(0.5)
                            .font(.system(size: 16))
                            .frame(height: 40, alignment: .center)
                            .padding(.horizontal, 14)
                    }
                    TextField("", text: $newComment, axis: .vertical)
                        .font(.system(size: 16))
                        .multilineTextAlignment(.leading)
                        .frame(height: 40, alignment: .center)
                        .padding(.horizontal, 14)
                        .background(Color(.systemGray6))
                        .cornerRadius(20)
                }
                .frame(maxWidth: .infinity)
                Button(action: postComment) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment ? .gray : .blue)
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemBackground).opacity(0.98))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: -1)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            inputBarHeight = geo.size.height
                        }
                }
            )
            .padding(.bottom, keyboardHeight)
            .animation(.easeOut(duration: 0.2), value: keyboardHeight)
        }
        .onAppear {
            loadComments()
            let grouped = Dictionary<UUID?, [ReviewComment]>(grouping: comments, by: { comment in
                if let pid = comment.parentId, !(pid.uuidString.isEmpty) {
                    return pid
                } else {
                    return nil
                }
            })
            let topLevel = grouped[nil] ?? []
            for comment in topLevel {
                repliesShown[comment.id] = (grouped[comment.id]?.count ?? 0)
            }
        }
        .onAppear(perform: subscribeToKeyboardNotifications)
        .onDisappear(perform: unsubscribeFromKeyboardNotifications)
    }

    private func loadComments() {
        isLoading = true
        Task {
            do {
                let loadedComments = try await reviewCommentService.fetchComments(for: review.id)
                await MainActor.run {
                    comments = loadedComments
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                }
                print("Error loading comments: \(error)")
            }
        }
    }

    private func postComment() {
        let commentText = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commentText.isEmpty else { return }

        isPostingComment = true
        let parentId: UUID? = replyParent?.id // always reply to top-level
        let wasReplying = replyingTo != nil
        newComment = ""
        replyingTo = nil
        replyParent = nil

        Task {
            do {
                let newCommentObj = try await reviewCommentService.addComment(
                    reviewId: review.id,
                    content: commentText,
                    parentId: parentId // Pass parentId for replies (top-level)
                )
                await MainActor.run {
                    comments.append(newCommentObj)
                    commentCount += 1
                    isPostingComment = false
                }
                // Scroll to bottom after posting
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    NotificationCenter.default.post(name: NSNotification.Name("ScrollToBottomComment"), object: nil)
                }
            } catch {
                await MainActor.run {
                    isPostingComment = false
                }
                print("Error posting comment: \(error)")
            }
        }
    }

    // Keyboard avoidance helpers
    private func subscribeToKeyboardNotifications() {
        keyboardWillShow = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { notif in
            if let frame = notif.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                self.keyboardHeight = frame.height - (UIApplication.shared.windows.first?.safeAreaInsets.bottom ?? 0)
            }
        }
        keyboardWillHide = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            self.keyboardHeight = 0
        }
    }
    private func unsubscribeFromKeyboardNotifications() {
        if let willShow = keyboardWillShow {
            NotificationCenter.default.removeObserver(willShow)
        }
        if let willHide = keyboardWillHide {
            NotificationCenter.default.removeObserver(willHide)
        }
    }
}

// MARK: - Instagram-style Comment Row View
struct IGCommentRowView: View {
    let comment: ReviewComment
    var onReply: (() -> Void)? = nil
    let onDelete: () -> Void
    
    @State private var showDeleteAlert = false
    @EnvironmentObject private var authViewModel: AuthViewModel
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Profile avatar
            ProfileAvatar.small(avatarUrl: comment.author?.avatar_url)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author?.display_name ?? comment.author?.username ?? "Unknown")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(timeAgoString(from: comment.createdAt))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Text(comment.content)
                    .font(.system(size: 15))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: { onReply?() }) {
                    Text("Reply")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.blue)
                        .padding(.top, 2)
                }
            }
            Spacer()
            // Like button (stub, not functional yet)
            VStack(spacing: 2) {
                Button(action: {}) {
                    Image(systemName: "heart")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                }
                // Like count (stub)
                // Text("0")
                //     .font(.system(size: 12))
                //     .foregroundColor(.secondary)
            }
            // More (delete) for own comment
            if isCurrentUserComment {
                Button(action: { showDeleteAlert = true }) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
        }
        .alert("Delete Comment", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteComment()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this comment?")
        }
        .onLongPressGesture {
            if isCurrentUserComment {
                showDeleteAlert = true
            }
        }
    }
    
    private var isCurrentUserComment: Bool {
        guard let currentUserId = authViewModel.user?.id else { return false }
        return comment.authorId.uuidString == currentUserId
    }
    
    private func deleteComment() {
        Task {
            do {
                try await ReviewCommentService.shared.deleteComment(commentId: comment.id)
                await MainActor.run {
                    onDelete()
                }
            } catch {
                print("Error deleting comment: \(error)")
            }
        }
    }
    
    private func timeAgoString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Review Share Sheet
struct ReviewShareSheet: View {
    let review: UserFavorite
    let onDismiss: () -> Void
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Header
                HStack {
                    Button("Cancel") {
                        onDismiss()
                    }
                    .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Text("Share Review")
                        .font(.system(size: 17, weight: .semibold))
                    
                    Spacer()
                    
                    // Placeholder for balance
                    Text("Cancel")
                        .foregroundColor(.clear)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                
                Divider()
                
                // Share options
                VStack(spacing: 20) {
                    ShareOption(
                        icon: "square.and.arrow.up",
                        title: "Share via System Sheet",
                        subtitle: "Share using iOS share sheet"
                    ) {
                        shareViaSystemSheet()
                    }
                    
                    ShareOption(
                        icon: "link",
                        title: "Copy Link",
                        subtitle: "Copy review link to clipboard"
                    ) {
                        copyReviewLink()
                    }
                    
                    ShareOption(
                        icon: "message",
                        title: "Share via Messages",
                        subtitle: "Send to friends via Messages"
                    ) {
                        shareViaMessages()
                    }
                }
                .padding(.horizontal, 20)
                
                Spacer()
            }
            .navigationBarHidden(true)
        }
    }
    
    private func shareViaSystemSheet() {
        let shareText = generateShareText()
        let activityVC = UIActivityViewController(activityItems: [shareText], applicationActivities: nil)
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
        
        onDismiss()
    }
    
    private func copyReviewLink() {
        let shareText = generateShareText()
        UIPasteboard.general.string = shareText
        onDismiss()
    }
    
    private func shareViaMessages() {
        let shareText = generateShareText()
        if let url = URL(string: "sms:?body=\(shareText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
            UIApplication.shared.open(url)
        }
        onDismiss()
    }
    
    private func generateShareText() -> String {
        let title = review.title ?? "Unknown"
        let artist = review.artist ?? "Unknown Artist"
        let reviewText = review.review ?? ""
        let ratingText = review.rating != nil ? " (\(review.rating!)/5 ⭐)" : ""
        
        return "Check out this review of \"\(title)\" by \(artist)\(ratingText): \(reviewText)"
    }
}

// MARK: - Share Option View
struct ShareOption: View {
    let icon: String
    let title: String
    let subtitle: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.blue)
                    .frame(width: 32, height: 32)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Convenience Initializers
extension SimpleReviewFeed {
    static func allReviews(
        title: String = "All Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .all,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated
        )
    }
    
    static func songReviews(
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated
        )
    }
    
    static func songReviews(
        startingWith song: Song,
        title: String = "Song Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        onReviewUpdated: (() -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .songs,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            onReviewUpdated: onReviewUpdated,
            initialIndex: nil, // Will be calculated after loading
            startingItem: .song(song)
        )
    }
    
    static func albumReviews(
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func albumReviews(
        startingWith album: Album,
        title: String = "Album Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .albums,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: nil, // Will be calculated after loading
            startingItem: .album(album)
        )
    }
    
    static func artistReviews(
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func artistReviews(
        startingWith artist: String,
        title: String = "Artist Reviews",
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .artists,
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: nil, // Will be calculated after loading
            startingItem: .artist(artist)
        )
    }
    
    static func userReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .user(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped
        )
    }
    
    static func userSongReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
        )
    }
    
    static func userSongReviews(
        userId: String,
        startingWith song: Song,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userSongs(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: nil, // Will be calculated after loading based on song
            startingItem: .song(song)
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
        )
    }
    
    static func userAlbumReviews(
        userId: String,
        startingWith album: Album,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userAlbums(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: nil, // Will be calculated after loading based on album
            startingItem: .album(album)
        )
    }
    
    static func userArtistReviews(
        userId: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil,
        initialIndex: Int? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: initialIndex
        )
    }
    
    static func userArtistReviews(
        userId: String,
        startingWith artist: String,
        title: String? = nil,
        onReviewTapped: ((UserFavorite, Profile?) -> Void)? = nil,
        onUserTapped: ((Profile) -> Void)? = nil
    ) -> SimpleReviewFeed {
        SimpleReviewFeed(
            filter: .userArtists(userId),
            title: title,
            onReviewTapped: onReviewTapped,
            onUserTapped: onUserTapped,
            initialIndex: nil, // Will be calculated after loading based on artist
            startingItem: .artist(artist)
        )
    }
}

// MARK: - Preview
struct SimpleReviewFeed_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            SimpleReviewFeed.allReviews()
        }
    }
} 

// MARK: - Optional String nonEmpty helper
private extension Optional where Wrapped == String {
    var nonEmpty: String? {
        switch self {
        case .some(let str) where !str.isEmpty: return str
        default: return nil
        }
    }
} 

// Helper view for review text with Instagram-style truncation and modal
struct ReviewTextWithShowMore: View {
    let text: String
    @Binding var isTruncated: Bool
    @Binding var showFullReview: Bool
    let isCurrentUser: Bool
    let onEdit: () -> Void
    var availableHeight: CGFloat
    let enableShowMore: Bool
    
    @State private var needsTruncation: Bool = false
    @State private var truncatedText: String = ""
    @State private var maxLines: Int = 3 // will be set dynamically
    
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if needsTruncation {
                    // Truncated text with blue ... more
                    (
                        Text(truncatedText)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundColor(.primary)
                        +
                        Text("... more")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundColor(.blue)
                    )
                    .multilineTextAlignment(.leading)
                    .lineLimit(maxLines)
                } else {
                    Text(text.isEmpty ? "No review text yet." : text)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(text.isEmpty ? .secondary : .primary)
                        .italic(text.isEmpty)
                        .multilineTextAlignment(.leading)
                        .lineLimit(nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear {
                updateTruncation()
            }
            if isCurrentUser {
                Spacer(minLength: 4)
                Button(action: onEdit) {
                    Image(systemName: "pencil.circle")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.blue)
                        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.top, 2)
            }
        }
        .padding(.top, 0)
        .contentShape(Rectangle())
        .onTapGesture {
            if isTruncated {
                showFullReview = true
            }
        }
        // Instagram-style modal
        .fullScreenCover(isPresented: $showFullReview) {
            ZStack {
                // Translucent blurred background
                VisualEffectBlur(blurStyle: .systemUltraThinMaterialDark)
                    .ignoresSafeArea()
                VStack {
                    HStack {
                        Spacer()
                        Button(action: { showFullReview = false }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.white)
                                .shadow(radius: 4)
                        }
                        .padding()
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            Text(text)
                                .font(.system(size: 18, weight: .regular))
                                .foregroundColor(.white)
                                .padding(.horizontal, 24)
                                .padding(.top, 16)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Spacer()
                }
            }
        }
    }
    
    private func updateTruncation() {
        let font = UIFont.systemFont(ofSize: 16)
        let lineHeight = font.lineHeight
        let lines = max(1, Int(availableHeight / lineHeight))
        maxLines = lines
        let label = UILabel()
        label.numberOfLines = maxLines
        label.font = font
        label.text = text
        let width = UIScreen.main.bounds.width - 48 - 8 - (isCurrentUser ? 36 : 0)
        let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let fullSize = UILabel()
        fullSize.numberOfLines = 0
        fullSize.font = font
        fullSize.text = text
        let fullTextSize = fullSize.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        needsTruncation = size.height < fullTextSize.height
        isTruncated = needsTruncation
        if needsTruncation {
            truncatedText = truncateTextToLines(text: text, maxLines: maxLines, font: font, width: width)
        } else {
            truncatedText = text
        }
    }
    
    private func truncateTextToLines(text: String, maxLines: Int, font: UIFont, width: CGFloat) -> String {
        // Binary search to find the cutoff point, always leave room for ... more
        let moreLength = 8 // length of "... more"
        var low = 0
        var high = max(0, text.count - moreLength)
        var mid = 0
        var result = text
        while low < high {
            mid = (low + high) / 2
            let candidate = String(text.prefix(mid))
            let label = UILabel()
            label.numberOfLines = maxLines
            label.font = font
            label.text = candidate + "... more"
            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            if size.height > font.lineHeight * CGFloat(maxLines) * 1.1 {
                high = mid
            } else {
                result = candidate
                low = mid + 1
            }
        }
        return result
    }
}

// UIKit blur wrapper for SwiftUI
import UIKit
import SwiftUI
struct VisualEffectBlur: UIViewRepresentable {
    var blurStyle: UIBlurEffect.Style
    func makeUIView(context: Context) -> UIVisualEffectView {
        return UIVisualEffectView(effect: UIBlurEffect(style: blurStyle))
    }
    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
} 

 
