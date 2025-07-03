import SwiftUI

struct SongReviewsFeedView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    let startingSong: Song?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    @State private var isEditingReview = false
    @State private var selection: Int = 0
    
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
            VerticalPager(selection: $selection,
                          pages: songs.enumerated().map { idx, song in
                              SongReviewCard(
                                  song: song,
                                  profileViewModel: profileViewModel,
                                  index: idx,
                                  totalCount: songs.count,
                                  isEditing: $isEditingReview
                              )
                          })
                .onAppear { selection = startingIndex }
        }
        .navigationBarHidden(true)
        .preferredColorScheme(.light)
        .overlay(alignment: .topLeading) {
            if !isEditingReview {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.primary)
                        .frame(width: 32, height: 32)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .padding(.leading, 8)
                .padding(.top, 32)
            }
        }
    }
    
    // MARK: - Toolbar Pieces
    private var leadingToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button("Close") { dismiss() }
                .foregroundColor(.black)
        }
    }

    private var trailingToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button("Done") { dismiss() }
                .font(.headline)
                .foregroundColor(.blue)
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
        VStack(spacing: 24) {
            if !isReviewFieldFocused {
                MusicArtworkView(song: song)
                    .frame(width: 300, height: 300)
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
        .padding(.top, isReviewFieldFocused ? 16 : 48)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if !isReviewFieldFocused {
                VStack(spacing: 24) {
                    Button(action: { /* TODO: like / unlike */ }) {
                        Image(systemName: "heart")
                            .font(.system(size: 24))
                            .foregroundColor(.primary)
                    }
                    Button(action: { /* TODO: comment */ }) {
                        Image(systemName: "bubble.right")
                            .font(.system(size: 22))
                            .foregroundColor(.primary)
                    }
                    Button(action: { /* TODO: share */ }) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.primary)
                    }
                }
                .padding(.trailing, 24)
                .padding(.bottom, 80)
            }
        }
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
                Text("My Review")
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