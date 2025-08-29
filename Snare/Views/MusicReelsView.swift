import SwiftUI
import AVFoundation
import Combine
import UIKit

struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = MusicReelsViewModel()
    @StateObject private var artworkLoader = ArtworkLoader()
    @State private var currentIndex = 0
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var slideOffset: CGFloat = 0
    @State private var isTransitioning = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var navigationPath = NavigationPath()
    @State private var preservedReelIndex: Int = 0
    @State private var preservedSongId: UUID? = nil
    // Stable keys for restoration if UUIDs change across fetches
    @State private var preservedSpotifyId: String? = nil
    @State private var preservedAppleMusicId: String? = nil
    @State private var preservedISRC: String? = nil
    @State private var preservedTitle: String? = nil
    @State private var preservedArtist: String? = nil
    @State private var preservedAlbum: String? = nil
    @State private var isRestoringReel: Bool = false
    @State private var didStartAutoplay: Bool = false
    
    // Safely derive the song to display. Prefer the actively playing song, otherwise clamp index.
    private var currentDisplaySong: Song? {
        if let playing = viewModel.currentPlayingSong { return playing }
        guard !viewModel.recommendations.isEmpty else { return nil }
        let safeIndex = max(0, min(currentIndex, viewModel.recommendations.count - 1))
        return viewModel.recommendations[safeIndex]
    }
    
    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                backgroundView
                contentView
            }
            .highPriorityGesture(dragGesture)
            .navigationBarHidden(true)
            .statusBarHidden(true)
            .onAppear {
                didStartAutoplay = false
                viewModel.loadRecommendations()
            }
            .onChange(of: viewModel.recommendations) { _, newRecs in
                if isRestoringReel {
                    // Try to restore immediately when recommendations change
                    if let idx = findRestoredIndex(in: newRecs) {
                        currentIndex = idx
                    }
                    isRestoringReel = false
                    return
                }
                // Clamp currentIndex to new bounds to avoid out-of-range access
                if !newRecs.isEmpty && currentIndex >= newRecs.count {
                    currentIndex = max(0, newRecs.count - 1)
                }
                // Start playback exactly once when data first arrives
                if !didStartAutoplay, let first = newRecs.first {
                    didStartAutoplay = true
                    viewModel.togglePlayback(for: first)
                    Task { await artworkLoader.loadArtwork(for: first) }
                }
            }
            .onDisappear {
                print("[MusicReels] View disappearing, starting cleanup...")
                // Ensure cleanup happens even if there's an error
                Task { @MainActor in
                    viewModel.cleanup()
                }
                didStartAutoplay = false
            }
            .onChange(of: navigationPath.count) { _, newCount in
                // When navigating back to root, restore exact reel by best-match keys
                if newCount == 0 {
                    isRestoringReel = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        if let idx = findRestoredIndex(in: viewModel.recommendations) {
                            currentIndex = idx
                        } else {
                            currentIndex = preservedReelIndex
                        }
                        slideOffset = 0
                        isTransitioning = false
                    }
                }
            }
            .navigationDestination(for: Song.self) { song in
                NewSongDetailView(song: song)
            }
            .navigationDestination(for: String.self) { artistName in
                ArtistDetailView(artistName: artistName)
            }
            .navigationDestination(for: Album.self) { album in
                AlbumDetailView(album: album)
            }
        }
    }
    
    // MARK: - Background View
    @ViewBuilder
    private var backgroundView: some View {
        Color.black.ignoresSafeArea()
        
        if let bgSong = currentDisplaySong {
            if let bgImage = artworkLoader.image {
                Image(uiImage: bgImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .blur(radius: 30)
                    .opacity(0.35)
                    .ignoresSafeArea()
            } else if !bgSong.albumArtUrl.isEmpty, let bgUrl = URL(string: bgSong.albumArtUrl) {
                AsyncImage(url: bgUrl) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .blur(radius: 30)
                        .opacity(0.35)
                        .ignoresSafeArea()
                } placeholder: {
                    Color.black.opacity(0.6).ignoresSafeArea()
                }
            }
            
            LinearGradient(
                gradient: Gradient(colors: [Color.black.opacity(0.65), Color.black.opacity(0.4), Color.black.opacity(0.65)]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }
    
    // MARK: - Content View
    @ViewBuilder
    private var contentView: some View {
        if viewModel.isLoading {
            loadingView
        } else if viewModel.recommendations.isEmpty {
            emptyStateView
        } else {
            mainContentView
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
            Text("Loading recommendations...")
                .foregroundColor(.white)
                .font(.headline)
                .padding(.top)
        }
    }
    
    // MARK: - Empty State View
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note.list")
                .font(.system(size: 60))
                .foregroundColor(.gray)
            Text("No recommendations available")
                .font(.title2)
                .foregroundColor(.white)
            Text("Connect your music platform to get personalized recommendations")
                .font(.body)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }
    
    // MARK: - Main Content View
    private var mainContentView: some View {
        VStack(spacing: 0) {
            topBar
            Spacer().frame(height: 12)
            songContentView
            Spacer()
        }
        .onChange(of: currentIndex) { _, newIndex in
            viewModel.onSongChanged(to: newIndex)
            if !viewModel.recommendations.isEmpty {
                if let song = currentDisplaySong { Task { await artworkLoader.loadArtwork(for: song) } }
            }
        }
    }
    
    // MARK: - Top Bar
    private var topBar: some View {
        HStack {
            Button(action: { 
                print("[MusicReels] Dismiss button tapped")
                viewModel.cleanup()
                dismiss() 
            }) {
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.2))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .padding(.leading, 20)
            .padding(.top, 50)
            
            Spacer()
            
            // Invisible spacer for balance
            Circle()
                .fill(Color.clear)
                .frame(width: 44, height: 44)
                .padding(.trailing, 20)
                .padding(.top, 50)
        }
    }
    
    // MARK: - Song Content View
    private var songContentView: some View {
        Group {
            if let currentSong = currentDisplaySong {
                
                VStack(spacing: 18) {
                    // Move artwork and controls upward a bit to reduce bottom congestion
                    albumArtworkView(for: currentSong)
                        .padding(.top, 6)
                    songInfoView(for: currentSong)
                    previewProgressView(for: currentSong)
                    // New: Thumbs up/down rating system (no box border)
                    songRatingView(for: currentSong)
                    addToLibraryView(for: currentSong)
                        .padding(.top, 2)
                }
                .offset(y: slideOffset)
            }
        }
    }
    
    // MARK: - Album Artwork View
    @ViewBuilder
    private func albumArtworkView(for song: Song) -> some View {
        Group {
            if let img = artworkLoader.image {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if !song.albumArtUrl.isEmpty, let url = URL(string: song.albumArtUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    placeholderAlbumArt
                }
            } else {
                placeholderAlbumArt
            }
        }
        .frame(width: 280, height: 280)
        .clipped()
        .cornerRadius(20)
        .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 10)
        .scaleEffect(isDragging ? 1.05 : 1.0)
        .offset(y: isDragging ? dragOffset.height * 0.3 : 0)
        .transaction { t in t.disablesAnimations = true }
        .overlay(playIndicatorOverlay(for: song))
        .onTapGesture { handleAlbumArtTap(for: song) }
    }
    
    // MARK: - Play Indicator Overlay
    @ViewBuilder
    private func playIndicatorOverlay(for song: Song) -> some View {
        ZStack {
            if viewModel.currentPlayingSong?.id == song.id && !viewModel.isPlaying {
                Image(systemName: "play.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.85))
            }
        }
        .allowsHitTesting(false)
        .opacity(viewModel.currentPlayingSong?.id == song.id && !viewModel.isPlaying ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isPlaying)
    }
    
    // MARK: - Placeholder Album Art
    private var placeholderAlbumArt: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(LinearGradient(
                gradient: Gradient(colors: [Color.purple.opacity(0.6), Color.blue.opacity(0.6)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
            .frame(width: 280, height: 280)
            .overlay(
                Image(systemName: "music.note")
                    .font(.system(size: 80))
                    .foregroundColor(.white.opacity(0.7))
            )
            .scaleEffect(isDragging ? 1.05 : 1.0)
            .offset(y: isDragging ? dragOffset.height * 0.3 : 0)
            .transaction { t in t.disablesAnimations = true }
    }
    
    // MARK: - Song Info View
    private func songInfoView(for song: Song) -> some View {
        VStack(spacing: 8) {
            // Song title - tap to go to song detail
            Button(action: {
                // Preserve current reel index and stable identifiers before navigating
                preservedReelIndex = currentIndex
                preservedSongId = song.id
                preservedSpotifyId = song.spotifyId
                preservedAppleMusicId = song.appleMusicId
                preservedISRC = song.isrc
                preservedTitle = song.title
                preservedArtist = song.artist
                preservedAlbum = song.album
                navigationPath.append(song)
            }) {
                Text(song.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: 340)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Artist name - tap to go to artist detail
            Button(action: {
                // Preserve current reel index and stable identifiers
                preservedReelIndex = currentIndex
                preservedSongId = song.id
                preservedSpotifyId = song.spotifyId
                preservedAppleMusicId = song.appleMusicId
                preservedISRC = song.isrc
                preservedTitle = song.title
                preservedArtist = song.artist
                preservedAlbum = song.album
                navigationPath.append(song.artist)
            }) {
                Text(song.artist)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.85)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: 340)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Album name - tap to go to album detail
            if !song.album.isEmpty {
                Button(action: {
                    // Preserve current reel index and stable identifiers
                    preservedReelIndex = currentIndex
                    preservedSongId = song.id
                    preservedSpotifyId = song.spotifyId
                    preservedAppleMusicId = song.appleMusicId
                    preservedISRC = song.isrc
                    preservedTitle = song.title
                    preservedArtist = song.artist
                    preservedAlbum = song.album
                    let album = Album(
                        id: UUID(),
                        title: song.album,
                        artist: song.artist,
                        artworkUrl: song.albumArtUrl,
                        releaseDate: song.releaseDate,
                        totalTracks: nil,
                        genres: nil,
                        createdAt: Date(),
                        appleMusicId: nil,
                        spotifyId: nil,
                        previewUrl: nil,
                        externalUrls: nil
                    )
                    navigationPath.append(album)
                }) {
                    Text(song.album)
                        .font(.system(size: 16, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: 340)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .offset(y: isDragging ? dragOffset.height * 0.2 : 0)
        .animation(.easeOut(duration: 0.1), value: isDragging)
    }
    
    // MARK: - Preview Progress View
    private func previewProgressView(for song: Song) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(max(0, viewModel.previewTimeRemaining))s")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Text("\(max(0, Int(viewModel.previewProgress * 30)))s")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
            }
            .frame(width: 200)
            
            // Progress bar background
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.white.opacity(0.3))
                .frame(width: 200, height: 4)
                .overlay(
                    // Animated progress bar
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white)
                        .frame(width: 200, height: 4)
                        .scaleEffect(x: max(0.0, min(1.0, viewModel.previewProgress)), y: 1.0, anchor: .leading)
                        .animation(.linear(duration: 0.1), value: viewModel.previewProgress)
                )
        }
        .opacity(viewModel.currentPlayingSong?.id == song.id && viewModel.isPlaying && viewModel.previewProgress > 0.0 ? 1.0 : 0.0)
        .padding(.top, 6)
        .frame(height: 40) // Reserve space so pause/play does not shift layout
        .contentShape(Rectangle())
        .gesture(isDragging ? nil : DragGesture(minimumDistance: 0))
    }
    
    // MARK: - Add to Library View
    private func addToLibraryView(for song: Song) -> some View {
        Button(action: {
            guard !viewModel.isAdding(song) && !viewModel.isAdded(song) else { return }
            Task { await viewModel.addToLibrary(song) }
        }) {
            HStack(spacing: 10) {
                if viewModel.isAdded(song) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 18, weight: .semibold))
                    Text("Added")
                        .foregroundColor(.green)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                } else if viewModel.isAdding(song) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Adding…")
                        .foregroundColor(.white.opacity(0.9))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                } else {
                    Image(systemName: "plus")
                        .foregroundColor(.black)
                        .font(.system(size: 16, weight: .bold))
                    Text("Add to Library")
                        .foregroundColor(.black)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                Group {
                    if viewModel.isAdded(song) {
                        Capsule().fill(Color.green.opacity(0.15))
                    } else if viewModel.isAdding(song) {
                        Capsule().fill(Color.white.opacity(0.12))
                    } else {
                        // High-contrast pill for visual appeal against dark bg
                        Capsule().fill(Color.white)
                    }
                }
            )
            .overlay(
                Group {
                    if viewModel.isAdded(song) {
                        Capsule().stroke(Color.green.opacity(0.4), lineWidth: 1)
                    } else if viewModel.isAdding(song) {
                        Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1)
                    }
                }
            )
            .shadow(color: Color.black.opacity(0.25), radius: 10, x: 0, y: 6)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(viewModel.isAdding(song) || viewModel.isAdded(song))
        .animation(.easeInOut(duration: 0.2), value: viewModel.isAdded(song))
        .animation(.easeInOut(duration: 0.2), value: viewModel.isAdding(song))
    }
    
    // MARK: - Song Rating View (NEW)
    private func songRatingView(for song: Song) -> some View {
        HStack(spacing: 28) {
            // Thumbs Down Button
            Button(action: {
                Task {
                    await viewModel.rateSong(song, rating: .thumbsDown)
                }
            }) {
                VStack(spacing: 4) {
                    Image(systemName: viewModel.getRating(for: song) == .thumbsDown ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(viewModel.getRating(for: song) == .thumbsDown ? .red : .white.opacity(0.7))
                    
                    Text("Not for me")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
            .buttonStyle(PlainButtonStyle())
            .scaleEffect(viewModel.getRating(for: song) == .thumbsDown ? 1.1 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: viewModel.getRating(for: song))
            
            // Thumbs Up Button
            Button(action: {
                Task {
                    await viewModel.rateSong(song, rating: .thumbsUp)
                }
            }) {
                VStack(spacing: 4) {
                    Image(systemName: viewModel.getRating(for: song) == .thumbsUp ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(viewModel.getRating(for: song) == .thumbsUp ? .green : .white.opacity(0.7))
                    
                    Text("Love it!")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
            .buttonStyle(PlainButtonStyle())
            .scaleEffect(viewModel.getRating(for: song) == .thumbsUp ? 1.1 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: viewModel.getRating(for: song))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .gesture(isDragging ? nil : DragGesture(minimumDistance: 0))
    }
    
    // MARK: - Drag Gesture
    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                if !isTransitioning {
                    if !isDragging {
                        isDragging = true
                    }
                    dragOffset = value.translation
                }
            }
            .onEnded { value in
                handleDragEnd(value)
            }
    }
    
    // MARK: - Helper Methods
    private func handleAlbumArtTap(for song: Song) {
        if viewModel.currentPlayingSong?.id == song.id {
            viewModel.isPlaying ? viewModel.pausePlayback() : viewModel.resumePlayback()
        } else {
            viewModel.togglePlayback(for: song)
        }
    }
    
    private func findRestoredIndex(in recs: [Song]) -> Int? {
        if let songId = preservedSongId, let idx = recs.firstIndex(where: { $0.id == songId }) { return idx }
        if let sid = preservedSpotifyId, let idx = recs.firstIndex(where: { $0.spotifyId == sid }) { return idx }
        if let aid = preservedAppleMusicId, let idx = recs.firstIndex(where: { $0.appleMusicId == aid }) { return idx }
        if let isrc = preservedISRC, let idx = recs.firstIndex(where: { $0.isrc == isrc }) { return idx }
        if let t = preservedTitle, let a = preservedArtist, let al = preservedAlbum {
            if let idx = recs.firstIndex(where: { $0.title == t && $0.artist == a && $0.album == al }) { return idx }
        }
        if let t = preservedTitle, let a = preservedArtist {
            if let idx = recs.firstIndex(where: { $0.title == t && $0.artist == a }) { return idx }
        }
        return nil
    }
    
    private func handleDragEnd(_ value: DragGesture.Value) {
        if !isTransitioning {
            isDragging = false
            let verticalThreshold: CGFloat = 80
            let horizontalThreshold: CGFloat = 120
            
            // Check for horizontal swipe first (exit app)
            if abs(value.translation.width) > horizontalThreshold {
                if value.translation.width > 0 {
                    // Swipe right - dismiss and return to HomeView
                    let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
                    impactFeedback.impactOccurred()
                    
                    // Cleanup before dismissing to prevent crashes
                    viewModel.cleanup()
                    dismiss()
                }
            }
            // Check for vertical swipes
            else if abs(value.translation.height) > verticalThreshold {
                if value.translation.height < 0 && currentIndex < viewModel.recommendations.count - 1 {
                    // Swipe up - next song
                    print("🔄 Swipe UP detected - transitioning to next song")
                    let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                    impactFeedback.impactOccurred()
                    isTransitioning = true
                    
                    // Slide current content up and out of view
                    print("📱 Sliding current content UP and out of view")
                    withAnimation(.easeInOut(duration: 0.3)) {
                        slideOffset = -UIScreen.main.bounds.height
                    }
                    
                    // Change to next song after animation
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        print("🔄 Changing to next song, index: \(currentIndex) -> \(currentIndex + 1)")
                        currentIndex += 1
                        
                        // Immediately set new content to start from BOTTOM (no animation)
                        print("⬇️ Setting new content to start from BOTTOM (slideOffset = \(UIScreen.main.bounds.height))")
                        withAnimation(nil) {
                            slideOffset = UIScreen.main.bounds.height
                        }
                        
                        // Force layout update before animation
                        DispatchQueue.main.async {
                            // Slide new content down from top to center
                            print("⬆️ Animating new content from bottom to center")
                            withAnimation(.easeOut(duration: 0.28)) {
                                slideOffset = 0
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                isTransitioning = false
                            }
                        }
                    }
                } else if value.translation.height > 0 && currentIndex > 0 {
                    // Swipe down - previous song
                    print("🔄 Swipe DOWN detected - transitioning to previous song")
                    let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                    impactFeedback.impactOccurred()
                    isTransitioning = true
                    
                    // Slide current content down and out of view
                    print("📱 Sliding current content DOWN and out of view")
                    withAnimation(.easeInOut(duration: 0.3)) {
                        slideOffset = UIScreen.main.bounds.height
                    }
                    
                    // Change to previous song after animation
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        print("🔄 Changing to previous song, index: \(currentIndex) -> \(currentIndex - 1)")
                        currentIndex -= 1
                        
                        // Immediately set new content to start from TOP (no animation)
                        print("⬆️ Setting new content to start from TOP (slideOffset = \(-UIScreen.main.bounds.height))")
                        withAnimation(nil) {
                            slideOffset = -UIScreen.main.bounds.height
                        }
                        
                        // Force layout update before animation
                        DispatchQueue.main.async {
                            // Slide new content up from bottom to center
                            print("⬇️ Animating new content from top to center")
                            withAnimation(.easeOut(duration: 0.28)) {
                                slideOffset = 0
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                isTransitioning = false
                            }
                        }
                    }
                } else if value.translation.height > 0 && currentIndex == 0 {
                    // Swipe down from first song - dismiss
                    let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
                    impactFeedback.impactOccurred()
                    
                    withAnimation(.easeInOut(duration: 0.3)) {
                        viewModel.cleanup()
                        dismiss()
                    }
                }
            }
            dragOffset = .zero
        }
    }
}
