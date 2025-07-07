import SwiftUI

// MARK: - Review Modal Configuration

enum ReviewModalMode {
    case create
    case edit
    case quickReview
}

enum ReviewModalStyle {
    case full
    case compact
    case sheet
}

enum ReviewContentType {
    case song(Song)
    case album(Album)
    case artist(String)
}

// MARK: - Main Review Modal Component

struct ReviewModal: View {
    let contentType: ReviewContentType
    let mode: ReviewModalMode
    let style: ReviewModalStyle
    @Binding var isPresented: Bool
    
    // Optional configurations
    let initialReview: String
    let initialRating: Int
    let onSuccess: (() -> Void)?
    let onDelete: (() -> Void)?
    let onCancel: (() -> Void)?
    
    // Internal state
    @StateObject private var reviewManager = ReviewManager.shared
    @StateObject private var loadingStateManager = LoadingStateManager.shared
    @StateObject private var profileViewModel = ProfileViewModel.shared
    
    @State private var reviewText: String = ""
    @State private var rating: Int = 0
    @State private var originalReview: String = ""
    @State private var originalRating: Int = 0
    @State private var hasLoadedData = false
    @State private var isSubmitting = false
    @State private var showSuccessIndicator = false
    @State private var saveTask: Task<Void, Never>?
    
    // MARK: - Initializers
    
    init(
        contentType: ReviewContentType,
        mode: ReviewModalMode = .create,
        style: ReviewModalStyle = .full,
        isPresented: Binding<Bool>,
        initialReview: String = "",
        initialRating: Int = 0,
        onSuccess: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onCancel: (() -> Void)? = nil
    ) {
        self.contentType = contentType
        self.mode = mode
        self.style = style
        self._isPresented = isPresented
        self.initialReview = initialReview
        self.initialRating = initialRating
        self.onSuccess = onSuccess
        self.onDelete = onDelete
        self.onCancel = onCancel
    }
    
    // MARK: - Body
    
    var body: some View {
        NavigationView {
            ZStack {
                backgroundColor
                    .ignoresSafeArea()
                
                if showSuccessIndicator {
                    successView
                } else {
                    contentView
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(cancelButtonTitle) {
                        handleCancel()
                    }
                    .foregroundColor(.primary)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    if mode == .edit && hasExistingReview {
                        Menu {
                            Button("Save Changes") {
                                submitReview()
                            }
                            .disabled(isSubmitting || !hasChanges)
                            
                            Button("Delete Review", role: .destructive) {
                                deleteReview()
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
        .presentationDetents(presentationDetents)
        .presentationDragIndicator(.visible)
        .onAppear {
            setupInitialState()
        }
    }
    
    // MARK: - Content Views
    
    @ViewBuilder
    private var contentView: some View {
        switch style {
        case .full:
            fullStyleContent
        case .compact:
            compactStyleContent
        case .sheet:
            sheetStyleContent
        }
    }
    
    private var fullStyleContent: some View {
        VStack(spacing: 0) {
            // Header with artwork and info
            headerView
                .padding(.horizontal, 24)
                .padding(.top, 20)
            
            // Content
            ScrollView {
                VStack(spacing: 24) {
                    if mode == .quickReview {
                        quickReviewContent
                    } else {
                        fullReviewContent
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
    }
    
    private var compactStyleContent: some View {
        VStack(spacing: 20) {
            // Compact header
            compactHeaderView
                .padding(.horizontal, 24)
                .padding(.top, 20)
            
            Spacer()
            
            // Rating section
            ratingSection
            
            Spacer()
            
            // Review text
            reviewTextSection
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
        }
    }
    
    private var sheetStyleContent: some View {
        VStack(spacing: 16) {
            // Sheet header
            sheetHeaderView
                .padding(.horizontal, 24)
                .padding(.top, 16)
            
            // Quick content
            quickReviewContent
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
        }
    }
    
    // MARK: - Header Views
    
    private var headerView: some View {
        HStack(spacing: 16) {
            artworkView
                .frame(width: 120, height: 120)
                .cornerRadius(12)
                .shadow(radius: 4)
            
            VStack(alignment: .leading, spacing: 8) {
                Text(contentTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
            }
            
            Spacer()
        }
        .background(headerBackground)
    }
    
    private var compactHeaderView: some View {
        HStack(spacing: 12) {
            artworkView
                .frame(width: 80, height: 80)
                .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(contentTitle)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
        }
    }
    
    private var sheetHeaderView: some View {
        HStack(spacing: 12) {
            artworkView
                .frame(width: 60, height: 60)
                .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(contentTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
        }
    }
    
    // MARK: - Content Sections
    
    private var quickReviewContent: some View {
        VStack(spacing: 24) {
            // Rating section
            ratingSection
            
            // Optional review text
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
                        .onChange(of: reviewText) { _ in
                            scheduleAutoSave()
                        }
                }
            }
        }
    }
    
    private var fullReviewContent: some View {
        VStack(spacing: 32) {
            // Rating section
            ratingSection
            
            // Review text section
            reviewTextSection
            
            // Additional features based on mode
            if mode == .edit {
                reviewHistorySection
            }
        }
    }
    
    private var ratingSection: some View {
        VStack(spacing: 20) {
            Text("Rate this \(contentTypeName)")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.primary)
            
            HStack(spacing: 16) {
                ForEach(1...5, id: \.self) { star in
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            rating = star
                            scheduleAutoSave()
                        }
                    }) {
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .font(.system(size: style == .compact ? 28 : 32))
                            .foregroundColor(star <= rating ? .yellow : .gray.opacity(0.3))
                    }
                    .scaleEffect(star <= rating ? 1.0 : 0.9)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: rating)
                }
            }
            
            if rating > 0 {
                Text(ratingDescription)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    private var reviewTextSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.blue)
                
                Text("Your Review")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                if mode == .edit && hasExistingReview {
                    Text("Last edited \(Date(), style: .relative)")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
            
            ZStack(alignment: .topLeading) {
                if reviewText.isEmpty {
                    Text("Share your thoughts about this \(contentTypeName)...")
                        .foregroundColor(.secondary.opacity(0.7))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 8)
                        .font(.system(size: 16))
                }
                
                TextEditor(text: $reviewText)
                    .frame(minHeight: 120, maxHeight: 200)
                    .background(Color.clear)
                    .font(.system(size: 16))
                    .onChange(of: reviewText) { _ in
                        scheduleAutoSave()
                    }
            }
            .padding(16)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(.systemGray4), lineWidth: 1)
            )
        }
        .padding(20)
        .background(Color(.systemGray6).opacity(0.3))
        .cornerRadius(16)
    }
    
    private var reviewHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review History")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.primary)
            
            Text("Originally added \(Date(), style: .date)")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color(.systemGray6).opacity(0.3))
        .cornerRadius(12)
    }
    
    // MARK: - Success View
    
    private var successView: some View {
        VStack(spacing: 32) {
            Spacer()
            
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.1))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.green)
            }
            .scaleEffect(showSuccessIndicator ? 1.0 : 0.5)
            .opacity(showSuccessIndicator ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showSuccessIndicator)
            
            VStack(spacing: 8) {
                Text(successTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.primary)
                
                Text(successMessage)
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
        }
        .padding(.horizontal, 32)
    }
    
    // MARK: - Computed Properties
    
    private var backgroundColor: Color {
        Color(.systemBackground)
    }
    
    private var headerBackground: some View {
        LinearGradient(
            gradient: Gradient(colors: [Color.white, Color(.systemGray6).opacity(0.3)]),
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    private var presentationDetents: Set<PresentationDetent> {
        switch style {
        case .full:
            return [.large]
        case .compact:
            return [.medium, .large]
        case .sheet:
            return [.medium]
        }
    }
    
    private var navigationTitle: String {
        switch mode {
        case .create:
            return "Add Review"
        case .edit:
            return "Edit Review"
        case .quickReview:
            return "Quick Review"
        }
    }
    
    private var cancelButtonTitle: String {
        mode == .edit ? "Cancel" : "Cancel"
    }
    
    private var submitButtonTitle: String {
        if isSubmitting {
            return "Saving..."
        }
        
        switch mode {
        case .create, .quickReview:
            return "Share"
        case .edit:
            return "Save"
        }
    }
    
    private var canSubmit: Bool {
        switch mode {
        case .create, .quickReview:
            return rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .edit:
            return hasChanges
        }
    }
    
    private var hasChanges: Bool {
        reviewText != originalReview || rating != originalRating
    }
    
    private var hasExistingReview: Bool {
        !originalReview.isEmpty || originalRating > 0
    }
    
    private var contentTitle: String {
        switch contentType {
        case .song(let song):
            return song.title
        case .album(let album):
            return album.title
        case .artist(let artist):
            return artist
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
        }
    }
    
    private var contentTypeName: String {
        switch contentType {
        case .song:
            return "song"
        case .album:
            return "album"
        case .artist:
            return "artist"
        }
    }
    
    private var artworkView: some View {
        Group {
            switch contentType {
            case .song(let song):
                MusicArtworkView(song: song)
            case .album(let album):
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.title)
                                .foregroundColor(.secondary)
                        )
                }
            case .artist(let artist):
                Circle()
                    .fill(LinearGradient(
                        gradient: Gradient(colors: [.blue.opacity(0.3), .purple.opacity(0.3)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .overlay(
                        Text(String(artist.prefix(2)).uppercased())
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.primary)
                    )
            }
        }
    }
    
    private var ratingDescription: String {
        switch rating {
        case 1: return "Didn't like it"
        case 2: return "It was okay"
        case 3: return "Liked it"
        case 4: return "Really liked it"
        case 5: return "Loved it!"
        default: return ""
        }
    }
    
    private var successTitle: String {
        switch mode {
        case .create, .quickReview:
            return "Review Shared!"
        case .edit:
            return "Review Updated!"
        }
    }
    
    private var successMessage: String {
        switch mode {
        case .create, .quickReview:
            return "Your \(contentTypeName) review is now visible to your followers"
        case .edit:
            return "Your changes have been saved"
        }
    }
    
    // MARK: - Actions
    
    private func setupInitialState() {
        reviewText = initialReview
        rating = initialRating
        originalReview = initialReview
        originalRating = initialRating
        
        if !hasLoadedData {
            loadExistingData()
        }
    }
    
    private func loadExistingData() {
        guard !hasLoadedData else { return }
        
        Task {
            let data = await reviewManager.loadReviewData(for: contentType.item)
            
            await MainActor.run {
                if reviewText.isEmpty && rating == 0 {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
                hasLoadedData = true
            }
        }
    }
    
    private func scheduleAutoSave() {
        guard mode != .quickReview else { return }
        
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 second delay
            if !Task.isCancelled && hasChanges {
                await performAutoSave()
            }
        }
    }
    
    private func performAutoSave() async {
        do {
            try await reviewManager.updateReview(
                for: contentType.item,
                review: reviewText,
                rating: rating > 0 ? rating : nil
            )
        } catch {
            // Auto-save errors are handled silently
        }
    }
    
    private func submitReview() {
        guard canSubmit else { return }
        
        isSubmitting = true
        
        Task {
            do {
                // Add to favorites first
                await addToFavorites()
                
                // Update review and rating
                try await reviewManager.updateReview(
                    for: contentType.item,
                    review: reviewText.trimmingCharacters(in: .whitespacesAndNewlines),
                    rating: rating > 0 ? rating : nil
                )
                
                // Refresh feed
                NotificationCenter.default.post(name: .refreshHomeFeed, object: nil)
                
                await MainActor.run {
                    showSuccessIndicator = true
                    onSuccess?()
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        isPresented = false
                    }
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    // Error handling is done in ReviewManager
                }
            }
        }
    }
    
    private func deleteReview() {
        Task {
            do {
                try await reviewManager.deleteReview(for: contentType.item)
                
                await MainActor.run {
                    onDelete?()
                    isPresented = false
                }
            } catch {
                // Error handling is done in ReviewManager
            }
        }
    }
    
    private func handleCancel() {
        onCancel?()
        isPresented = false
    }
    
    private func addToFavorites() async {
        switch contentType {
        case .song(let song):
            await profileViewModel.addFavoriteSong(song)
        case .album(let album):
            await profileViewModel.addFavoriteAlbum(album)
        case .artist(let artist):
            await profileViewModel.addFavoriteArtist(artist)
        }
    }
}

// MARK: - Extensions

extension ReviewContentType {
    var item: Any {
        switch self {
        case .song(let song):
            return song
        case .album(let album):
            return album
        case .artist(let artist):
            return artist
        }
    }
}

// MARK: - Notification Extension

extension Notification.Name {
    static let refreshHomeFeed = Notification.Name("refreshHomeFeed")
}

// MARK: - Preview

struct ReviewModal_Previews: PreviewProvider {
    static var previews: some View {
        ReviewModal(
            contentType: .song(Song(
                id: UUID(),
                title: "Sample Song",
                artist: "Sample Artist",
                album: "Sample Album",
                albumArtUrl: "",
                appleMusicId: nil,
                spotifyId: nil,
                duration: nil,
                releaseDate: nil,
                isrc: nil,
                metadata: nil
            )),
            mode: .create,
            style: .full,
            isPresented: .constant(true)
        )
    }
}