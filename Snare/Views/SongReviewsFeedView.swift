import SwiftUI

struct SongReviewsFeedView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    let startingSong: Song?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    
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
                if #available(iOS 17.0, *) {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                                SongReviewCard(
                                    song: song,
                                    profileViewModel: profileViewModel,
                                    index: index,
                                    totalCount: songs.count
                                )
                                .containerRelativeFrame(.vertical)
                                .id(index)
                                .onAppear {
                                    scrollPosition = index
                                }
                            }
                        }
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollIndicators(.hidden)
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    TabView(selection: $scrollPosition) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            SongReviewCard(
                                song: song,
                                profileViewModel: profileViewModel,
                                index: index,
                                totalCount: songs.count
                            )
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    guard let startingSong = startingSong,
                          let targetIndex = songs.firstIndex(where: { $0.id == startingSong.id }) else {
                        return
                    }
                    
                    if #available(iOS 17, *) {
                        // iOS 17 uses ScrollViewReader's proxy
                        // proxy.scrollTo(targetIndex, anchor: .top) // This might not be needed if selection drives it
                    } else {
                        // iOS < 17 uses the selection state of the TabView
                        scrollPosition = targetIndex
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.black)
                }

                // NEW: add a trailing Done button so users can exit the view easily
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.headline)
                    .foregroundColor(.blue)
                }

                // Single Done button for keyboard
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .font(.headline)
                    .foregroundColor(.blue)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(.white, for: .navigationBar)
        }
        .preferredColorScheme(.light)
    }
    

}

struct SongReviewCard: View {
    let song: Song
    @ObservedObject var profileViewModel: ProfileViewModel
    let index: Int
    let totalCount: Int
    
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
            Text("Your Review")
                .font(.headline)
                .foregroundColor(.black)
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
            } else {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $review)
                        .focused($isReviewFieldFocused)
                        .scrollContentBackground(.hidden)
                        .padding(.leading, -4)
                        .onChange(of: review) { newValue in
                            // Auto-save after 1 second of no typing
                            saveReviewWithDelay()
                        }
                    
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
} 