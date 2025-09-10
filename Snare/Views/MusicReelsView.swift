import SwiftUI
import AVFoundation
import Combine
import UIKit
import Kingfisher
import Kingfisher

struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: MusicReelsViewModel
    @StateObject private var artworkLoader = ArtworkLoader()
    @State private var currentIndex = 0
    
    // Stable identifier to prevent SwiftUI recreation
    private let viewId: String
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var slideOffset: CGFloat = 0
    @State private var isTransitioning = false
    @State private var scrollId: UUID? = nil
    @State private var viewportHeight: CGFloat = UIScreen.main.bounds.height
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedAlbumForDetail: Album? = nil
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
    @State private var reelHeight: CGFloat = UIScreen.main.bounds.height
    @State private var didCleanupOnDisappear: Bool = false
    @State private var lastDragCommitAt: CFTimeInterval = 0
    @State private var lastDragUpdateAt: CFTimeInterval = 0
    @State private var didInitialAppear: Bool = false
    @State private var appearCount: Int = 0
    @State private var disappearCount: Int = 0
    @State private var lastVisibilityUpdate: Date = Date.distantPast

    // Callbacks to delegate navigation to the root NavigationStack
    private let onOpenSong: ((Song) -> Void)?
    private let onOpenArtist: ((String) -> Void)?
    private let onOpenAlbum: ((Album) -> Void)?

    init(viewModel: MusicReelsViewModel, onOpenSong: ((Song) -> Void)? = nil, onOpenArtist: ((String) -> Void)? = nil, onOpenAlbum: ((Album) -> Void)? = nil) {
        self._viewModel = StateObject(wrappedValue: viewModel)
        self.viewId = "reels-\(ObjectIdentifier(viewModel))"
        self.onOpenSong = onOpenSong
        self.onOpenArtist = onOpenArtist
        self.onOpenAlbum = onOpenAlbum
    }
    
    // Safely derive the song to display. Prefer the actively playing song, otherwise clamp index.
    private var currentDisplaySong: Song? {
        if let playing = viewModel.currentPlayingSong { return playing }
        guard !viewModel.recommendations.isEmpty else { return nil }
        let safeIndex = max(0, min(currentIndex, viewModel.recommendations.count - 1))
        return viewModel.recommendations[safeIndex]
    }
    
    var body: some View {
        ZStack {
            backgroundView
            contentView
        }
        .contentShape(Rectangle())
        .navigationBarHidden(true)

        .onAppear {
            appearCount += 1
            print("[MusicReels] 🎬 View appeared with ID: \(viewId) (#\(appearCount)) pathCount=0")
            
            // Only reset critical flags that could prevent proper functioning
            didStartAutoplay = false
            didCleanupOnDisappear = false
            
            // One-time setup per activation to prevent repeated resets
            if !didInitialAppear {
                didInitialAppear = true
                viewModel.resetForNewPresentation()
                if viewModel.recommendations.isEmpty {
                    viewModel.loadRecommendations()
                }
            }

            // Always ensure autoplay when entering the Reels tab
            if let current = viewModel.currentPlayingSong {
                print("[Reels][Autoplay] Resuming paused song: \(current.title)")
                viewModel.resumePlayback()
                didStartAutoplay = true
            } else if !viewModel.recommendations.isEmpty {
                let startIndex = min(max(0, viewModel.currentIndex), max(0, viewModel.recommendations.count - 1))
                if viewModel.recommendations.indices.contains(startIndex) {
                    didStartAutoplay = true
                    let song = viewModel.recommendations[startIndex]
                    currentIndex = startIndex
                    print("[Reels][Autoplay] Starting song on appear: \(song.title) @ index=\(startIndex)")
                    viewModel.togglePlayback(for: song)
                    Task { await artworkLoader.loadArtwork(for: song) }
                }
            }
        }
        // Measure container height for smoother geometry-based animations
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { reelHeight = proxy.size.height }
            }
        )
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
            // Start playback once when data first arrives, restore last index if present
            if !didStartAutoplay {
                let startIndex = min(max(0, viewModel.currentIndex), max(0, newRecs.count - 1))
                if newRecs.indices.contains(startIndex) {
                    didStartAutoplay = true
                    let song = newRecs[startIndex]
                    currentIndex = startIndex
                    viewModel.togglePlayback(for: song)
                    Task { await artworkLoader.loadArtwork(for: song) }
                }
            }
        }
        .onDisappear {
            disappearCount += 1
            print("[MusicReels] 🚪 View disappearing with ID: \(viewId) (#\(disappearCount)) pathCount=0")
            // Pause when leaving Reels; do not fully cleanup so we can restore
            viewModel.pausePlayback()
            didStartAutoplay = false
            didInitialAppear = false
        }
    }
    
    // MARK: - Background View
    @ViewBuilder
    private var backgroundView: some View {
        AppColors.background.ignoresSafeArea()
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
        // iOS 17+ native paging with explicit viewport-sized pages
        GeometryReader { proxy in
            let pageHeight = proxy.size.height + proxy.safeAreaInsets.bottom
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.recommendations, id: \.id) { song in
                        ZStack {
                            Color.clear
                            reelPageView(for: song)
                        }
                        .frame(height: pageHeight)
                        .background(pageBackground(for: song))
                        .mask(Rectangle())
                        .clipped()
                        .id(song.id)
                        .background(
                            GeometryReader { gp in
                                Color.clear
                                    .preference(key: PageVisibilityPreferenceKey.self, value: computeVisibility(for: song.id, frame: gp.frame(in: .named("reelsScroll"))))
                            }
                        )
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.never)
            .scrollTargetBehavior(.paging)
            .contentMargins(.vertical, 0, for: .scrollContent)
            .scrollPosition(id: $scrollId)
            .ignoresSafeArea(edges: .bottom)
            .coordinateSpace(name: "reelsScroll")
        }
        .onPreferenceChange(PageVisibilityPreferenceKey.self) { dict in
            // Throttle visibility updates to prevent performance issues
            let now = Date()
            guard now.timeIntervalSince(lastVisibilityUpdate) > 0.1 else { return }
            lastVisibilityUpdate = now
            
            // Opportunistically prepare artwork for the two most visible pages
            let ids = dict.keys
            let indices = viewModel.recommendations.enumerated().compactMap { ids.contains($0.element.id) ? $0.offset : nil }
            #if DEBUG
            let top = dict.sorted { $0.value > $1.value }.prefix(2)
            let labels = top.map { entry in
                if let idx = viewModel.recommendations.firstIndex(where: { $0.id == entry.key }) {
                    let s = viewModel.recommendations[idx]
                    return "#\(idx) (\(s.title)) w=\(String(format: "%.2f", entry.value))"
                }
                return "? w=\(String(format: "%.2f", entry.value))"
            }.joined(separator: ", ")
            print("[Reels][Visibility] Top pages: \(labels)")
            #endif
            Task { await viewModel.prepareAssets(for: indices) }
        }
        .onChange(of: scrollId) { _, newId in
            guard let newId = newId, let idx = viewModel.recommendations.firstIndex(where: { $0.id == newId }) else { return }
            // Let native paging settle; avoid programmatically changing scrollId here
            let targetId = newId
            if viewModel.isSongPrepared(targetId) {
                applyPreparedSwap(targetIndex: idx)
            } else {
                // Proceed normally without forcing scroll; use existing loader and start playback
                isTransitioning = true
                currentIndex = idx
                let targetSong = viewModel.recommendations[idx]
                artworkLoader.image = nil
                artworkLoader.currentSongId = targetSong.id
                viewModel.onPageSettled(to: idx)
                let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                impactFeedback.impactOccurred()
                Task { await artworkLoader.loadArtwork(for: targetSong) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { isTransitioning = false }
            }
        }
        .onAppear {
            // Ensure scroll is positioned to current index when entering
            if viewModel.recommendations.indices.contains(viewModel.currentIndex) {
                scrollId = viewModel.recommendations[viewModel.currentIndex].id
            }
        }
    }
    
    // Removed top bar per spec (tabs serve as exit)
    
    // MARK: - Song Content View
    private var songContentView: some View {
        Group {
            if let currentSong = currentDisplaySong {
                reelPageView(for: currentSong)
            }
        }
    }

    private func reelPageView(for song: Song) -> some View {
        ZStack {
            // Foreground content only; background supplied by pageBackground()
            VStack(spacing: 18) {
                albumArtworkView(for: song)
                    .padding(.top, 6)
                songInfoView(for: song)
                previewProgressView(for: song)
                songRatingView(for: song)
                addToLibraryView(for: song)
                    .padding(.top, 2)
            }
            .offset(y: slideOffset)
        }
        .onAppear {
            #if DEBUG
            if let idx = viewModel.recommendations.firstIndex(where: { $0.id == song.id }) {
                print("[Reels][Page] appear idx=\(idx) title=\(song.title)")
            }
            #endif
        }
    }

    // Per-page background that stays confined to the page bounds
    private func pageBackground(for song: Song) -> some View {
        Group {
            if let img = viewModel.preparedArtwork[song.id] {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: isTransitioning ? 10 : 30)
                    .opacity(0.35)
                    .allowsHitTesting(false)
                    .onAppear {
                        #if DEBUG
                        if let idx = viewModel.recommendations.firstIndex(where: { $0.id == song.id }) {
                            print("[Reels][BG] using prepared artwork for idx=\(idx) title=\(song.title)")
                        }
                        #endif
                    }
            } else if let url = (song.artworkURL ?? URL(string: song.albumArtUrl)) {
                KFImage(url)
                    .cacheOriginalImage()
                    .onSuccess { _ in
                        #if DEBUG
                        if let idx = viewModel.recommendations.firstIndex(where: { $0.id == song.id }) {
                            print("[Reels][BG] KFImage success idx=\(idx) title=\(song.title)")
                        }
                        #endif
                    }
                    .onFailure { _ in
                        #if DEBUG
                        if let idx = viewModel.recommendations.firstIndex(where: { $0.id == song.id }) {
                            print("[Reels][BG] KFImage failure idx=\(idx) title=\(song.title)")
                        }
                        #endif
                    }
                    .resizable()
                    .scaledToFill()
                    .blur(radius: isTransitioning ? 10 : 30)
                    .opacity(0.35)
                    .allowsHitTesting(false)
            } else {
                LinearGradient(
                    gradient: Gradient(colors: [Color.black.opacity(0.65), Color.black.opacity(0.4), Color.black.opacity(0.65)]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
                .onAppear {
                    #if DEBUG
                    if let idx = viewModel.recommendations.firstIndex(where: { $0.id == song.id }) {
                        print("[Reels][BG] fallback gradient idx=\(idx) title=\(song.title)")
                    }
                    #endif
                }
            }
        }
    }

    // Compute visibility weight for a page and return as a single-entry map
    private func computeVisibility(for id: UUID, frame: CGRect) -> [UUID: CGFloat] {
        let pageCenter = frame.midY
        let viewportCenter = viewportHeight / 2
        let distance = abs(pageCenter - viewportCenter)
        let weight = max(0, 1 - distance / max(viewportHeight, 1))
        return [id: weight]
    }

    // Apply prepared artwork/audio atomically with light crossfade
    private func applyPreparedSwap(targetIndex: Int) {
        isTransitioning = true
        currentIndex = targetIndex
        let targetSong = viewModel.recommendations[targetIndex]
        // Set background image immediately from prepared map if available
        if let prepared = viewModel.preparedArtwork[targetSong.id] {
            // animate a light crossfade by toggling a transaction without changing layout
            withAnimation(.easeInOut(duration: 0.16)) {
                artworkLoader.image = prepared
                artworkLoader.currentSongId = targetSong.id
            }
        } else {
            artworkLoader.image = nil
            artworkLoader.currentSongId = targetSong.id
        }
        // Start playback using prepared audio if available
        viewModel.playPrepared(songId: targetSong.id)
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        // Ensure neighbors remain prepared
        Task { await viewModel.prepareAssets(for: [targetIndex - 1, targetIndex, targetIndex + 1].filter { viewModel.recommendations.indices.contains($0) }) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { isTransitioning = false }
    }
    
    // MARK: - Album Artwork View
    @ViewBuilder
    private func albumArtworkView(for song: Song) -> some View {
        MusicArtworkView(song: song)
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
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("REELS_DISABLE_NAV") {
                    print("[Reels][Nav] disabled via arg - song detail push suppressed")
                    return
                }
                #endif
                print("[Reels][Nav] pushing song title=\(song.title)")
                onOpenSong?(song)
            }) {
                Text(song.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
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
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("REELS_DISABLE_NAV") {
                    print("[Reels][Nav] disabled via arg - artist detail push suppressed")
                    return
                }
                #endif
                print("[Reels][Nav] pushing artist artist=\(song.artist)")
                onOpenArtist?(song.artist)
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
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("REELS_DISABLE_NAV") {
                        print("[Reels][Nav] disabled via arg - album detail push suppressed")
                        return
                    }
                    #endif
                    print("[Reels][Nav] pushing album album=\(song.album)")
                    onOpenAlbum?(album)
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
    }
    
    // MARK: - Drag Gesture (disabled for paging)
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
    
    // Paging manages transitions; custom drag end removed
}

// PreferenceKey to aggregate per-page visibility weights
private struct PageVisibilityPreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}
