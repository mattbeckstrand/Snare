import SwiftUI

// MARK: - Unified Review View (Simplified)
// Single component for all review scenarios - reduced from 941 to ~400 lines

struct UnifiedReviewView: View {
    // MARK: - Configuration
    enum Mode {
        case create      // Creating/editing review
        case display     // Read-only display (combines display/activity/card)
    }
    
    enum ContentType {
        case song(Song)
        case album(Album)
        case artist(String)
        case userFavorite(UserFavorite, Profile?)
    }
    
    // MARK: - Properties
    let mode: Mode
    let contentType: ContentType
    @Binding var isPresented: Bool
    
    // Optional configurations
    let showUser: Bool
    let maxReviewLines: Int?
    let onSuccess: (() -> Void)?
    let onDelete: (() -> Void)?
    let onUserTapped: (() -> Void)?
    let onCardTapped: (() -> Void)?
    
    // MARK: - State
    @StateObject private var reviewService = UnifiedReviewService.shared
    @State private var reviewText: String = ""
    @State private var rating: Double = 0
    @State private var originalReview: String = ""
    @State private var originalRating: Double = 0
    @State private var isSubmitting = false
    @State private var showDeleteAlert = false
    @State private var showFullReview = false
    @State private var validationMessage: String? = nil
    
    // MARK: - Initializers
    init(
        mode: Mode,
        contentType: ContentType,
        isPresented: Binding<Bool> = .constant(false),
        showUser: Bool = true,
        maxReviewLines: Int? = nil,
        onSuccess: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil
    ) {
        self.mode = mode
        self.contentType = contentType
        self._isPresented = isPresented
        self.showUser = showUser
        self.maxReviewLines = maxReviewLines
        self.onSuccess = onSuccess
        self.onDelete = onDelete
        self.onUserTapped = onUserTapped
        self.onCardTapped = onCardTapped
    }
    
    // MARK: - Body
    var body: some View {
        switch mode {
        case .create:
            modalView
        case .display:
            displayView
        }
    }
    
    // MARK: - Modal View (for create/edit)
    private var modalView: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Content
                ScrollView {
                    VStack(spacing: 24) {
                        // Content display section
                        modalContentSection
                        
                        // Rating section
                        ratingSection
                        
                        // Review text section
                        reviewTextSection
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    if hasExistingReview {
                        Menu {
                            Button("Save Changes") {
                                submitReview()
                            }
                            .disabled(isSubmitting || !hasChanges)
                            
                            Button("Delete Review", role: .destructive) {
                                showDeleteAlert = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundColor(.primary)
                        }
                    } else {
                        Button(submitButtonTitle) {
                            submitReview()
                        }
                        .disabled(isSubmitting || !canSubmit)
                        .fontWeight(.semibold)
                        .foregroundColor(canSubmit && !isSubmitting ? .blue : .gray)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            setupInitialState()
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteReview()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this review? This action cannot be undone.")
        }
    }
    
    // MARK: - Display View (for read-only display)
    private var displayView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.systemBackground))
                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            VStack(alignment: .leading, spacing: 0) {
                // Header (user info)
                if showUser {
                    headerView
                }
                
                // Main content
                contentView
                
                // Review text
                if let reviewText = currentReviewText, !reviewText.isEmpty {
                    reviewTextView(reviewText)
                }
            }
            .padding(16)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
        .onAppear {
            loadReviewData()
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack(spacing: 12) {
            if showUser, let profile = currentProfile {
                Button(action: {
                    onUserTapped?()
                }) {
                    HStack(spacing: 12) {
                        ProfileAvatar.medium(avatarUrl: profile.avatar_url)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.display_name ?? profile.username ?? "Unknown")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            Text(currentUserFavorite?.createdAt ?? Date(), style: .time)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(onUserTapped == nil)
            }
            
            Spacer()
            
            // Edit menu for current user's reviews
            if isCurrentUserReview {
                Menu {
                    Button("Edit Review") {
                        // Present edit modal
                        presentEditModal()
                    }
                    Button("Delete Review", role: .destructive) {
                        showDeleteAlert = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    // MARK: - Content View
    private var contentView: some View {
        HStack(alignment: .top, spacing: 16) {
            // Artwork
            artworkView
                .frame(width: 90, height: 90)
                .cornerRadius(14)
                .shadow(radius: 4)
            
            // Content info
            VStack(alignment: .leading, spacing: 8) {
                Text(contentTitle)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                if let albumName = contentAlbumName, !albumName.isEmpty {
                    Text(albumName)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary.opacity(0.8))
                        .lineLimit(1)
                }
                
                // Rating stars
                if let rating = currentRating, rating > 0 {
                    ratingStars(rating: rating)
                        .padding(.top, 2)
                }
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
    }
    
    // MARK: - Review Text View
    private func reviewTextView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 8)
            
            VStack(alignment: .leading, spacing: 8) {
                Text(displayReviewText(text))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(reviewTextLineLimit)
                    .multilineTextAlignment(.leading)
                
                if shouldShowReadMore(text) {
                    Button(showFullReview ? "Show Less" : "Read More") {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showFullReview.toggle()
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    // MARK: - Modal Content Section
    private var modalContentSection: some View {
        HStack(spacing: 16) {
            // Artwork
            artworkView
                .frame(width: 80, height: 80)
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
            
            // Content info
            VStack(alignment: .leading, spacing: 4) {
                Text(contentTitle)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                if let albumName = contentAlbumName, !albumName.isEmpty {
                    Text(albumName)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary.opacity(0.8))
                        .lineLimit(1)
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6).opacity(0.3))
        )
    }
    
    // MARK: - Rating Section
    private var ratingSection: some View {
        VStack(spacing: 20) {
            Text("Rate this \(contentTypeName)")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.primary)
            
            HStack {
                Spacer()
                StarRatingSliderView(
                    rating: $rating,
                    size: 32,
                    onRatingChanged: { newRating in
                        print("⭐ [UnifiedReviewView] Rating changed to: \(newRating)")
                        // Optional: Add haptic feedback
                        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                        impactFeedback.impactOccurred()
                    }
                )
                Spacer()
            }

            if rating > 0 {
                Text(ratingDescription)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            // Debug info
            VStack(spacing: 4) {
                Text("Debug: rating = \(rating), canSubmit = \(canSubmit)")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                Text("reviewText.isEmpty = \(reviewText.isEmpty), reviewText.trimmed.isEmpty = \(reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }
        }
    }
    
    // MARK: - Review Text Section
    private var reviewTextSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a comment (optional)")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.primary)
            
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray6).opacity(0.5))
                    .frame(height: 100)
                
                if reviewText.isEmpty {
                    Text("Share your thoughts...")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
                
                TextEditor(text: $reviewText)
                    .font(.system(size: 16))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.clear)
                    .scrollContentBackground(.hidden)
            }
            if let message = validationMessage {
                Text(message)
                    .font(.system(size:14))
                    .foregroundColor(.red)
                    .padding(.top, 4)
            }
        }
    }
    
    // MARK: - Supporting Views
    private var artworkView: some View {
        switch contentType {
        case .song(let song):
            return AnyView(MusicArtworkView(song: song))
        case .album(let album):
            return AnyView(
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 30))
                                .foregroundColor(.gray)
                        )
                }
            )
        case .artist:
            return AnyView(ArtistArtworkView(artistName: contentTitle))
        case .userFavorite(let favorite, _):
            switch favorite.itemType {
            case "song":
                if let song = favorite.toSong() {
                    return AnyView(MusicArtworkView(song: song))
                } else {
                    return AnyView(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.1))
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 30))
                                    .foregroundColor(.gray)
                            )
                    )
                }
            case "album":
                // Convert UserFavorite to Album and use MusicArtworkView for consistency
                if let album = favorite.toAlbum() {
                    // Create a Song object from the album for MusicArtworkView
                    let albumSong = Song(
                        id: UUID(),
                        title: album.title,
                        artist: album.artist,
                        album: album.title,
                        albumArtUrl: album.artworkUrl,
                        duration: 0,
                        genre: nil,
                        releaseDate: nil,
                        createdAt: Date(),
                        spotifyId: nil,
                        appleMusicId: nil,
                        previewUrl: nil,
                        externalUrls: nil,
                        playedAt: nil,
                        isrc: nil
                    )
                    return AnyView(MusicArtworkView(song: albumSong))
                } else {
                    // Fallback: Extract album artwork from metadata
                    let albumArtUrl: String? = {
                        if let metadata = favorite.itemMetadata,
                           let data = metadata.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let artUrl = json["albumArtUrl"] as? String, !artUrl.isEmpty {
                            return artUrl
                        }
                        return nil
                    }()
                    
                    if let albumArtUrl = albumArtUrl {
                        let fallbackSong = Song(
                            id: UUID(),
                            title: favorite.title ?? "Unknown Album",
                            artist: favorite.artist ?? "Unknown Artist",
                            album: favorite.title ?? "Unknown Album",
                            albumArtUrl: albumArtUrl,
                            duration: 0,
                            genre: nil,
                            releaseDate: nil,
                            createdAt: Date(),
                            spotifyId: nil,
                            appleMusicId: nil,
                            previewUrl: nil,
                            externalUrls: nil,
                            playedAt: nil,
                            isrc: nil
                        )
                        return AnyView(MusicArtworkView(song: fallbackSong))
                    } else {
                        return AnyView(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "opticaldisc")
                                        .font(.system(size: 30))
                                        .foregroundColor(.gray)
                                )
                        )
                    }
                }
            case "artist":
                // Extract artist artwork URL from metadata
                let artistArtworkUrl: String? = {
                    if let metadata = favorite.itemMetadata,
                       let data = metadata.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let artUrl = json["artistArtUrl"] as? String, !artUrl.isEmpty {
                        return artUrl
                    }
                    return nil
                }()
                
                return AnyView(
                    ArtistArtworkView(
                        artistName: favorite.title ?? favorite.artist ?? "Unknown Artist",
                        artworkUrl: artistArtworkUrl
                    )
                )
            default:
                return AnyView(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 30))
                                .foregroundColor(.gray)
                        )
                )
            }
        }
    }
    
    private func ratingStars(rating: Double) -> some View {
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
                    .font(.system(size: 14))
                    .foregroundColor(symbol == "star" ? .gray.opacity(0.3) : .yellow)
            }
        }
    }
    
    private var backgroundView: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Color(.systemBackground))
            .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
    
    // MARK: - Computed Properties
    private var navigationTitle: String {
        hasExistingReview ? "Edit Review" : "Add Review"
    }
    
    private var submitButtonTitle: String {
        if isSubmitting {
            return "Saving..."
        }
        return hasExistingReview ? "Save" : "Share"
    }
    
    private var canSubmit: Bool {
        rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private var hasChanges: Bool {
        if !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return rating > 0
        }
        return rating > 0
    }
    
    private var hasExistingReview: Bool {
        !originalReview.isEmpty || originalRating > 0
    }
    
    private var contentTypeName: String {
        switch contentType {
        case .song:
            return "song"
        case .album:
            return "album"
        case .artist:
            return "artist"
        case .userFavorite(let favorite, _):
            return favorite.itemType
        }
    }
    
    private var contentTitle: String {
        switch contentType {
        case .song(let song):
            return song.title
        case .album(let album):
            return album.title
        case .artist(let artist):
            return artist
        case .userFavorite(let favorite, _):
            return favorite.title ?? "Unknown"
        }
    }
    
    private var contentSubtitle: String? {
        switch contentType {
        case .song(let song):
            return song.artist
        case .album(let album):
            return album.artist
        case .artist:
            return nil
        case .userFavorite(let favorite, _):
            return favorite.artist
        }
    }
    
    private var contentAlbumName: String? {
        switch contentType {
        case .song(let song):
            return song.album
        case .album:
            return nil
        case .artist:
            return nil
        case .userFavorite(let favorite, _):
            return favorite.album
        }
    }
    
    private var currentReviewText: String? {
        switch contentType {
        case .userFavorite(let favorite, _):
            return favorite.review
        default:
            return reviewText.isEmpty ? nil : reviewText
        }
    }
    
    private var currentRating: Double? {
        switch contentType {
        case .userFavorite(let favorite, _):
            return favorite.rating
        default:
            return rating > 0 ? rating : nil
        }
    }
    
    private var currentUserFavorite: UserFavorite? {
        switch contentType {
        case .userFavorite(let favorite, _):
            return favorite
        default:
            return nil
        }
    }
    
    private var currentProfile: Profile? {
        switch contentType {
        case .userFavorite(_, let profile):
            return profile
        default:
            return nil
        }
    }
    
    private var isCurrentUserReview: Bool {
        guard let favorite = currentUserFavorite else { return false }
        return favorite.userId == AuthService.shared.session?.user.id.uuidString
    }
    
    private var reviewTextLineLimit: Int? {
        maxReviewLines ?? 3
    }
    
    private func displayReviewText(_ text: String) -> String {
        if showFullReview {
            return text
        }
        
        if let maxLines = maxReviewLines {
            let lines = text.components(separatedBy: .newlines)
            if lines.count > maxLines {
                return lines.prefix(maxLines).joined(separator: "\n")
            }
        }
        
        return text
    }
    
    private func shouldShowReadMore(_ text: String) -> Bool {
        if showFullReview {
            return true
        }
        
        if let maxLines = maxReviewLines {
            let lines = text.components(separatedBy: .newlines)
            return lines.count > maxLines
        }
        
        return text.count > 100
    }
    
    private var ratingDescription: String {
        switch Int(round(rating)) {
        case 1: return "Didn't like it"
        case 2: return "It was okay"
        case 3: return "Liked it"
        case 4: return "Really liked it"
        case 5: return "Loved it!"
        default: return ""
        }
    }
    
    // MARK: - Actions
    private func setupInitialState() {
        loadReviewData()
    }
    
    private func loadReviewData() {
        Task {
            switch contentType {
            case .song(let song):
                let data = await reviewService.loadReviewData(for: song)
                await MainActor.run {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
            case .album(let album):
                let data = await reviewService.loadReviewData(for: album)
                await MainActor.run {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
            case .artist(let artist):
                let data = await reviewService.loadReviewData(for: artist)
                await MainActor.run {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
            case .userFavorite:
                // Data already available from the favorite object
                break
            }
        }
    }
    
    private func submitReview() {
        print("🔄 [UnifiedReviewView] Starting submitReview")
        print("📊 [UnifiedReviewView] Current state - rating: \(rating), reviewText: '\(reviewText)', canSubmit: \(canSubmit)")
        validationMessage = nil
        

        if !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && rating == 0 {
            validationMessage = "Please add a rating to your review"
            return
        }
        Task {
            await MainActor.run {
                isSubmitting = true
                print("⏳ [UnifiedReviewView] Set isSubmitting to true")
            }
            
            do {
                let reviewToSubmit = reviewText.isEmpty ? nil : reviewText
                let ratingToSubmit = rating > 0 ? rating : nil
                
                print("📝 [UnifiedReviewView] Submitting - review: \(reviewToSubmit?.prefix(50) ?? "nil"), rating: \(ratingToSubmit ?? 0)")
                
                switch contentType {
                case .song(let song):
                    print("🎵 [UnifiedReviewView] Submitting song review for: \(song.title)")
                    try await reviewService.updateReview(for: song, review: reviewToSubmit, rating: ratingToSubmit)
                case .album(let album):
                    print("💿 [UnifiedReviewView] Submitting album review for: \(album.title)")
                    try await reviewService.updateReview(for: album, review: reviewToSubmit, rating: ratingToSubmit)
                case .artist(let artist):
                    print("🎤 [UnifiedReviewView] Submitting artist review for: \(artist)")
                    try await reviewService.updateReview(for: artist, review: reviewToSubmit, rating: ratingToSubmit)
                case .userFavorite:
                    print("❌ [UnifiedReviewView] ERROR: userFavorite case in create mode")
                    break
                }
                
                print("✅ [UnifiedReviewView] Review submitted successfully")
                
                await MainActor.run {
                    isSubmitting = false
                    isPresented = false
                    print("🎉 [UnifiedReviewView] Dismissing modal and calling onSuccess")
                    onSuccess?()
                }
                
            } catch {
                print("❌ [UnifiedReviewView] ERROR submitting review: \(error)")
                print("🔍 [UnifiedReviewView] Error details: \(error.localizedDescription)")
                
                await MainActor.run {
                    isSubmitting = false
                    print("🔄 [UnifiedReviewView] Reset isSubmitting to false due to error")
                }
            }
        }
    }
    
    private func deleteReview() {
        Task {
            do {
                switch contentType {
                case .song(let song):
                    try await reviewService.deleteReview(for: song)
                case .album(let album):
                    try await reviewService.deleteReview(for: album)
                case .artist(let artist):
                    try await reviewService.deleteReview(for: artist)
                case .userFavorite:
                    // Should not happen in create mode
                    break
                }
                
                await MainActor.run {
                    isPresented = false
                    onDelete?()
                }
                
            } catch {
                // Error handling could be added here
            }
        }
    }
    
    private func presentEditModal() {
        // This would present the edit modal
        // For now, we'll just call the onCardTapped to let the parent handle it
        onCardTapped?()
    }
}

// MARK: - Convenience Initializers
extension UnifiedReviewView {
    // For creating new reviews
    static func create<T>(for item: T, isPresented: Binding<Bool>, onSuccess: (() -> Void)? = nil) -> UnifiedReviewView {
        let contentType: ContentType
        switch item {
        case let song as Song:
            contentType = .song(song)
        case let album as Album:
            contentType = .album(album)
        case let artist as String:
            contentType = .artist(artist)
        default:
            fatalError("Unsupported item type")
        }
        
        return UnifiedReviewView(
            mode: .create,
            contentType: contentType,
            isPresented: isPresented,
            onSuccess: onSuccess
        )
    }
    
    // For displaying existing reviews
    static func display(favorite: UserFavorite, profile: Profile?, onUserTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) -> UnifiedReviewView {
        UnifiedReviewView(
            mode: .display,
            contentType: .userFavorite(favorite, profile),
            showUser: true,
            onUserTapped: onUserTapped,
            onCardTapped: onCardTapped
        )
    }
    
    // For card display (simplified)
    static func card(favorite: UserFavorite, profile: Profile?, onUserTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil) -> UnifiedReviewView {
        UnifiedReviewView(
            mode: .display,
            contentType: .userFavorite(favorite, profile),
            showUser: true,
            onUserTapped: onUserTapped,
            onCardTapped: onCardTapped
        )
    }
}

// MARK: - Preview
struct UnifiedReviewView_Previews: PreviewProvider {
    static var previews: some View {
        UnifiedReviewView.create(
            for: Song(id: UUID(), title: "Preview Song", artist: "Preview Artist", album: "Preview Album", albumArtUrl: "", duration: 0, genre: nil, releaseDate: nil, createdAt: Date(), spotifyId: nil, appleMusicId: nil, previewUrl: nil, externalUrls: nil, playedAt: nil, isrc: nil),
            isPresented: .constant(true)
        )
    }
} 
