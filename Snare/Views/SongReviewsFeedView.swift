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
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            SongReviewCard(
                                song: song,
                                profileViewModel: profileViewModel,
                                index: index,
                                totalCount: songs.count
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: UIScreen.main.bounds.height - 100)
                            .id(index)
                            .onAppear {
                                scrollPosition = index
                            }
                        }
                        
                        // Add extra space at bottom for keyboard
                        Color.clear
                            .frame(height: 300)
                    }
                }
                .onAppear {
                    // Initial scroll attempt
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        guard let startingSong = startingSong else { return }
                        
                        if let targetIndex = songs.firstIndex(where: { song in
                            song.id == startingSong.id || 
                            (song.title == startingSong.title && song.artist == startingSong.artist)
                        }) {
                            proxy.scrollTo(targetIndex, anchor: UnitPoint.top)
                            scrollPosition = targetIndex
                            hasScrolledToTarget = true
                        } else if songs.count > 0 {
                            // Retry after longer delay
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                if let retryIndex = songs.firstIndex(where: { song in
                                    song.id == startingSong.id || 
                                    (song.title == startingSong.title && song.artist == startingSong.artist)
                                }) {
                                    proxy.scrollTo(retryIndex, anchor: UnitPoint.top)
                                    scrollPosition = retryIndex
                                    hasScrolledToTarget = true
                                }
                            }
                        }
                    }
                }
                .onChange(of: songs.count) { _ in
                    // Retry scroll when songs data loads
                    if !hasScrolledToTarget {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            guard let startingSong = startingSong else { return }
                            
                            if let targetIndex = songs.firstIndex(where: { song in
                                song.id == startingSong.id || 
                                (song.title == startingSong.title && song.artist == startingSong.artist)
                            }) {
                                proxy.scrollTo(targetIndex, anchor: UnitPoint.top)
                                scrollPosition = targetIndex
                                hasScrolledToTarget = true
                            }
                        }
                    }
                }
                .gesture(
                    DragGesture()
                        .onEnded { value in
                            let threshold: CGFloat = 50
                            let verticalMovement = value.translation.height
                            
                            if verticalMovement < -threshold && scrollPosition < songs.count - 1 {
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    proxy.scrollTo(scrollPosition + 1, anchor: .top)
                                }
                            } else if verticalMovement > threshold && scrollPosition > 0 {
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    proxy.scrollTo(scrollPosition - 1, anchor: .top)
                                }
                            }
                        }
                )
                .ignoresSafeArea(.all, edges: .bottom)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.black)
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
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white // White background
                
                VStack(spacing: 24) {
                    Spacer()
                    
                    // Album artwork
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
                    
                    // Song info
                    VStack(spacing: 8) {
                        Text(song.title)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                        Text(song.artist)
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text(song.album)
                            .font(.subheadline)
                            .foregroundColor(.gray.opacity(0.8))
                    }
                    
                    // Rating
                    ratingView
                    
                    // Review
                    reviewView
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
            .onTapGesture {
                // Dismiss keyboard when tapping outside text editor
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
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
                    if review.isEmpty {
                        Text("Tap to add a review...")
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 8)
                    }
                    
                    TextEditor(text: $review)
                        .frame(minHeight: 80, maxHeight: 120)
                        .background(Color.clear)
                        .onChange(of: review) { newValue in
                            // Auto-save after 1 second of no typing
                            saveReviewWithDelay()
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func loadReviewData() {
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