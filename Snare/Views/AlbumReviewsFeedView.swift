import SwiftUI

struct AlbumReviewsFeedView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    let startingAlbum: Album?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    @State private var selection: Int = 0
    @State private var isEditingReview = false
    
    private var albums: [Album] {
        return profileViewModel.favoriteAlbums
    }
    
    var body: some View {
        NavigationView {
            VerticalPager(selection: $selection,
                          pages: albums.enumerated().map { idx, album in
                              AlbumReviewCard(
                                  album: album,
                                  profileViewModel: profileViewModel,
                                  index: idx,
                                  totalCount: albums.count,
                                  isEditing: $isEditingReview
                              )
                          })
                .onAppear {
                    if let startingAlbum = startingAlbum,
                       let idx = albums.firstIndex(where: { $0.id == startingAlbum.id }) {
                        selection = idx
                    }
                }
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
}

struct AlbumReviewCard: View {
    let album: Album
    @ObservedObject var profileViewModel: ProfileViewModel
    let index: Int
    let totalCount: Int
    @Binding var isEditing: Bool
    
    @StateObject private var reviewManager = ReviewManager.shared
    @State private var review: String = ""
    @State private var rating: Int = 0
    @State private var isLoading = true
    @State private var saveTask: Task<Void, Never>? = nil
    @FocusState private var isReviewFieldFocused: Bool
    
    var body: some View {
        VStack(spacing: 24) {
            if !isReviewFieldFocused {
                // Album artwork
                CachedAsyncImage(urlString: album.artworkUrl) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.gray.opacity(0.1))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                        )
                }
                .frame(width: 300, height: 300)
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.1), radius: 10)
                .transition(.opacity)

                // Album info
                VStack(spacing: 8) {
                    Text(album.title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.black)
                        .multilineTextAlignment(.center)
                    Text(album.artist)
                        .font(.headline)
                        .foregroundColor(.gray)
                }
                .transition(.opacity)

                // Rating
                ratingView
                    .transition(.opacity)
            }
            reviewView
            Spacer(minLength: 20)
        }
        .background(Color.white)
        .animation(.easeInOut(duration: 0.35), value: isReviewFieldFocused)
        .padding(.horizontal, 24)
        .padding(.top, isReviewFieldFocused ? 16 : 48)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if !isReviewFieldFocused {
                VStack(spacing: 24) {
                    Button(action: { /* like */ }) {
                        Image(systemName: "heart")
                            .font(.system(size: 24))
                            .foregroundColor(.primary)
                    }
                    Button(action: { /* comment */ }) {
                        Image(systemName: "bubble.right")
                            .font(.system(size: 22))
                            .foregroundColor(.primary)
                    }
                    Button(action: { /* share */ }) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.primary)
                    }
                }
                .padding(.trailing, 24)
                .padding(.bottom, 80)
            }
        }
        .onTapGesture {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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
                                    try await reviewManager.updateRating(for: album, rating: starIndex)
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
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        Task { await submitReview() }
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
                    if review.isEmpty {
                        Text("Tap to add a review...")
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 8)
                    }
                    
                    TextEditor(text: $review)
                        .focused($isReviewFieldFocused)
                        .scrollContentBackground(.hidden)
                        .padding(.leading, -4)
                        .background(Color.clear)
                        .onChange(of: review) { _ in saveReviewWithDelay() }
                }
            }
        }
        .onTapGesture { isReviewFieldFocused = true }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(maxHeight: isReviewFieldFocused ? .infinity : 150)
    }
    
    private func loadReviewData() {
        Task {
            let data = await reviewManager.loadReviewData(for: album)
            
            await MainActor.run {
                self.review = data.review
                self.rating = data.rating
                self.isLoading = false
            }
        }
    }
    
    private func saveReviewWithDelay() {
        saveTask?.cancel()
        
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
            if !Task.isCancelled {
                do {
                    try await reviewManager.updateReview(for: album, review: review)
                } catch {
                    // Error handled by ReviewManager
                }
            }
        }
    }
    
    private func submitReview() async {
        do {
            try await reviewManager.updateReview(for: album, review: review)
        } catch {
            // Error handled in ReviewManager
        }
    }
} 