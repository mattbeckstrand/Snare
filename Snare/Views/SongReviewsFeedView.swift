import SwiftUI

struct SongReviewsFeedView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    let startingSong: Song?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    @State private var isEditingReview = false
    
    private var songs: [Song] {
        return profileViewModel.favoriteSongs
    }
    
    private var startingIndex: Int {
        guard let startingSong = startingSong,
              let index = songs.firstIndex(where: { $0.id == startingSong.id }) else {
            return 0
        }
        return index
    }
    
    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                scrollContent(proxy: proxy)
                    .onAppear { scrollToTarget(using: proxy) }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            leadingToolbar
            keyboardToolbar
        }
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(.white, for: .navigationBar)
        .preferredColorScheme(.light)
        // Always-visible Done button overlay
        .safeAreaInset(edge: .top) {
            if !isEditingReview {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.headline)
                        .foregroundColor(.blue)
                        .padding(.trailing, 16)
                }
                .padding(.top, 8)
            }
        }
    }
    
    // MARK: - Extracted Sub-Views
    @ViewBuilder
    private func scrollContent(proxy: ScrollViewProxy) -> some View {
        if #available(iOS 17.0, *) {
            verticalPagingList
        } else {
            horizontalPagingTabs
        }
    }

    // iOS 17 vertical pager
    private var verticalPagingList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    SongReviewCard(
                        song: song,
                        profileViewModel: profileViewModel,
                        index: index,
                        totalCount: songs.count,
                        isEditing: $isEditingReview
                    )
                    .containerRelativeFrame(.vertical)
                    .id(index)
                    .onAppear { scrollPosition = index }
                }
            }
        }
        .scrollTargetBehavior(.paging)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .bottom)
    }

    // iOS 16 and earlier horizontal pager
    private var horizontalPagingTabs: some View {
        TabView(selection: $scrollPosition) {
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                SongReviewCard(
                    song: song,
                    profileViewModel: profileViewModel,
                    index: index,
                    totalCount: songs.count,
                    isEditing: $isEditingReview
                )
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    // MARK: - Toolbar Pieces
    private var leadingToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button("Close") { dismiss() }
                .foregroundColor(.black)
        }
    }

    private var keyboardToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            .font(.headline)
            .foregroundColor(.blue)
        }
    }

    // MARK: - Helpers
    private func scrollToTarget(using proxy: ScrollViewProxy) {
        guard !hasScrolledToTarget,
              let start = startingSong,
              let target = songs.firstIndex(where: { $0.id == start.id }) else { return }

        if #available(iOS 17.0, *) {
            proxy.scrollTo(target, anchor: .top)
        } else {
            scrollPosition = target
        }
        hasScrolledToTarget = true
    }
}

struct SongReviewCard: View {
    let song: Song
    @ObservedObject var profileViewModel: ProfileViewModel
    let index: Int
    let totalCount: Int
    @Binding var isEditing: Bool
    
    @StateObject private var reviewManager = ReviewManager.shared
    @State private var review: String = ""
    @State private var rating: Int = 0
    @State private var isLoading = true
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var isReviewFieldFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            if !isReviewFieldFocused {
                CachedAsyncImage(urlString: song.albumArtUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 280, height: 280)
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.1), radius: 10)
                .transition(.opacity)

                VStack(spacing: 4) {
                    Text(song.title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.black)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(song.artist)
                        .font(.headline)
                        .foregroundColor(.gray)
                        .lineLimit(1)
                    Text(song.album)
                        .font(.subheadline)
                        .foregroundColor(.gray.opacity(0.8))
                        .lineLimit(1)
                }
                .transition(.opacity)
                
                ratingView
                    .transition(.opacity)
            }
            
            reviewView
            
            Spacer(minLength: 20)
        }
        .animation(.easeInOut(duration: 0.35), value: isReviewFieldFocused)
        .padding(.horizontal, 24)
        .padding(.top, 48)
        .onAppear {
            loadReviewData()
        }
        .onChange(of: isReviewFieldFocused) { focused in
            isEditing = focused
        }
    }
    
    private var ratingView: some View {
        VStack(spacing: 8) {
            Text("Your Rating")
                .font(.headline)
                .foregroundColor(.black)
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
            } else {
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { starIndex in
                        Button(action: {
                            rating = starIndex
                            Task {
                                do {
                                    try await reviewManager.updateRating(for: song, rating: starIndex)
                                } catch {
                                    // Error handled by ReviewManager
                                }
                            }
                        }) {
                            Image(systemName: starIndex <= rating ? "star.fill" : "star")
                                .font(.system(size: 24))
                                .foregroundColor(starIndex <= rating ? .yellow : .gray)
                        }
                    }
                }
            }
        }
    }
    
    private var reviewView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your Review")
                    .font(.headline)
                    .foregroundColor(.black)
                Spacer()
                if isReviewFieldFocused {
                    Button("Submit") {
                        isReviewFieldFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        Task {
                            await submitReview()
                        }
                    }
                    .font(.headline)
                    .foregroundColor(.blue)
                }
            }
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
            } else {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $review)
                        .focused($isReviewFieldFocused)
                        .scrollContentBackground(.hidden)
                        .padding(.leading, -4)
                        .onChange(of: review) { _ in saveReviewWithDelay() }
                    
                    if review.isEmpty {
                        Text("Tap to add a review...")
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .onTapGesture {
            isReviewFieldFocused = true
        }
        .frame(maxHeight: isReviewFieldFocused ? .infinity : 150)
    }
    
    private func loadReviewData() {
        // Reset state first to avoid displaying stale information from previously reused views
        review = ""
        rating = 0
        isLoading = true
        
        Task {
            let data = await reviewManager.loadReviewData(for: song)
            
            await MainActor.run {
                self.review = data.review
                self.rating = data.rating
                self.isLoading = false
            }
        }
    }
    
    private func saveReviewWithDelay() {
        // Cancel previous save task
        saveTask?.cancel()
        
        // Create new debounced save task
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
            if !Task.isCancelled {
                do {
                    try await reviewManager.updateReview(for: song, review: review)
                } catch {
                    // Error handled by ReviewManager
                }
            }
        }
    }
    
    // Submit immediately
    private func submitReview() async {
        do {
            try await reviewManager.updateReview(for: song, review: review)
        } catch {
            // Error handled in manager
        }
    }
    
    init(song: Song, profileViewModel: ProfileViewModel, index: Int, totalCount: Int, isEditing: Binding<Bool>) {
        self.song = song
        self.profileViewModel = profileViewModel
        self.index = index
        self.totalCount = totalCount
        self._isEditing = isEditing
    }
} 