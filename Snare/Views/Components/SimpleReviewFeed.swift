import SwiftUI// If needed, or just ensure it's available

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
            
            // Enhanced back button
            backButton
        }
        .onAppear {
            if isInitialLoad {
                loadReviews()
                isInitialLoad = false
            }
        }
    }
    
    // MARK: - Enhanced Back Button
    private var backButton: some View {
        Button(action: {
            presentationMode.wrappedValue.dismiss()
        }) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                if let title = title {
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .padding(.top, max(UIApplication.shared.windows.first?.safeAreaInsets.top ?? 0, 16) + 8)
        .padding(.leading, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                                onReviewUpdated: onReviewUpdated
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
                            print("✅ [SimpleReviewFeed] Found target review at index \(targetIndex): \(targetReview.title ?? "nil") by \(targetReview.artist ?? "nil")")
                            print("✅ [SimpleReviewFeed] Target review ID: \(targetReview.id)")
                        } else {
                            print("❌ [SimpleReviewFeed] Target review not found in loaded reviews")
                        }
                    }
                    
                    self.dataLoaded = true
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    print("❌ [SimpleReviewFeed] Error loading reviews: \(error)")
                }
            }
        }
    }
    
    private func findIndexForStartingItem(_ startingItem: StartingItem, in reviews: [UserFavorite]) -> Int {
        switch startingItem {
        case .song(let song):
            print("🔍 [findIndexForStartingItem] Looking for song: \(song.title) by \(song.artist)")
            print("🔍 [findIndexForStartingItem] Song ID: \(song.id.uuidString)")
            
            // Try multiple matching strategies for songs
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "song" && review.itemId == song.id.uuidString
            }) {
                print("✅ [findIndexForStartingItem] Found song by ID at index \(index)")
                return index
            }
            
            // Fallback: match by title and artist (case-insensitive)
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "song" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == song.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) && 
                review.artist?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == song.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                print("✅ [findIndexForStartingItem] Found song by title/artist at index \(index)")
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
                print("✅ [findIndexForStartingItem] Found song by partial match at index \(index)")
                return index
            }
            
            print("❌ [findIndexForStartingItem] Song not found in reviews")
            return 0
            
        case .album(let album):
            print("🔍 [findIndexForStartingItem] Looking for album: \(album.title) by \(album.artist)")
            print("🔍 [findIndexForStartingItem] Album ID: \(album.id.uuidString)")
            
            // Try multiple matching strategies for albums
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "album" && review.itemId == album.id.uuidString
            }) {
                print("✅ [findIndexForStartingItem] Found album by ID at index \(index)")
                return index
            }
            
            // Fallback: match by title and artist (case-insensitive)
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "album" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == album.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) && 
                review.artist?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == album.artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                print("✅ [findIndexForStartingItem] Found album by title/artist at index \(index)")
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
                print("✅ [findIndexForStartingItem] Found album by partial match at index \(index)")
                return index
            }
            
            print("❌ [findIndexForStartingItem] Album not found in reviews")
            return 0
            
        case .artist(let artist):
            print("🔍 [findIndexForStartingItem] Looking for artist: \(artist)")
            
            // For artists, match by title (artist name) - case-insensitive
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "artist" && 
                review.title?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            }) {
                print("✅ [findIndexForStartingItem] Found artist at index \(index)")
                return index
            }
            
            // Fallback: partial matching for artists
            if let index = reviews.firstIndex(where: { review in
                review.itemType == "artist" && 
                (review.title?.lowercased().contains(artist.lowercased()) == true ||
                 artist.lowercased().contains(review.title?.lowercased() ?? ""))
            }) {
                print("✅ [findIndexForStartingItem] Found artist by partial match at index \(index)")
                return index
            }
            
            print("❌ [findIndexForStartingItem] Artist not found in reviews")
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
    @State private var imageLoaded = false
    
    // Modal editing state
    @State private var isEditing = false
    
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Header with user info and timestamp
                headerSection
                    .padding(.horizontal, 24)
                    .padding(.top, 60)
                    .padding(.bottom, 20)
                
                // Main content area
                VStack(spacing: 24) {
                    // Album artwork section
                    albumArtworkSection
                        .padding(.horizontal, 24)
                    
                    // Title and artist section
                    titleArtistSection
                        .padding(.horizontal, 24)
                    
                    // Rating section
                    if let rating = review.rating, rating > 0 {
                        displayRatingStars(rating: rating)
                            .padding(.horizontal, 24)
                    }
                    
                    // Always show review text (or placeholder)
                    reviewTextDisplay
                    
                    Spacer()
                }
                
                // Bottom spacing
                Spacer()
                    .frame(height: 40)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.white)
            .onTapGesture {
                onCardTapped()
            }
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
    private func displayRatingStars(rating: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= rating ? "star.fill" : "star")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.2))
                    .shadow(color: star <= rating ? .yellow.opacity(0.3) : .clear, radius: 2, x: 0, y: 1)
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
}

// MARK: - Review Edit Sheet
struct ReviewEditSheet: View {
    let review: UserFavorite
    var onDismiss: () -> Void
    var onSave: (String, Int?) -> Void
    @State private var editedReviewText: String
    @State private var editedRating: Int
    @State private var isSaving = false
    @StateObject private var reviewService = UnifiedReviewService.shared
    @Environment(\.presentationMode) private var presentationMode
    
    init(review: UserFavorite, onDismiss: @escaping () -> Void, onSave: @escaping (String, Int?) -> Void) {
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
                    // Star rating
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { star in
                            Button(action: { editedRating = star }) {
                                Image(systemName: star <= editedRating ? "star.fill" : "star")
                                    .font(.system(size: 32, weight: .medium))
                                    .foregroundColor(star <= editedRating ? .yellow : .gray.opacity(0.2))
                                    .shadow(color: star <= editedRating ? .yellow.opacity(0.3) : .clear, radius: 2, x: 0, y: 1)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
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
