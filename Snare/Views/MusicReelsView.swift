import SwiftUI
import AVFoundation
import Combine
import UIKit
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
    // Track per-page visibility so we can hide UI during transitions
    @State private var pageVisibilityWeights: [UUID: CGFloat] = [:]
    // One-time guard per recommendations change to avoid double positioning
    @State private var didPositionForCurrentRecs: Bool = false
    // Defer initial scroll target until after first layout/visibility
    @State private var pendingInitialTargetId: UUID? = nil
    // One-time correction gate after layout stabilizes
    @State private var didApplyInitialCorrection: Bool = false
    // Debounced settle for scrollId to avoid mid-gesture jumps
    @State private var scrollSettleWorkItem: DispatchWorkItem? = nil
    private let scrollSettleDelay: TimeInterval = 0.28
    // Distinguish programmatic scroll positioning from user-driven paging
    @State private var isSettingInitialScroll: Bool = false

    // Focused diagnostic logging helper
    private func log(_ event: String, _ details: String = "") {
        print("[Reels][JumpDiag] \(event)\(details.isEmpty ? "" : " - \(details)")")
    }
    // Consistent layout anchor for all pages (prevents first-page odd spacing on cold start)
    private let albumTopFraction: CGFloat = 0.12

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
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)

        .onAppear {
            appearCount += 1
            log("ViewAppear", "id=\(viewId) count=#\(appearCount)")
            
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
            // If we already have a paused current song, resume it on return.
            if let current = viewModel.currentPlayingSong, !viewModel.isPlaying {
                log("AutoplayResume", "song=\(current.title)")
                viewModel.resumePlayback()
                didStartAutoplay = true
            }
            // Otherwise do not auto start playback here; let scroll positioning + onPageSettled drive playback
        }
        // Measure container height for smoother geometry-based animations
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        reelHeight = proxy.size.height
                        viewportHeight = proxy.size.height
                    }
                    .onChange(of: proxy.size.height) { newHeight in
                        reelHeight = newHeight
                        viewportHeight = newHeight
                    }
            }
        )
        .onChange(of: viewModel.recommendations) { _, newRecs in
            // Only clear correction if current target is invalid
            let currentTargetStillValid = scrollId.flatMap { sid in newRecs.contains(where: { $0.id == sid }) } ?? false
            if !currentTargetStillValid {
                didPositionForCurrentRecs = false
                didApplyInitialCorrection = false
            }
            // Clamp current index to new bounds
            if !newRecs.isEmpty && currentIndex >= newRecs.count {
                currentIndex = max(0, newRecs.count - 1)
            }
            // Position scroll to the restored index exactly once per data load
            if !newRecs.isEmpty {
                let startIndex = min(max(0, viewModel.currentIndex), max(0, newRecs.count - 1))
                if newRecs.indices.contains(startIndex) {
                    let targetId = newRecs[startIndex].id
                    // Only set a pending target if we don't already have a valid one
                    if !currentTargetStillValid {
                        pendingInitialTargetId = targetId
                    }
                    currentIndex = startIndex
                    // Artwork will be loaded when onPageSettled fires
                    didStartAutoplay = true
                    log("RecsChanged", "count=\(newRecs.count) startIndex=\(startIndex) targetId=\(targetId)")
                }
            }
        }
        .onDisappear {
            disappearCount += 1
            log("ViewDisappear", "id=\(viewId) count=#\(disappearCount)")
            // Pause when leaving Reels; do not fully cleanup so we can restore
            viewModel.pausePlayback()
            didStartAutoplay = false
            didInitialAppear = false
            // Cancel any pending scroll settle tasks
            scrollSettleWorkItem?.cancel()
            scrollSettleWorkItem = nil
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
            let pageHeight = proxy.size.height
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
            // Anchor scroll targets to the center so the initial page lands perfectly centered
            .scrollPosition(id: $scrollId, anchor: .center)
            .coordinateSpace(name: "reelsScroll")
        }
        .onPreferenceChange(PageVisibilityPreferenceKey.self) { dict in
            // Persist latest visibility weights for per-page UI decisions
            pageVisibilityWeights = dict
            // Throttle visibility updates to prevent performance issues
            let now = Date()
            guard now.timeIntervalSince(lastVisibilityUpdate) > 0.1 else { return }
            lastVisibilityUpdate = now
            
            // One-time correction after layout: ensure the intended page is centered
            if !didApplyInitialCorrection {
                // Only correct when we have a strong visible candidate (layout settled)
                let strongest = dict.max(by: { $0.value < $1.value })
                let strongestId = strongest?.key
                let strongestWeight = strongest?.value ?? 0
                // Prefer pending initial target if available, otherwise strongest visible
                let desiredId = pendingInitialTargetId ?? strongestId
                // Only fire when we actually need to and visibility is strong
                if let desiredId,
                   (scrollId == nil || scrollId != desiredId),
                   strongestWeight >= 0.78 {
                    isSettingInitialScroll = true
                    log("InitialCorrection", "desiredId=\(desiredId) weight=\(String(format: "%.2f", strongestWeight))")
                    scrollId = desiredId
                }
                didApplyInitialCorrection = true
                didPositionForCurrentRecs = true
                // Clear pending target once used or skipped
                pendingInitialTargetId = nil
                // Reset programmatic flag on next runloop to allow normal handling
                DispatchQueue.main.async { isSettingInitialScroll = false }
            }
            // Opportunistically prepare artwork for the two most visible pages
            let ids = dict.keys
            let indices = viewModel.recommendations.enumerated().compactMap { ids.contains($0.element.id) ? $0.offset : nil }
            // Only prepare if at least one visible item is not fully prepared
            let needsPrepare = ids.contains { !viewModel.isSongPrepared($0) }
            if needsPrepare && !indices.isEmpty {
                Task { await viewModel.prepareAssets(for: indices) }
            }
        }
        .onChange(of: scrollId) { _, newId in
            // Debounce handling to avoid reacting to transient targets during deceleration
            scrollSettleWorkItem?.cancel()
            guard let newId = newId else { return }
            let work = DispatchWorkItem { [newId] in
                guard let idx = viewModel.recommendations.firstIndex(where: { $0.id == newId }) else { return }
                // Avoid playing the same artist or album back-to-back.
                let adjustedIndex: Int = {
                    guard let last = viewModel.currentPlayingSong else { return idx }
                    let candidate = viewModel.recommendations[idx]
                    let isConflict = (candidate.artist == last.artist) || (!candidate.album.isEmpty && candidate.album == last.album)
                    guard isConflict else { return idx }
                    // Prefer next item forward, otherwise search backward, then scan forward for first non-conflicting.
                    let recs = viewModel.recommendations
                    // Check immediate forward
                    if recs.indices.contains(idx + 1) {
                        let f = recs[idx + 1]
                        if f.artist != last.artist && (f.album.isEmpty || f.album != last.album) { return idx + 1 }
                    }
                    // Check immediate backward
                    if recs.indices.contains(idx - 1) {
                        let b = recs[idx - 1]
                        if b.artist != last.artist && (b.album.isEmpty || b.album != last.album) { return idx - 1 }
                    }
                    // Scan forwards until a non-conflicting item is found (cap at +5 to avoid long jumps)
                    var step = 2
                    while step <= 5 && recs.indices.contains(idx + step) {
                        let cand = recs[idx + step]
                        if cand.artist != last.artist && (cand.album.isEmpty || cand.album != last.album) { return idx + step }
                        step += 1
                    }
                    // As a last resort, stick with current index
                    return idx
                }()

                // If we adjusted to a different index, programmatically move the scroll and exit
                if adjustedIndex != idx {
                    let altId = viewModel.recommendations[adjustedIndex].id
                    isSettingInitialScroll = true
                    scrollId = altId
                    DispatchQueue.main.async { isSettingInitialScroll = false }
                    return
                }

                let targetId = newId
                if viewModel.isSongPrepared(targetId) {
                    log("ScrollSettledPrepared", "idx=\(idx) title=\(viewModel.recommendations[idx].title) programmatic=\(isSettingInitialScroll)")
                    applyPreparedSwap(targetIndex: idx)
                } else {
                    log("ScrollSettled", "idx=\(idx) title=\(viewModel.recommendations[idx].title) programmatic=\(isSettingInitialScroll)")
                    isTransitioning = true
                    currentIndex = idx
                    let targetSong = viewModel.recommendations[idx]
                    artworkLoader.image = nil
                    artworkLoader.currentSongId = targetSong.id
                    log("PageSettledCall", "toIndex=\(idx) title=\(targetSong.title)")
                    viewModel.onPageSettled(to: idx)
                    Task { await artworkLoader.loadArtwork(for: targetSong) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { isTransitioning = false }
                }
            }
            scrollSettleWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + scrollSettleDelay, execute: work)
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
        GeometryReader { gp in
            let topPadding = max(0, gp.size.height * albumTopFraction)
            ZStack {
                VStack(spacing: 18) {
                    albumArtworkView(for: song)
                    songInfoView(for: song)
                    previewProgressView(for: song)
                    songRatingView(for: song)
                    addToLibraryView(for: song)
                        .padding(.top, 2)
                        // Hide the button unless this page is strongly visible (prevents it pinning at top during scroll)
                        .opacity((pageVisibilityWeights[song.id] ?? 0) >= 0.88 ? 1.0 : 0.0)
                        .allowsHitTesting((pageVisibilityWeights[song.id] ?? 0) >= 0.88)
                        .animation(.easeInOut(duration: 0.12), value: pageVisibilityWeights[song.id] ?? 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, topPadding)
                .offset(y: slideOffset)
            }
        }
    }

    // Per-page background: force solid black only
    private func pageBackground(for song: Song) -> some View {
        Color.black
            .allowsHitTesting(false)
    }

    // Compute visibility weight for a page and return as a single-entry map
    private func computeVisibility(for id: UUID, frame: CGRect) -> [UUID: CGFloat] {
        let pageCenter = frame.midY
        let viewportCenter = reelHeight / 2
        let distance = abs(pageCenter - viewportCenter)
        let weight = max(0, 1 - distance / max(reelHeight, 1))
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
        log("PreparedSwap", "toIndex=\(targetIndex) title=\(targetSong.title)")
        viewModel.playPrepared(songId: targetSong.id)
        // Removed haptic feedback to avoid vibrations during scroll transitions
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
