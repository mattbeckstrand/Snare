import SwiftUI
import Kingfisher
import UIKit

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
    let showShadow: Bool // NEW: controls drop-shadow drawing
    let showBackground: Bool // NEW: controls background and corner radius
    let maxReviewLines: Int?
    let onSuccess: (() -> Void)?
    let onDelete: (() -> Void)?
    let onUserTapped: (() -> Void)?
    let onCardTapped: (() -> Void)?
    let onAlbumArtTapped: ((UserFavorite) -> Void)?
    
    // MARK: - State
    @StateObject private var reviewService = UnifiedReviewService.shared
    private let draftService = ReviewDraftService.shared
    @State private var prefillFavorite: UserFavorite? = nil
    @State private var reviewText: String = ""
    @State private var reviewAttributedText: NSAttributedString = NSAttributedString(string: "")
    @State private var reviewTitle: String = ""
    @State private var rating: Double = 0
    @State private var originalReview: String = ""
    @State private var originalRating: Double = 0
    @State private var originalTitle: String = ""
    @State private var isSubmitting = false
    @State private var showDeleteAlert = false
    @State private var showFullReview = false
    @State private var validationMessage: String? = nil
    @State private var showDraftActionSheet: Bool = false
    @State private var showLoadDraftPrompt: Bool = false
    @FocusState private var isTextFieldFocused: Bool
    @FocusState private var isTitleFieldFocused: Bool
    // Local presentation for edit from display mode
    @State private var isEditing = false
    // Attachments (album reviews)
    @State private var isLoadingTracklist: Bool = false
    @State private var tracklist: [Song] = []
    @State private var showTrackSelector: Bool = false
    @State private var selectedSongIds: [UUID] = [] // preserves order
    @State private var originalSelectedSongIds: [UUID] = [] // track original attachments to detect changes
    @State private var trackSearchQuery: String = ""
    // Derived CTA state
    private var ctaCanSubmit: Bool { hasExistingReview ? hasChanges : canSubmit }
    // Performance: debounce markdown conversion while typing
    @State private var markdownDebounceWorkItem: DispatchWorkItem? = nil
    // Performance: cache parsed markdown for display mode
    @State private var cachedDisplayTextKey: String = ""
    @State private var cachedDisplayAttributed: AttributedString? = nil
    @State private var showOriginalOverlay: Bool = false
    // Auto-sizing editor height
    @State private var editorHeight: CGFloat = 240
    
    // MARK: - Initializers
    init(
        mode: Mode,
        contentType: ContentType,
        isPresented: Binding<Bool> = .constant(false),
        showUser: Bool = true,
        maxReviewLines: Int? = nil,
        showShadow: Bool = true, // NEW
        showBackground: Bool = true, // NEW
        onSuccess: (() -> Void)? = nil,
        onDelete: (() -> Void)? = nil,
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
        ,
        prefillFavorite: UserFavorite? = nil
    ) {
        self.mode = mode
        self.contentType = contentType
        self._isPresented = isPresented
        self.showUser = showUser
        self.maxReviewLines = maxReviewLines
        self.showShadow = showShadow // NEW
        self.showBackground = showBackground // NEW
        self.onSuccess = onSuccess
        self.onDelete = onDelete
        self.onUserTapped = onUserTapped
        self.onCardTapped = onCardTapped
        self.onAlbumArtTapped = onAlbumArtTapped
        self._prefillFavorite = State(initialValue: prefillFavorite)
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
                    VStack(spacing: 16) {
                        // Hero header with artwork and 5-star input
                        heroHeader

                        // Review text section (full-bleed, no card)
                        reviewTextSection

                        // Attachments section (albums and artists)
                        if supportsAttachments {
                            attachmentsSection
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    FrostedIconButton(systemName: "chevron.left", action: {
                        if isEditingExisting {
                            isPresented = false
                        } else {
                            showDraftActionSheet = true
                        }
                    })
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    // Keep top-right action for power users; primary CTA is the sticky bottom bar
                    if hasExistingReview {
                        Button("Save") { submitReview() }
                            .disabled(isSubmitting || !hasChanges)
                            .fontWeight(.semibold)
                            .foregroundColor((isSubmitting || !hasChanges) ? .gray : .blue)
                    } else {
                        Button("Post") { submitReview() }
                            .disabled(isSubmitting || !canSubmit)
                            .fontWeight(.semibold)
                            .foregroundColor(canSubmit && !isSubmitting ? .blue : .gray)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.never)
        .presentationDetents([.fraction(1.0)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(0)
        .ignoresSafeArea()
        .onAppear {
            setupInitialState()
            // If a draft exists for this content, offer to load it (new review only)
            if !isEditingExisting {
                if let key = draftKey(), draftService.loadDraft(for: key) != nil {
                    showLoadDraftPrompt = true
                }
            }
            // Bring keyboard up quickly so the first tap is responsive
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isTextFieldFocused = true
            }
        }
        .sheet(isPresented: $showTrackSelector) {
            NavigationView { trackSelectorView }
        }
        .alert("Delete Review", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                deleteReview()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete this review? This action cannot be undone.")
        }
        .confirmationDialog("", isPresented: $showDraftActionSheet, titleVisibility: .hidden) {
            Button("Delete", role: .destructive) { 
                // Do not save draft; just close
                isPresented = false 
            }
            Button("Save draft") { saveDraftAndClose() }
            Button("Cancel", role: .cancel) { }
        }
        .alert("Draft available", isPresented: $showLoadDraftPrompt) {
            Button("Use draft") { loadDraft() }
            Button("Discard", role: .destructive) { discardDraft() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("You have a saved draft for this \(contentTypeName).")
        }
    }

    // MARK: - Hero Header
    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            // Artwork background
            headerArtwork
                .frame(maxWidth: .infinity)
                .frame(height: 280)
                .clipped()
                .overlay(
                    // Gradient for readability
                    LinearGradient(
                        gradient: Gradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.55)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .cornerRadius(20)
                .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 8)

            // Title + stars
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(contentTitle)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let subtitle = contentSubtitle {
                        Text(subtitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                }

                FiveStarRatingInput(rating: $rating, size: 28)
                    .padding(.top, 4)

                if rating > 0 {
                    Text(String(format: "%.1f of 5", rating))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                }
            }
            .padding(20)
        }
        .contentShape(Rectangle())
        .onTapGesture { isTextFieldFocused = false }
    }

    @ViewBuilder
    private var headerArtwork: some View {
        if let urlString = headerArtworkURL, let url = URL(string: urlString), !urlString.isEmpty {
            KFImage(url)
                .resizable()
                .scaledToFill()
                .background(Color(.secondarySystemBackground))
        } else {
            ZStack {
                LinearGradient(
                    gradient: Gradient(colors: [Color.blue.opacity(0.25), Color.purple.opacity(0.25)]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                HStack(spacing: 12) {
                    artworkView
                        .frame(width: 120, height: 120)
                        .cornerRadius(16)
                        .shadow(radius: 6)
                    Spacer()
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var headerArtworkURL: String? {
        switch contentType {
        case .song(let song):
            return song.albumArtUrl
        case .album(let album):
            return album.artworkUrl
        case .artist:
            return nil
        case .userFavorite(let favorite, _):
            switch favorite.itemType {
            case "song":
                if let song = favorite.toSong() { return song.albumArtUrl }
                return extractArtUrl(from: favorite.itemMetadata, keys: ["albumArtUrl", "artUrl", "image"])
            case "album":
                if let album = favorite.toAlbum() { return album.artworkUrl }
                return extractArtUrl(from: favorite.itemMetadata, keys: ["albumArtUrl", "artUrl", "image"])
            case "artist":
                return extractArtUrl(from: favorite.itemMetadata, keys: ["artistArtUrl", "artUrl", "image"])
            default:
                return extractArtUrl(from: favorite.itemMetadata, keys: ["albumArtUrl", "artUrl", "image"]) // best effort
            }
        }
    }

    private func extractArtUrl(from jsonString: String?, keys: [String]) -> String? {
        guard let jsonString = jsonString, let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in keys {
            if let val = json[key] as? String, !val.isEmpty { return val }
        }
        return nil
    }

    // MARK: - Five Star Input
    struct FiveStarRatingInput: View {
        @Binding var rating: Double
        let size: CGFloat

        @State private var isDragging: Bool = false

        var body: some View {
            HStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { index in
                    starView(for: index)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        updateRatingFromDrag(locationX: value.location.x)
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
        }

        private func starView(for index: Int) -> some View {
            let lowerBound = Double(index)
            let symbol: String = {
                if rating >= lowerBound + 1.0 { return "star.fill" }
                if rating >= lowerBound + 0.5 { return "star.leadinghalf.filled" }
                return "star"
            }()
            return Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundColor(symbol == "star" ? Color.white.opacity(0.7) : Color.yellow)
                .shadow(color: Color.black.opacity(0.25), radius: 2, x: 0, y: 1)
                .accessibilityLabel(Text("Rate \(index + 1) stars"))
        }

        private func updateRatingFromDrag(locationX: CGFloat) {
            // Convert drag location to 0..5 scale with 0.5 steps
            let starWidth = size + 8 // size + spacing approximation
            let raw = max(0, min(5, Double(locationX / starWidth)))
            let stepped = (raw * 2).rounded() / 2
            rating = max(0.5, min(5.0, stepped))
        }
    }
    
    // MARK: - Display View (for read-only display)
    private var displayView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: showBackground ? 18 : 0)
                .fill(showBackground ? Color(.systemBackground) : Color.clear)
                .shadow(color: showShadow ? Color.black.opacity(0.08) : .clear, radius: showShadow ? 8 : 0, x: 0, y: 4)

            VStack(alignment: .leading, spacing: 12) {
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
        .contentShape(Rectangle())
        .onTapGesture {
            onCardTapped?()
        }
        .onAppear {
            loadReviewData()
        }
        // Original text overlay when tapping the Edited label
        .overlay(alignment: .center) {
            if showOriginalOverlay, let original = previousReviewText {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture { withAnimation { showOriginalOverlay = false } }
                    VStack(spacing: 12) {
                        HStack {
                            Text("Original")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button(action: { withAnimation { showOriginalOverlay = false } }) {
                                Image(systemName: "xmark")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.bottom, 2)
                        ScrollView {
                            if let attr = try? AttributedString(markdown: original) {
                                Text(attr)
                                    .foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(original)
                                    .foregroundColor(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxHeight: 280)
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.systemBackground))
                            .shadow(color: Color.black.opacity(0.2), radius: 16, x: 0, y: 6)
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $isEditing) {
            switch contentType {
            case .userFavorite(let favorite, _):
                if favorite.itemType == "song", let song = favorite.toSong() {
                    UnifiedReviewView.create(for: song, isPresented: $isEditing, onSuccess: { })
                } else if favorite.itemType == "album", let album = favorite.toAlbum() {
                    UnifiedReviewView.create(for: album, isPresented: $isEditing, onSuccess: { })
                } else if favorite.itemType == "artist", let artistName = favorite.title {
                    UnifiedReviewView.create(for: artistName, isPresented: $isEditing, onSuccess: { })
                }
            default:
                EmptyView()
            }
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack(spacing: 12) {
            if showUser, let profile = currentProfile {
                HStack(spacing: 12) {
                    if let userID = UUID(uuidString: profile.id) {
                        NavigationLink(destination: UserProfileView(userID: userID)) {
                            ProfileAvatar.medium(avatarUrl: profile.avatar_url)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        ProfileAvatar.medium(avatarUrl: profile.avatar_url)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.display_name ?? profile.username ?? "Unknown")
                            .appTextStyle(.body)
                            .foregroundColor(.primary)
                        HStack(spacing: 6) {
                            Text(currentUserFavorite?.createdAt ?? Date(), style: .time)
                                .appTextStyle(.secondary)
                                .foregroundColor(.secondary)
                            if let _ = editedAtDate, let label = editedLabel {
                                Button(action: { withAnimation { showOriginalOverlay = true } }) {
                                    Text(label)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                        .underline(false)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(previousReviewText == nil)
                            }
                        }
                    }
                }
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
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    // MARK: - Content View
    private var contentView: some View {
        HStack(alignment: .top, spacing: 16) {
            // Artwork
            artworkView
                .frame(width: 90, height: 90)
                .cornerRadius(14)
                .shadow(radius: 4)
                .onTapGesture {
                    if let fav = currentUserFavorite {
                        onAlbumArtTapped?(fav)
                    }
                }
            
            // Content info
            VStack(alignment: .leading, spacing: 8) {
                Text(contentTitle)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                
                if let subtitle = contentSubtitle {
                    Text(subtitle)
                        .appTextStyle(.body)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                if let albumName = contentAlbumName, !albumName.isEmpty {
                    Text(albumName)
                        .appTextStyle(.secondary)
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
    }
    
    // MARK: - Review Text View
    private func reviewTextView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let displayed = displayReviewText(text)
            let attributed: AttributedString? = {
                if cachedDisplayTextKey != displayed {
                    cachedDisplayAttributed = try? AttributedString(markdown: displayed)
                    cachedDisplayTextKey = displayed
                }
                return cachedDisplayAttributed
            }()
            if let attributed = attributed {
                Text(attributed)
                    .foregroundColor(.secondary)
                    .lineLimit(reviewTextLineLimit)
                    .multilineTextAlignment(.leading)
            } else {
                Text(displayed)
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .lineLimit(reviewTextLineLimit)
                    .multilineTextAlignment(.leading)
            }
                
                // if shouldShowReadMore(text) {
                //     Button(showFullReview ? "Show Less" : "Read More") {
                //         withAnimation(.easeInOut(duration: 0.3)) {
                //             showFullReview.toggle()
                //         }
                //     }
                //     .appTextStyle(.caption)
                //     .foregroundColor(.blue)
                // }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
                        .appTextStyle(.body)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                if let albumName = contentAlbumName, !albumName.isEmpty {
                    Text(albumName)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary.opacity(0.8))
                        .lineLimit(1)
                }
            }
            
            Spacer()
        }
    }
    
    // MARK: - Rating Section
    private var ratingSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Rate this \(contentTypeName)")
                    .appTextStyle(.sectionTitle)
                    .foregroundColor(.primary)
                Spacer()
                if rating > 0 {
                    Text(String(format: "%.1f/5", rating))
                        .appTextStyle(.caption)
                        .foregroundColor(.white)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.blue.opacity(0.9)))
                }
            }
            .padding(.leading, -8)
            
            HStack {
                Spacer()
                StarRatingSliderView(
                    rating: $rating,
                    size: 24,
                    onRatingChanged: { newRating in
                        // Optional: Add haptic feedback
                        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                        impactFeedback.impactOccurred()
                    }
                )
                Spacer()
            }

            if rating > 0 {
                Text(ratingDescription)
                    .appTextStyle(.body)
                    .foregroundColor(.secondary)
                    .padding(.top, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
        }
        // Add extra breathing room under stars so the card isn't tight at the bottom
        .padding(.bottom, 10)
    }
    
    // MARK: - Review Text Section
    private var reviewTextSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let message = validationMessage {
                Text(message)
                    .appTextStyle(.secondary)
                    .foregroundColor(.red)
                    .padding(.top, 4)
            }
            
            // Unified editor (title + body). Full width, aligned, no card.
            VStack(alignment: .leading, spacing: 10) {
                TextField("Add a title", text: $reviewTitle)
                    .font(.system(size: 32, weight: .heavy))
                    .foregroundColor(.primary)
                    .focused($isTitleFieldFocused)

                ZStack(alignment: .topLeading) {
                    if reviewAttributedText.string.isEmpty && !isTextFieldFocused {
                        Text("Write a review…")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .padding(.top, 2)
                    }
                    RichTextView(
                        attributedText: $reviewAttributedText,
                        isFocused: Binding<Bool>(
                            get: { isTextFieldFocused },
                            set: { isTextFieldFocused = $0 }
                        ),
                        command: $editorCommand,
                        onTextChange: { updated in
                            // Keep lightweight during typing; debounce updates to SwiftUI state
                            markdownDebounceWorkItem?.cancel()
                            let newText = updated.string
                            let work = DispatchWorkItem { self.reviewText = newText }
                            markdownDebounceWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
                        },
                        onSelectionAttributesChanged: { isBold, isItalic in
                            isBoldActive = isBold
                            isItalicActive = isItalic
                        },
                        onHeightChange: { h in
                            let minH: CGFloat = 240
                            let clamped = max(minH, h)
                            if abs(clamped - self.editorHeight) > 0.5 {
                                self.editorHeight = clamped
                            }
                        }
                    )
                    .frame(height: editorHeight)
                    .background(Color.clear)
                }
            }
            .padding(.horizontal, 0)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, -8)
            .contentShape(Rectangle())
            .onTapGesture { isTextFieldFocused = true }

            // Formatting toolbar
            formattingToolbar

            HStack {
                Spacer()
                Text("\(reviewAttributedText.string.count) characters")
                    .appTextStyle(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.leading, -8)
    }

    // MARK: - Formatting Toolbar
    enum EditorCommand { case bold, italic, bullet, tab }
    @State private var editorCommand: EditorCommand? = nil
    @State private var isBoldActive: Bool = false
    @State private var isItalicActive: Bool = false

    private var formattingToolbar: some View {
        HStack(spacing: 22) {
            Button(action: { isTextFieldFocused = true; editorCommand = .bold }) {
                Image(systemName: "bold")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(isBoldActive ? .white : .blue)
                    .padding(6)
                    .background(isBoldActive ? Color.blue : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Button(action: { isTextFieldFocused = true; editorCommand = .italic }) {
                Image(systemName: "italic")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(isItalicActive ? .white : .blue)
                    .padding(6)
                    .background(isItalicActive ? Color.blue : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Button(action: { isTextFieldFocused = true; editorCommand = .bullet }) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.blue)
            }
            // Replace indent with Tab functionality (insert four spaces)
            Button(action: { isTextFieldFocused = true; editorCommand = .tab }) {
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.blue)
            }
            Spacer()
            Button(action: { dismissKeyboard(); isTextFieldFocused = false; isTitleFieldFocused = false }) {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.blue)
            }
        }
        .padding(.horizontal, 0)
        .padding(.vertical, 10)
    }

    // String inserters no longer used when RichTextView is active; commands are sent instead
    private func insertQuote() {
        let prefix = "> "
        if reviewText.isEmpty || reviewText.hasSuffix("\n") {
            reviewText.append(prefix)
        } else {
            reviewText.append("\n" + prefix)
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Attachments Section (Albums)
    @ViewBuilder
    private var attachmentsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text("Attach favorite songs")
                    .appTextStyle(.sectionTitle)
                Spacer()
                Button(action: { showTrackSelector = true }) {
                    ZStack {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.blue)
                            .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                        if isLoadingTracklist { ProgressView().scaleEffect(0.8) }
                    }
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(isLoadingTracklist)
            }
            if !selectedSongIds.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(selectedSongIds.enumerated()), id: \.element) { index, songId in
                        if let song = tracklist.first(where: { $0.id == songId }) {
                            HStack(spacing: 12) {
                                ArtworkView(item: .song(song))
                                    .frame(width: 56, height: 56)
                                    .cornerRadius(12)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator).opacity(0.12), lineWidth: 0.5))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.system(size: 16, weight: .semibold))
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                HStack(spacing: 10) {
                                    Button(action: { moveAttachment(from: index, to: max(0, index - 1)) }) {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(index == 0 ? Color(.tertiaryLabel) : .blue)
                                    }.disabled(index == 0)
                                    Button(action: { moveAttachment(from: index, to: min(selectedSongIds.count - 1, index + 1)) }) {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(index >= selectedSongIds.count - 1 ? Color(.tertiaryLabel) : .blue)
                                    }.disabled(index >= selectedSongIds.count - 1)
                                    Button(action: { removeAttachment(at: index) }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.red)
                                    }
                                }
                            }
                            .padding(.vertical, 8)
                            if index < selectedSongIds.count - 1 {
                                Divider().padding(.leading, 68)
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .foregroundColor(Color(.tertiaryLabel))
                    Text("No songs attached yet")
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 6)
            }
        }
        .padding(.leading, -8)
    }

    private func moveAttachment(from: Int, to: Int) {
        guard from != to, from >= 0, to >= 0, from < selectedSongIds.count, to < selectedSongIds.count else { return }
        var ids = selectedSongIds
        let item = ids.remove(at: from)
        ids.insert(item, at: to)
        selectedSongIds = ids
    }
    private func removeAttachment(at index: Int) {
        guard index >= 0 && index < selectedSongIds.count else { return }
        selectedSongIds.remove(at: index)
    }

    // Track selector view
    private var trackSelectorView: some View {
        VStack(spacing: 0) {
            // Search field
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search songs", text: $trackSearchQuery)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)

            // List of tracks
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredTracklist, id: \.id) { song in
                        let isSelected = selectedSongIds.contains(song.id)
                        HStack(spacing: 12) {
                            ArtworkView(item: .song(song))
                                .frame(width: 52, height: 52)
                                .cornerRadius(12)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text(song.artist)
                                    .appTextStyle(.secondary)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(isSelected ? .blue : Color(.tertiaryLabel))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                        .background(Color(.systemBackground))
                        .onTapGesture { toggleAttachment(song) }
                        Divider().padding(.leading, 80)
                    }
                }
            }
            .overlay(alignment: .center) {
                if isLoadingTracklist { ProgressView("Loading tracklist...") }
                if !isLoadingTracklist && filteredTracklist.isEmpty {
                    VStack(spacing: 8) {
                        Text(trackSearchQuery.isEmpty ? "No songs found." : "No matches for \"\(trackSearchQuery)\"")
                            .appTextStyle(.secondary)
                            .foregroundColor(.secondary)
                        Text("Try a different search or browse the list.")
                            .appTextStyle(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle("Pick Songs")
            .navigationBarTitleDisplayMode(.large)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("\(selectedSongIds.count) selected")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
                Spacer()
                Button(action: { showTrackSelector = false }) {
                    Text("Add")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selectedSongIds.isEmpty ? Color.gray.opacity(0.6) : Color.blue))
                }
                .disabled(selectedSongIds.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .overlay(
                Rectangle().frame(height: 0.5).foregroundColor(Color(.separator)).opacity(0.5), alignment: .top
            )
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) { Button("Close") { showTrackSelector = false } }
            ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { showTrackSelector = false } }
        }
    }

    private var filteredTracklist: [Song] {
        let q = trackSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return tracklist }
        let lower = q.lowercased()
        return tracklist.filter { $0.title.lowercased().contains(lower) || $0.artist.lowercased().contains(lower) }
    }
    private func toggleAttachment(_ song: Song) {
        if let idx = selectedSongIds.firstIndex(of: song.id) {
            selectedSongIds.remove(at: idx)
        } else {
            selectedSongIds.append(song.id)
        }
    }
    
    // MARK: - Supporting Views
    private var artworkView: some View {
        switch contentType {
        case .song(let song):
            return AnyView(ArtworkView(item: .song(song)))
        case .album(let album):
            return AnyView(ArtworkView(item: .album(name: album.title, artist: album.artist, url: album.artworkUrl)))
        case .artist:
            return AnyView(ArtworkView(item: .artist(name: contentTitle, url: nil)))
        case .userFavorite(let favorite, _):
            switch favorite.itemType {
            case "song":
                if let song = favorite.toSong() {
                    return AnyView(ArtworkView(item: .song(song)))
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
                    return AnyView(ArtworkView(item: .song(albumSong)))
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
                        return AnyView(ArtworkView(item: .song(fallbackSong)))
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
                
                return AnyView(ArtworkView(item: .artist(name: favorite.title ?? favorite.artist ?? "Unknown Artist", url: artistArtworkUrl)))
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
                    .appTextStyle(.secondary)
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
            return "Posting..."
        }
        return hasExistingReview ? "Save" : "Post Review"
    }
    
    private var canSubmit: Bool {
        let hasRatingOrText = rating > 0 || !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if supportsAttachments {
            return hasRatingOrText || !selectedSongIds.isEmpty
        }
        return hasRatingOrText
    }
    
    private var hasChanges: Bool {
        // A change is a new rating, new review text, or attachments change (albums)
        if supportsAttachments {
            return rating != originalRating || reviewText != originalReview || reviewTitle != originalTitle || attachmentsChanged
        }
        return rating != originalRating || reviewText != originalReview || reviewTitle != originalTitle
    }

    private var attachmentsChanged: Bool {
        guard supportsAttachments else { return false }
        return selectedSongIds != originalSelectedSongIds
    }
    
    private var hasExistingReview: Bool {
        !originalReview.isEmpty || originalRating > 0
    }

    private var isEditingExisting: Bool {
        prefillFavorite != nil || hasExistingReview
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

    private var supportsAttachments: Bool {
        switch contentType {
        case .album, .artist:
            return true
        default:
            return false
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
        guard let favorite = currentUserFavorite, 
              let currentUserId = AuthService.shared.session?.user.id else { return false }
        let reviewUserIdLower = favorite.userId.lowercased()
        let currentIdLower = currentUserId.uuidString.lowercased()
        return reviewUserIdLower == currentIdLower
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

    // Determine if the review has an editedAt watermark in metadata
    private var editedAtDate: Date? {
        guard let meta = currentUserFavorite?.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let edited = json["editedAt"] as? String {
            return ISO8601DateFormatter().date(from: edited)
        }
        return nil
    }

    private var editedLabel: String? {
        guard let date = editedAtDate else { return nil }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        let rel = f.localizedString(for: date, relativeTo: Date())
        // Remove “ago” for a tighter label like “Edited 3m”
        let trimmed = rel.replacingOccurrences(of: " ago", with: "")
        return "Edited \(trimmed)"
    }

    private var previousReviewText: String? {
        guard let meta = currentUserFavorite?.itemMetadata,
              let data = meta.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let prev = json["previousReview"] as? String, !prev.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return prev
        }
        return nil
    }

    // MARK: - Markdown <-> AttributedString helpers
    private func markdownToAttributed(_ markdown: String) -> NSAttributedString {
        if markdown.isEmpty { return NSAttributedString(string: "") }
        if let attributed = try? AttributedString(markdown: markdown) {
            return NSAttributedString(attributed)
        }
        return NSAttributedString(string: markdown)
    }

    private func attributedToMarkdown(_ attributed: NSAttributedString) -> String {
        if attributed.string.isEmpty { return "" }
        let result = NSMutableString()
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length), options: []) { attrs, range, _ in
            let substring = (attributed.string as NSString).substring(with: range)
            guard let font = attrs[.font] as? UIFont else {
                result.append(substring)
                return
            }
            let traits = font.fontDescriptor.symbolicTraits
            let isBold = traits.contains(.traitBold)
            let isItalic = traits.contains(.traitItalic)
            let markers: String = isBold && isItalic ? "***" : (isBold ? "**" : (isItalic ? "*" : ""))
            if markers.isEmpty {
                result.append(substring)
            } else {
                let wrapped = wrapMarkdownTight(substring, markers: markers)
                result.append(wrapped)
            }
        }
        return result as String
    }

    // Wrap emphasis markers tightly around non-whitespace content
    private func wrapMarkdownTight(_ text: String, markers: String) -> String {
        guard !text.isEmpty, !markers.isEmpty else { return text }
        var start = text.startIndex
        var end = text.endIndex
        while start < end, text[start].isWhitespace { start = text.index(after: start) }
        while end > start, text[text.index(before: end)].isWhitespace { end = text.index(before: end) }
        let leading = String(text[..<start])
        let core = String(text[start..<end])
        let trailing = String(text[end..<text.endIndex])
        guard !core.isEmpty else { return text }
        return leading + markers + core + markers + trailing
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
        // If provided a favorite to prefill from (edit from feed), hydrate immediately for snappy UX
        if let fav = prefillFavorite {
            // Pre-populate text and rating
            let text = fav.review ?? ""
            let r = fav.rating ?? 0
            self.reviewText = text
            self.originalReview = text
            self.rating = r
            self.originalRating = r
            // Convert markdown to attributed off the main thread to keep UI responsive
            let textToConvert = text
            DispatchQueue.global(qos: .userInitiated).async {
                let converted = markdownToAttributed(textToConvert)
                DispatchQueue.main.async {
                    self.reviewAttributedText = converted
                }
            }
            // Prefill title from metadata if present
            if let meta = fav.itemMetadata,
               let data = meta.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let t = json["reviewTitle"] as? String {
                self.reviewTitle = t
                self.originalTitle = t
            }
            // Prefill attachments (metadata fallback); service fetch will reconcile later
            if supportsAttachments, let meta = fav.itemMetadata,
               let data = meta.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let idStrings = json["attachedSongIds"] as? [String] {
                let ids = idStrings.compactMap { UUID(uuidString: $0) }
                self.selectedSongIds = ids
                self.originalSelectedSongIds = ids
            }
        }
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
                let toConvert = data.review
                DispatchQueue.global(qos: .userInitiated).async {
                    let converted = markdownToAttributed(toConvert)
                    DispatchQueue.main.async { self.reviewAttributedText = converted }
                }
                let title = await reviewService.getReviewTitle(for: song) ?? ""
                await MainActor.run { reviewTitle = title; originalTitle = title }
            case .album(let album):
                let data = await reviewService.loadReviewData(for: album)
                await MainActor.run {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
                let toConvertA = data.review
                DispatchQueue.global(qos: .userInitiated).async {
                    let converted = markdownToAttributed(toConvertA)
                    DispatchQueue.main.async { self.reviewAttributedText = converted }
                }
                // Also load any previously attached songs
                let existing = await reviewService.getAttachedSongIds(for: album)
                await MainActor.run {
                    selectedSongIds = existing
                    originalSelectedSongIds = existing
                }
                await loadTracklist(for: album)
                let title = await reviewService.getReviewTitle(for: album) ?? ""
                await MainActor.run { reviewTitle = title; originalTitle = title }
            case .artist(let artist):
                let data = await reviewService.loadReviewData(for: artist)
                await MainActor.run {
                    reviewText = data.review
                    rating = data.rating
                    originalReview = data.review
                    originalRating = data.rating
                }
                let toConvertB = data.review
                DispatchQueue.global(qos: .userInitiated).async {
                    let converted = markdownToAttributed(toConvertB)
                    DispatchQueue.main.async { self.reviewAttributedText = converted }
                }
                // Load previously attached songs for artist
                let existing = await reviewService.getAttachedSongIds(for: artist)
                await MainActor.run {
                    selectedSongIds = existing
                    originalSelectedSongIds = existing
                }
                await loadTracklist(forArtist: artist)
                let title = await reviewService.getReviewTitle(for: artist) ?? ""
                await MainActor.run { reviewTitle = title; originalTitle = title }
            case .userFavorite:
                // Data already available from the favorite object
                break
            }
        }
    }

    private func loadTracklist(for album: Album) async {
        guard !isLoadingTracklist else { return }
        await MainActor.run { isLoadingTracklist = true }
        do {
            // Prefer Spotify first to avoid MusicKit authorization prompts and QUIC warnings
            var tracks: [Song] = []
            var spotifyTracks: [Song] = []
            if let spotifyId = album.spotifyId, !spotifyId.isEmpty {
                spotifyTracks = (try? await SpotifyService.shared.getAlbumTracks(albumId: spotifyId)) ?? []
            } else {
                if let first = try? await SpotifyService.shared.searchAlbums(query: "\(album.title) \(album.artist)", limit: 1).first, let sId = first.spotifyId {
                    spotifyTracks = (try? await SpotifyService.shared.getAlbumTracks(albumId: sId)) ?? []
                }
            }
            tracks = spotifyTracks

            // If Spotify is empty, try Apple Music silently if already authorized
            if tracks.isEmpty, await AppleMusicAuthService.shared.isAuthorized() {
                if let amId = album.appleMusicId, !amId.isEmpty {
                    tracks = (try? await AppleMusicService.shared.getAlbumTracks(albumId: amId)) ?? []
                } else {
                    tracks = (try? await AppleMusicService.shared.getAlbumTracks(albumName: album.title, artistName: album.artist)) ?? []
                }
            }

            // Last resort: DB fallback
            if tracks.isEmpty {
                let fallback = try await MusicService.shared.getSongsByAlbum(album.title)
                let token = album.artist.lowercased().components(separatedBy: " & ").first ?? album.artist.lowercased()
                let filtered = fallback.filter { $0.artist.lowercased().contains(token) }
                tracks = filtered
            }
            await MainActor.run {
                self.tracklist = tracks
                self.isLoadingTracklist = false
            }
        } catch {
            // Fallback to database search if MusicKit fails
            do {
                let fallback = try await MusicService.shared.getSongsByAlbum(album.title)
                let token = album.artist.lowercased().components(separatedBy: " & ").first ?? album.artist.lowercased()
                let filtered = fallback.filter { $0.artist.lowercased().contains(token) }
                await MainActor.run {
                    self.tracklist = filtered
                    self.isLoadingTracklist = false
                }
            } catch {
                await MainActor.run { self.isLoadingTracklist = false }
            }
        }
    }

    private func loadTracklist(forArtist artist: String) async {
        guard !isLoadingTracklist else { return }
        await MainActor.run { isLoadingTracklist = true }
        do {
            var tracks: [Song] = []
            // Prefer Spotify search for top tracks by artist name
            // We don't have a direct "top tracks" API wrapper; search by artist name and use DB fallback
            let spotifyResults = (try? await SpotifyService.shared.search(query: artist, limit: 50)) ?? []
            // Filter to songs where artist list contains the artist name (case-insensitive)
            let filteredSpotify = spotifyResults.filter { $0.artist.lowercased().contains(artist.lowercased()) || ($0.artistNames ?? []).map { $0.lowercased() }.contains(artist.lowercased()) }
            tracks = filteredSpotify

            if tracks.isEmpty {
                // DB fallback
                let dbTracks = try await MusicService.shared.getSongsByArtist(artist)
                tracks = dbTracks
            }
            await MainActor.run {
                self.tracklist = tracks
                self.isLoadingTracklist = false
            }
        } catch {
            await MainActor.run { self.isLoadingTracklist = false }
        }
    }
    
    private func submitReview() {
        // Dismiss keyboard immediately when share button is pressed
        isTextFieldFocused = false
        
        validationMessage = nil
        // Check if we have something to submit (either rating or review text)
        if rating == 0 && reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            validationMessage = "Please add a rating or write a review."
            return
        }
        
        // Content filtering (allow profanity; still block severe violations via service)
        if !reviewText.isEmpty {
            // No character limit for reviews: disable maxLength
            let filterResult = ContentFilterService.shared.filterContent(reviewText, maxLength: nil)
            if !filterResult.isAppropriate {
                validationMessage = filterResult.errorMessage ?? "Please revise your review to follow guidelines."
                return
            }
        }
        
        Task {
            await MainActor.run {
                isSubmitting = true
            }
            
                do {
                    // Convert rich text back to markdown for saving
                    let markdownString = attributedToMarkdown(reviewAttributedText)
                    let reviewToSubmit = markdownString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : markdownString
                let ratingToSubmit = rating > 0 ? rating : nil
                
                switch contentType {
                case .song(let song):
                    try await reviewService.updateReview(for: song, review: reviewToSubmit, rating: ratingToSubmit, reviewTitle: reviewTitle)
                case .album(let album):
                    // Persist attachments for albums
                    // Persist ordered attachments. If we have full Song objects from tracklist, map them to match order reliably.
                    if !selectedSongIds.isEmpty {
                        // Try to build Song array in the selected order from in-memory tracklist
                        var orderedSongs: [Song] = selectedSongIds.compactMap { id in tracklist.first(where: { $0.id == id }) }
                        // If we couldn't map from the local tracklist (e.g. not loaded), try fetching from backend
                        if orderedSongs.isEmpty {
                            if let fetched: [Song] = try? await SupabaseService.shared.fetchSongsByIdsOrdered(selectedSongIds), !fetched.isEmpty {
                                orderedSongs = fetched
                            }
                        }
                        if !orderedSongs.isEmpty {
                            // Use resilient path that ensures each song exists; skips failures so posting still succeeds
                            try await reviewService.updateReview(for: album, review: reviewToSubmit, rating: ratingToSubmit, attachedSongs: orderedSongs, reviewTitle: reviewTitle)
                        } else {
                            // Could not resolve attachments reliably; post without attachments to avoid failures
                            try await reviewService.updateReview(for: album, review: reviewToSubmit, rating: ratingToSubmit, reviewTitle: reviewTitle)
                        }
                    } else {
                        // If user removed all attachments explicitly, clear them; otherwise preserve
                        if attachmentsChanged && !originalSelectedSongIds.isEmpty {
                            try await reviewService.updateReview(for: album, review: reviewToSubmit, rating: ratingToSubmit, attachedSongIds: [], reviewTitle: reviewTitle)
                        } else {
                            // Preserve existing attachments by not sending any attachment parameter
                            try await reviewService.updateReview(for: album, review: reviewToSubmit, rating: ratingToSubmit, reviewTitle: reviewTitle)
                        }
                    }
                case .artist(let artist):
                    // Persist attachments for artists
                    if !selectedSongIds.isEmpty {
                        // Try to build Song array in the selected order from in-memory tracklist
                        var orderedSongs: [Song] = selectedSongIds.compactMap { id in tracklist.first(where: { $0.id == id }) }
                        // If not available locally, try fetching from backend by IDs
                        if orderedSongs.isEmpty {
                            if let fetched: [Song] = try? await SupabaseService.shared.fetchSongsByIdsOrdered(selectedSongIds), !fetched.isEmpty {
                                orderedSongs = fetched
                            }
                        }
                        if !orderedSongs.isEmpty {
                            try await reviewService.updateReview(for: artist, review: reviewToSubmit, rating: ratingToSubmit, attachedSongs: orderedSongs, reviewTitle: reviewTitle)
                        } else {
                            // Fall back to posting without attachments to guarantee success
                            try await reviewService.updateReview(for: artist, review: reviewToSubmit, rating: ratingToSubmit, reviewTitle: reviewTitle)
                        }
                    } else {
                        if attachmentsChanged && !originalSelectedSongIds.isEmpty {
                            try await reviewService.updateReview(for: artist, review: reviewToSubmit, rating: ratingToSubmit, attachedSongIds: [], reviewTitle: reviewTitle)
                        } else {
                            try await reviewService.updateReview(for: artist, review: reviewToSubmit, rating: ratingToSubmit, reviewTitle: reviewTitle)
                        }
                    }
                case .userFavorite:
                    break
                }
                
                await MainActor.run {
                    isSubmitting = false
                    // Clear any saved draft upon success
                    discardDraft()
                    isPresented = false
                    onSuccess?()

                    // Navigate user to Home tab so they can see their new review
                    NotificationCenter.default.post(name: NSNotification.Name("SwitchToTab"), object: nil, userInfo: ["tabIndex": 0])

                    // Ask any RecentPlays sheet / story view to close
                    NotificationCenter.default.post(name: .dismissRecentPlays, object: nil)
                    
                    // Dismiss the song selection modal (the plus button modal)
                    NotificationCenter.default.post(name: NSNotification.Name("dismissSongSelection"), object: nil)
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    validationMessage = "Failed to post review: \(error.localizedDescription)"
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
        // Present local edit sheet when invoked from display mode
        isEditing = true
    }

    // MARK: - Drafts
    private func draftKey() -> String? {
        switch contentType {
        case .song(let song):
            return "song_\(song.id.uuidString.lowercased())"
        case .album(let album):
            return "album_\(album.id.uuidString.lowercased())"
        case .artist(let artistName):
            // Use normalized artist name as key
            let key = artistName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { return nil }
            return "artist_\(key)"
        case .userFavorite:
            return nil
        }
    }

    private func saveDraftAndClose() {
        guard let key = draftKey() else { isPresented = false; return }
        let draft = ReviewDraftService.Draft(title: reviewTitle.isEmpty ? nil : reviewTitle,
                                             body: attributedToMarkdown(reviewAttributedText),
                                             rating: rating,
                                             updatedAt: Date())
        draftService.saveDraft(draft, for: key)
        isPresented = false
    }

    private func loadDraft() {
        guard let key = draftKey(), let d = draftService.loadDraft(for: key) else { return }
        reviewTitle = d.title ?? ""
        reviewText = d.body
        // Convert saved markdown to attributed on load for proper styling
        reviewAttributedText = markdownToAttributed(d.body)
        rating = d.rating
    }

    private func discardDraft() {
        if let key = draftKey() { draftService.clearDraft(for: key) }
    }
}

// MARK: - Design Helpers
extension View {
    func sectionCard() -> some View {
        self
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.systemBackground))
                    .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(.separator).opacity(0.15), lineWidth: 0.5)
                    )
            )
    }
}

// MARK: - Convenience Initializers
extension UnifiedReviewView {
    // For creating new reviews
    static func create<T>(for item: T, isPresented: Binding<Bool>, onSuccess: (() -> Void)? = nil, prefillFavorite: UserFavorite? = nil) -> UnifiedReviewView {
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
            onSuccess: onSuccess,
            prefillFavorite: prefillFavorite
        )
    }
    
    // For displaying existing reviews
    static func display(
        favorite: UserFavorite,
        profile: Profile?,
        showShadow: Bool = true, // NEW
        showBackground: Bool = true, // NEW
        onUserTapped: (() -> Void)? = nil,
        onCardTapped: (() -> Void)? = nil,
        onAlbumArtTapped: ((UserFavorite) -> Void)? = nil
    ) -> UnifiedReviewView {
        UnifiedReviewView(
            mode: .display,
            contentType: .userFavorite(favorite, profile),
            showUser: true,
            maxReviewLines: nil,
            showShadow: showShadow,
            showBackground: showBackground,
            onUserTapped: onUserTapped,
            onCardTapped: onCardTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
    
    // For card display (simplified)
    static func card(favorite: UserFavorite, profile: Profile?, onUserTapped: (() -> Void)? = nil, onCardTapped: (() -> Void)? = nil, onAlbumArtTapped: ((UserFavorite) -> Void)? = nil) -> UnifiedReviewView {
        UnifiedReviewView(
            mode: .display,
            contentType: .userFavorite(favorite, profile),
            showUser: true,
            onUserTapped: onUserTapped,
            onCardTapped: onCardTapped,
            onAlbumArtTapped: onAlbumArtTapped
        )
    }
}

// MARK: - UIKit-backed RichTextView
struct RichTextView: UIViewRepresentable {
    @Binding var attributedText: NSAttributedString
    @Binding var isFocused: Bool
    @Binding var command: UnifiedReviewView.EditorCommand?
    var onTextChange: (NSAttributedString) -> Void
    var onSelectionAttributesChanged: ((Bool, Bool) -> Void)? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isScrollEnabled = false
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        let bodyFont = UIFont.preferredFont(forTextStyle: .body)
        tv.font = bodyFont
        tv.textColor = .label
        tv.typingAttributes = [
            .font: bodyFont,
            .foregroundColor: UIColor.label
        ]
        tv.adjustsFontForContentSizeCategory = true
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.attributedText = context.coordinator.normalized(attributedText, baseFont: bodyFont)
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if context.coordinator.suppressNextUpdate {
            // Skip re-applying content when the change just came from the user typing
            context.coordinator.suppressNextUpdate = false
        } else if !uiView.attributedText.isEqual(to: attributedText) {
            let bodyFont = (uiView.font ?? UIFont.preferredFont(forTextStyle: .body))
            let normalized = context.coordinator.normalized(attributedText, baseFont: bodyFont)
            let currentSelection = uiView.selectedRange
            uiView.attributedText = normalized
            uiView.selectedRange = currentSelection
        }

        if isFocused && !uiView.isFirstResponder {
            uiView.becomeFirstResponder()
        }

        if let cmd = command {
            // Defer execution to the next runloop to avoid mutating SwiftUI state during an update cycle,
            // which can cause view invalidation or crashes when toggling formatting.
            DispatchQueue.main.async {
                switch cmd {
                case .bold: context.coordinator.toggleBold(uiView)
                case .italic: context.coordinator.toggleItalic(uiView)
                case .bullet: context.coordinator.insertBullet(uiView)
                case .tab: context.coordinator.insertTab(uiView)
                }
                self.command = nil
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextView
        var suppressNextUpdate: Bool = false

        init(parent: RichTextView) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            // Mark that the next SwiftUI update originates from user typing to avoid re-applying
            suppressNextUpdate = true
            parent.attributedText = textView.attributedText
            parent.onTextChange(textView.attributedText)
            // Auto-size height to fit content
            let fittingSize = CGSize(width: textView.bounds.width, height: .greatestFiniteMagnitude)
            let size = textView.sizeThatFits(fittingSize)
            parent.onHeightChange?(size.height)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused = true
            notifySelectionTraits(textView)
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.isFocused = false
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            notifySelectionTraits(textView)
        }

        private func applyTrait(_ trait: UIFontDescriptor.SymbolicTraits, to textView: UITextView) {
            let selectedRange = textView.selectedRange
            guard selectedRange.length > 0 else {
                // Toggle typing attributes
                var attrs = textView.typingAttributes
                let currentFont = (attrs[.font] as? UIFont) ?? UIFont.preferredFont(forTextStyle: .body)
                var traits = currentFont.fontDescriptor.symbolicTraits
                if traits.contains(trait) {
                    traits.remove(trait)
                } else {
                    traits.insert(trait)
                }
                if let newDescriptor = currentFont.fontDescriptor.withSymbolicTraits(traits) {
                    // Preserve current point size explicitly to avoid invisible text due to size: 0
                    attrs[.font] = UIFont(descriptor: newDescriptor, size: currentFont.pointSize)
                    if attrs[.foregroundColor] == nil { attrs[.foregroundColor] = UIColor.label }
                    textView.typingAttributes = attrs
                }
                notifySelectionTraits(textView)
                return
            }

            let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
            mutable.enumerateAttribute(.font, in: NSRange(location: selectedRange.location, length: selectedRange.length), options: []) { value, range, _ in
                let baseFont = (value as? UIFont) ?? UIFont.preferredFont(forTextStyle: .body)
                var traits = baseFont.fontDescriptor.symbolicTraits
                if traits.contains(trait) {
                    traits.remove(trait)
                } else {
                    traits.insert(trait)
                }
                if let newDescriptor = baseFont.fontDescriptor.withSymbolicTraits(traits) {
                    let preferredSize = UIFont.preferredFont(forTextStyle: .body).pointSize
                    let newFont = UIFont(descriptor: newDescriptor, size: preferredSize)
                    mutable.addAttribute(.font, value: newFont, range: range)
                }
            }
            textView.attributedText = mutable
            textView.selectedRange = selectedRange
            parent.attributedText = mutable
            parent.onTextChange(mutable)
            notifySelectionTraits(textView)
        }

        func toggleBold(_ textView: UITextView) { applyTrait(.traitBold, to: textView) }
        func toggleItalic(_ textView: UITextView) { applyTrait(.traitItalic, to: textView) }

        func insertBullet(_ textView: UITextView) {
            let bullet = "• "
            insertText(bullet, into: textView, newLineIfNeeded: true)
        }

        func insertTab(_ textView: UITextView) {
            insertText("    ", into: textView, newLineIfNeeded: false)
        }

        private func insertText(_ text: String, into textView: UITextView, newLineIfNeeded: Bool) {
            let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
            var insertText = text
            if newLineIfNeeded {
                if textView.selectedRange.location == 0 {
                    // no-op
                } else {
                    let prevCharRange = NSRange(location: textView.selectedRange.location - 1, length: 1)
                    if let prev = Range(prevCharRange, in: mutable.string), mutable.string[prev] != "\n" {
                        insertText = "\n" + text
                    }
                }
            }
            var attrs = textView.typingAttributes
            if attrs[.font] == nil { attrs[.font] = UIFont.preferredFont(forTextStyle: .body) }
            if attrs[.foregroundColor] == nil { attrs[.foregroundColor] = UIColor.label }
            let insertAttributed = NSAttributedString(string: insertText, attributes: attrs)
            mutable.replaceCharacters(in: textView.selectedRange, with: insertAttributed)
            let newCursor = NSRange(location: textView.selectedRange.location + insertAttributed.length, length: 0)
            textView.attributedText = mutable
            textView.selectedRange = newCursor
            parent.attributedText = mutable
            parent.onTextChange(mutable)
            notifySelectionTraits(textView)
        }

        // Normalize all runs to body font size while preserving bold/italic traits
        func normalized(_ attributed: NSAttributedString, baseFont: UIFont) -> NSAttributedString {
            let mutable = NSMutableAttributedString(attributedString: attributed)
            let full = NSRange(location: 0, length: mutable.length)
            mutable.enumerateAttribute(.font, in: full, options: []) { value, range, _ in
                let runFont = (value as? UIFont) ?? baseFont
                let traits = runFont.fontDescriptor.symbolicTraits
                let baseDescriptor = baseFont.fontDescriptor
                if let newDescriptor = baseDescriptor.withSymbolicTraits(traits) {
                    let newFont = UIFont(descriptor: newDescriptor, size: baseFont.pointSize)
                    mutable.addAttribute(.font, value: newFont, range: range)
                } else {
                    mutable.addAttribute(.font, value: baseFont, range: range)
                }
            }
            // Ensure color is label if missing
            mutable.enumerateAttribute(.foregroundColor, in: full, options: []) { value, range, _ in
                if value == nil {
                    mutable.addAttribute(.foregroundColor, value: UIColor.label, range: range)
                }
            }
            return mutable
        }

        private func notifySelectionTraits(_ textView: UITextView) {
            let selectedRange = textView.selectedRange
            var isBold = false
            var isItalic = false
            if selectedRange.length > 0 {
                let attrs = textView.attributedText.attributes(at: selectedRange.location, effectiveRange: nil)
                if let font = attrs[.font] as? UIFont {
                    let traits = font.fontDescriptor.symbolicTraits
                    isBold = traits.contains(.traitBold)
                    isItalic = traits.contains(.traitItalic)
                }
            } else {
                let attrs = textView.typingAttributes
                if let font = attrs[.font] as? UIFont {
                    let traits = font.fontDescriptor.symbolicTraits
                    isBold = traits.contains(.traitBold)
                    isItalic = traits.contains(.traitItalic)
                }
            }
            parent.onSelectionAttributesChanged?(isBold, isItalic)
        }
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
