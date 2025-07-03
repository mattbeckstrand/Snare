import SwiftUI

struct AlbumReviewsFeedView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    let startingAlbum: Album?
    @State private var scrollPosition: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var hasScrolledToTarget = false
    
    private var albums: [Album] {
        return profileViewModel.favoriteAlbums
    }
    
    private var startingIndex: Int {
        guard let startingAlbum = startingAlbum,
              let index = albums.firstIndex(where: { $0.id == startingAlbum.id }) else {
            return 0
        }
        return index
    }
    
    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                            AlbumReviewCard(
                                album: album,
                                profileViewModel: profileViewModel,
                                index: index,
                                totalCount: albums.count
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
                        guard let startingAlbum = startingAlbum else { return }
                        
                        if let targetIndex = albums.firstIndex(where: { album in
                            album.id == startingAlbum.id || 
                            (album.title == startingAlbum.title && album.artist == startingAlbum.artist)
                        }) {
                            proxy.scrollTo(targetIndex, anchor: UnitPoint.top)
                            scrollPosition = targetIndex
                            hasScrolledToTarget = true
                        } else if albums.count > 0 {
                            // Retry after longer delay
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                if let retryIndex = albums.firstIndex(where: { album in
                                    album.id == startingAlbum.id || 
                                    (album.title == startingAlbum.title && album.artist == startingAlbum.artist)
                                }) {
                                    proxy.scrollTo(retryIndex, anchor: UnitPoint.top)
                                    scrollPosition = retryIndex
                                    hasScrolledToTarget = true
                                }
                            }
                        }
                    }
                }
                .onChange(of: albums.count) { _ in
                    // Retry scroll when albums data loads
                    if !hasScrolledToTarget {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            guard let startingAlbum = startingAlbum else { return }
                            
                            if let targetIndex = albums.firstIndex(where: { album in
                                album.id == startingAlbum.id || 
                                (album.title == startingAlbum.title && album.artist == startingAlbum.artist)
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
                            
                            if verticalMovement < -threshold && scrollPosition < albums.count - 1 {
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
                
                // Trailing Done button to exit the review feed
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

struct AlbumReviewCard: View {
    let album: Album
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
                Color.white
                
                VStack(spacing: 24) {
                    Spacer()
                    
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
                    .frame(width: 280, height: 280)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.1), radius: 10)
                    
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
                    
                    // Rating
                    ratingView
                    
                    // Review
                    reviewView
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
            .onTapGesture {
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
                            saveReviewWithDelay()
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
} 