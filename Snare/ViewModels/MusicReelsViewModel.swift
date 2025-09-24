import SwiftUI
import AVFoundation
import Combine
import UIKit
import Kingfisher

@MainActor
class MusicReelsViewModel: ObservableObject {
    @Published var recommendations: [Song] = []
    @Published var isLoading = false
    @Published var currentPlayingSong: Song? = nil
    @Published var isPlaying = false
    @Published var error: String? = nil
    // Add-to-library UI state
    @Published var addingSongIds: Set<UUID> = []
    @Published var addedSongIds: Set<UUID> = []
    // 30-second preview progress tracking
    @Published var previewProgress: Double = 0.0
    @Published var previewTimeRemaining: Int = 30
    @Published var currentIndex: Int = 0 // Persist reel position across view remounts
    // Prepared assets for instant page swaps
    @Published var preparedArtwork: [UUID: UIImage] = [:]
    private var preparedAudio: [UUID: AVURLAsset] = [:]
    
    // Flag to reduce unnecessary updates during transitions
    private var isInTransition: Bool = false
    // Song ratings state
    @Published var songRatings: [String: SongRating.RatingType] = [:]
    @Published var ratingSongIds: Set<UUID> = []
    
    private var audioPlayer: AVPlayer?
    private var cancellables = Set<AnyCancellable>()
    private let musicServiceManager = MusicServiceManager.shared
    private let musicService = MusicService.shared
    private let recommendationService = MusicRecommendationService.shared
    private let seenSongsService = SeenSongsService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let supabaseService = SupabaseService.shared
    private var previewTimer: Timer?
    private var previewStartTime: Date?
    private var reelSessionId: UUID = UUID()
    private var reelSessionPosition: Int = 0
    private var timeObserverToken: Any?
    private var timeObserverPlayer: AVPlayer?
    private var persistPositionWorkItem: DispatchWorkItem?
    private var isLoadingMore: Bool = false
    private var hasCleanedUp: Bool = false
    // Track impression start timestamps even when playback never begins
    private var impressionStartAtBySongId: [UUID: Date] = [:]
    // Track add-to-library intent to record at impression_end
    private var pendingAddedToLibrary: Set<UUID> = []
    // Audio prefetch cache for next/previous items
    private var audioPrefetchAssets: [UUID: AVURLAsset] = [:]
    // Pending per-song rating to flush on impression_end (values: 'thumbs_up'|'thumbs_down'|'neutral')
    private var pendingRatingBySongId: [UUID: String] = [:]
    // Persistence keys for restoring last viewed reel position
    private let lastReelsSongIdKey = "lastReelsSongId"
    private let lastReelsIndexKey = "lastReelsIndex"
    // Robustness parameters for infinite scrolling
    private let nearEndPrefetchThreshold: Int = 15
    private let nearEndPrefetchThresholdSettled: Int = 18
    private let desiredAheadBuffer: Int = 22
    private let initialPrefillTarget: Int = 60
    private let maxTopUpAttempts: Int = 4
    // Cached exclusion set to prevent repeats (seen or listened)
    private var cachedExcludedSongIds: Set<UUID> = []
    // Catalog scan state for infinite fallback (reserved for future)
    private var unseenCatalogScanOffset: Int = 0
    // Rotate initial order once per session
    private var didApplySessionRotation: Bool = false
    // Preserve initial head order to avoid jumps when background top-ups reorder the list
    private var pinnedHeadIds: [UUID] = []
    private var pinnedHeadCount: Int = 0
    // Per-session repeat tracking for training
    private var timesSeenInSessionBySongId: [UUID: Int] = [:]
    private var firstSeenAtInSessionBySongId: [UUID: Date] = [:]
    
    init() {
        print("[MusicReels] 🏗️ ViewModel initialized")
        // Removed eager audio session activation to avoid interrupting other audio on app open
        // Restore saved index early; final clamping happens after data loads
        if let savedIndex = UserDefaults.standard.object(forKey: lastReelsIndexKey) as? Int, savedIndex >= 0 {
            currentIndex = savedIndex
        }
    }
    
    deinit {
        print("[MusicReels] ViewModel deinit called")
        
        // Clean up the preview timer first
        previewTimer?.invalidate()
        previewTimer = nil
        
        // Remove time observer if present
        if let token = timeObserverToken {
            timeObserverPlayer?.removeTimeObserver(token)
            timeObserverToken = nil
            timeObserverPlayer = nil
        }
        
        // Cancel any pending persistence work
        persistPositionWorkItem?.cancel()
        persistPositionWorkItem = nil
        
        // Clean up audio player safely
        if let player = audioPlayer {
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
        audioPlayer = nil
        
        // Remove all observers
        cancellables.removeAll()
        
        print("[MusicReels] ViewModel deinit completed")
    }
    
    // MARK: - Public Methods
    
    func loadRecommendations() {
        Task {
            await fetchRecommendations()
        }
    }
    
    func refreshRecommendations() {
        Task {
            // Reset session state for a fresh list
            recommendations.removeAll(keepingCapacity: false)
            cachedExcludedSongIds.removeAll(keepingCapacity: false)
            didApplySessionRotation = false
            unseenCatalogScanOffset = 0
            currentIndex = 0
            await fetchRecommendations()
        }
    }

    /// Recompute recommendations now, targeting a specific initial size (e.g., 100 when opening Reels)
    func recomputeRecommendations(target: Int = 100) {
        Task {
            // Full reset first so we truly re-rank a fresh slate
            recommendations.removeAll(keepingCapacity: false)
            cachedExcludedSongIds.removeAll(keepingCapacity: false)
            didApplySessionRotation = false
            unseenCatalogScanOffset = 0
            currentIndex = 0
            await fetchRecommendations(target: target)
        }
    }
    
    func togglePlayback(for song: Song) {
        if currentPlayingSong?.id == song.id {
            if isPlaying {
                pausePlayback()
            } else {
                resumePlayback()
            }
        } else {
            Task { [weak self] in
                await self?.playSong(song)
            }
        }
    }
    
    // MARK: - Song Rating Methods
    func rateSong(_ song: Song, rating: SongRating.RatingType) async {
        guard !ratingSongIds.contains(song.id) else { return }
        ratingSongIds.insert(song.id)
        defer { ratingSongIds.remove(song.id) }
        
        await MainActor.run { songRatings[song.id.uuidString] = rating }
        
        do {
            // Ensure song exists in DB and use canonical ID to avoid FK errors
            try await musicService.storeSong(song)
            _ = try await musicService.getCanonicalSongId(for: song)
            
            // Store rating intent to be written on next impression_end event
            let eventType: String = (rating == .thumbsUp ? "thumbs_up" : (rating == .thumbsDown ? "thumbs_down" : "neutral"))
            pendingRatingBySongId[song.id] = eventType
            await updateRecommendations(based: rating, for: song)
        } catch {
            await MainActor.run { songRatings.removeValue(forKey: song.id.uuidString) }
        }
    }
    
    func getRating(for song: Song) -> SongRating.RatingType? {
        songRatings[song.id.uuidString]
    }
    
    private func createRatingContext(for song: Song, rating: SongRating.RatingType) -> SongRating.RatingContext {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: Date())
        let weekday = calendar.component(.weekday, from: Date())
        let timeOfDay: String
        switch hour {
        case 6..<12: timeOfDay = "morning"
        case 12..<17: timeOfDay = "afternoon"
        case 17..<21: timeOfDay = "evening"
        default: timeOfDay = "night"
        }
        let dayOfWeek = calendar.weekdaySymbols[weekday - 1].lowercased()
        let previous = songRatings[song.id.uuidString]
        let duration = previewStartTime.map { Date().timeIntervalSince($0) }
        return SongRating.RatingContext(
            timeOfDay: timeOfDay,
            dayOfWeek: dayOfWeek,
            sessionId: UUID().uuidString,
            previousRating: previous,
            listenDuration: duration,
            source: "reels"
        )
    }
    
    private func updateRecommendations(based rating: SongRating.RatingType, for song: Song) async {
        switch rating {
        case .thumbsUp: await updateUserPreferences(for: song, affinity: 1.0)
        case .thumbsDown: await updateUserPreferences(for: song, affinity: -0.5)
        case .neutral: await updateUserPreferences(for: song, affinity: -0.1)
        }
    }
    
    private func updateUserPreferences(for song: Song, affinity: Double) async {
        // Hook into MusicRecommendationService if/when needed.
    }
    
    
    
    func onSongChanged(to index: Int) {
        guard index < recommendations.count else { return }
        currentIndex = index
        let newSong = recommendations[index]
        
        // Prevent rapid successive calls
        guard currentPlayingSong?.id != newSong.id else { return }
        
        // Set transition flag to reduce updates
        isInTransition = true
        
        // Stop current playback
        stopPlayback()
        
        // Small delay to align with UI slide-in (~0.26 + 0.24 ≈ 0.5, start slightly earlier)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
            Task { [weak self] in
                await self?.playSong(newSong)
                // Clear transition flag after playback starts
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self?.isInTransition = false
                }
            }
        }
        // Prefetch when nearing the end to ensure infinite scroll
        if recommendations.count - index <= nearEndPrefetchThreshold {
            Task { [weak self] in
                guard let self else { return }
                await self.loadMoreRecommendations()
                // Ensure we maintain a comfortable ahead buffer
                await self.ensureAheadBuffer(minAhead: self.desiredAheadBuffer, fromIndex: index)
            }
        }
    }

    /// Called when paging has settled on a specific index. Starts playback immediately and prefetches neighbors.
    func onPageSettled(to index: Int) {
        guard recommendations.indices.contains(index) else { return }
        // Capture previous song before switching index
        let previousSong: Song? = recommendations.indices.contains(currentIndex) ? recommendations[currentIndex] : nil
        currentIndex = index
        let song = recommendations[index]
        // Mark as seen using canonical ID as soon as the page settles (best-effort)
        cachedExcludedSongIds.insert(song.id)
        Task { [weak self] in await self?.markSeenCanonical(song) }
        let showExplicitPref = UserDefaults.standard.bool(forKey: "showExplicitContent")
        let explicitFlag = (song.isExplicit ?? false)
        print("[Reels][Explicit][Settle] idx=\(index) title=\(song.title) isExplicit=\(explicitFlag) pref=\(showExplicitPref ? "ON" : "OFF")")
        // Log impression_end for the previous song when moving to a new one
        if let prev = previousSong, prev.id != song.id, let startTs = impressionStartAtBySongId[prev.id] {
            let endTs = Date()
            let dwell = endTs.timeIntervalSince(startTs)
            let prevPosition = reelSessionPosition // Use current position for the song we're leaving
            
            Task { [weak self] in
                guard let self else { return }
                let rating = self.pendingRatingBySongId[prev.id]
                let added = self.pendingAddedToLibrary.contains(prev.id)
                let pctWatched = self.previewProgress // Capture current preview progress
                // Ensure song exists and use canonical ID for FK safety
                var eventSongId: UUID = prev.id
                do {
                    try await self.musicService.storeSong(prev)
                    let canonical = try await self.musicService.getCanonicalSongId(for: prev)
                    eventSongId = canonical
                } catch {
                    // Best effort: fall back to provided ID if canonical fetch fails
                }

                await self.supabaseService.logReelImpressionEnd(
                    songId: eventSongId,
                    sessionId: self.reelSessionId,
                    positionInSession: prevPosition,
                    startedAt: startTs,
                    endedAt: endTs,
                    dwellSeconds: dwell,
                    pctWatched: pctWatched,
                    rating: rating,
                    addedToLibrary: added,
                    context: ["source": "reels"]
                )
                
                // Clean up pending data for this song
                self.pendingRatingBySongId.removeValue(forKey: prev.id)
                self.pendingAddedToLibrary.remove(prev.id)
            }
            impressionStartAtBySongId.removeValue(forKey: prev.id)
        }
        // New session tracking for each impression
        reelSessionPosition += 1
        // Remember the time we started this impression (no longer logging impression_start)
        impressionStartAtBySongId[song.id] = Date()
        // Persist current position for restoration next time (debounced)
        persistPositionWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(song.id.uuidString, forKey: self.lastReelsSongIdKey)
            UserDefaults.standard.set(index, forKey: self.lastReelsIndexKey)
        }
        persistPositionWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        // Stop any current playback and start new one immediately
        stopPlayback()
        Task { [weak self] in
            #if DEBUG
            print("[Reels][VM] onPageSettled index=\(index) title=\(song.title)")
            #endif
            await self?.playSong(song)
        }
        // Prefetch neighbors in the background
        Task { [weak self] in
            await self?.prepareAssets(for: [index - 1, index, index + 1].filter { self?.recommendations.indices.contains($0) == true })
        }

        // Proactively load more when nearing the end to prevent scroll dead-ends
        if recommendations.count - index <= nearEndPrefetchThresholdSettled {
            Task { [weak self] in
                guard let self else { return }
                await self.loadMoreRecommendations()
                // Maintain ahead buffer after settling to avoid hitting bottom in fast swipes
                await self.ensureAheadBuffer(minAhead: self.desiredAheadBuffer, fromIndex: index)
            }
        }
        // Prune prepared caches to a small window around the current index
        prunePreparedCaches(around: index)
    }
    
    func addToLibrary(_ song: Song) async {
        addingSongIds.insert(song.id)
        defer { addingSongIds.remove(song.id) }
        do {
            // Store the song in our database first
            try await musicService.storeSong(song)
            // Resolve canonical ID to satisfy FK constraints when logging
            _ = try await musicService.getCanonicalSongId(for: song)
            // No separate added_to_library event; we'll record a thumbs_up with added_to_library=true below
            
            // Try to add to connected music platforms
            if musicServiceManager.isConnected(to: .spotify) {
                try await addToSpotifyLibrary(song)
            }
            
            if musicServiceManager.isConnected(to: .appleMusic) {
                try await addToAppleMusicLibrary(song)
            }
            
            // Defer logging; mark intent to be flushed on impression_end
            pendingAddedToLibrary.insert(song.id)
            pendingRatingBySongId[song.id] = SongRating.RatingType.thumbsUp.rawValue

            // Mark success for UI and haptic feedback
            addedSongIds.insert(song.id)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            // Event will be logged at the next impression_end
        } catch {
            print("Error adding song to library: \(error)")
            self.error = "Failed to add song to library"
        }
    }

    // Convenience helpers for the View
    func isAdding(_ song: Song) -> Bool { addingSongIds.contains(song.id) }
    func isAdded(_ song: Song) -> Bool { addedSongIds.contains(song.id) }
    
    func cleanup() {
        if hasCleanedUp {
            print("[MusicReels] ⚠️ cleanup() called but already cleaned up - preventing duplicate cleanup")
            return
        }
        
        hasCleanedUp = true
        print("[MusicReels] 🧹 Starting cleanup...")
        
        // Log impression_end for current song if we have one
        logFinalImpressionIfNeeded()
        
        // Stop preview timer first to prevent any crashes
        stopPreviewTimer()
        print("[MusicReels] Preview timer stopped")
        
        // Stop playback
        stopPlayback()
        print("[MusicReels] Playback stopped")
        
        // Remove all observers before setting to nil
        cancellables.removeAll()
        print("[MusicReels] Cancellables removed")
        
        // Ensure player is properly deallocated
        if let player = audioPlayer {
            player.pause()
            player.replaceCurrentItem(with: nil)
            audioPlayer = nil
            print("[MusicReels] Audio player cleaned up")
        }
        // Ensure other audio can resume after full cleanup
        deactivateAudioSessionForReels()
        
        print("[MusicReels] Cleanup completed")
    }
    
    private func logFinalImpressionIfNeeded() {
        guard let currentSong = currentPlayingSong ?? (recommendations.indices.contains(currentIndex) ? recommendations[currentIndex] : nil),
              let startTs = impressionStartAtBySongId[currentSong.id] else {
            return
        }
        
        let endTs = Date()
        let dwell = endTs.timeIntervalSince(startTs)
        
        Task { [weak self] in
            guard let self else { return }
            let rating = self.pendingRatingBySongId[currentSong.id]
            let added = self.pendingAddedToLibrary.contains(currentSong.id)
            let pctWatched = self.previewProgress
            // Ensure song exists and use canonical ID for FK safety
            var eventSongId: UUID = currentSong.id
            do {
                try await self.musicService.storeSong(currentSong)
                let canonical = try await self.musicService.getCanonicalSongId(for: currentSong)
                eventSongId = canonical
            } catch {
            }

            await self.supabaseService.logReelImpressionEnd(
                songId: eventSongId,
                sessionId: self.reelSessionId,
                positionInSession: self.reelSessionPosition,
                startedAt: startTs,
                endedAt: endTs,
                dwellSeconds: dwell,
                pctWatched: pctWatched,
                rating: rating,
                addedToLibrary: added,
                context: ["source": "reels", "reason": "cleanup"]
            )
            
            // Clean up pending data
            self.pendingRatingBySongId.removeValue(forKey: currentSong.id)
            self.pendingAddedToLibrary.remove(currentSong.id)
        }
        
        impressionStartAtBySongId.removeValue(forKey: currentSong.id)
    }
    
    // Reset the ViewModel state for fresh presentation
    func resetForNewPresentation() {
        print("[MusicReels] 🔄 Resetting ViewModel for new presentation")
        hasCleanedUp = false
        isInTransition = false
        
        // Reset any accumulated state
        previewProgress = 0.0
        previewTimeRemaining = 30
        previewStartTime = nil
        
        // Don't reset recommendations as they might be cached and valid
        // Don't reset song ratings as they should persist
    }
    
    // MARK: - Private Methods
    
    private func setupAudioSessionIfNeeded() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            // Configure category to allow mixing with other audio and ducking instead of stopping
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers, .allowBluetooth, .allowAirPlay])
            #if DEBUG
            print("[MusicReels] Audio session category configured for mix")
            #endif
        } catch {
            print("Failed to configure audio session: \(error)")
        }
    }
    
    private func configureAudioSessionForReelsPlayback() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, options: [.allowBluetooth, .allowAirPlay])
            try audioSession.setActive(true, options: [])
            #if DEBUG
            print("[MusicReels] Audio session activated for reels playback (interrupt others)")
            #endif
        } catch {
            print("Failed to activate audio session for reels: \(error)")
        }
    }
    
    private func deactivateAudioSessionForReels() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers, .allowBluetooth, .allowAirPlay])
            #if DEBUG
            print("[MusicReels] Audio session deactivated; notifying others to resume")
            #endif
        } catch {
            print("Failed to deactivate audio session: \(error)")
        }
    }
    
    private func fetchRecommendations(target: Int? = nil) async {
        isLoading = true
        error = nil

        // 1) Cached-first: show instantly if available (filtered by explicit AND seen/listened)
        if let cached = loadCachedRecommendations(), !cached.isEmpty {
            let excludedNow = await getExcludedSongIds()
            let filteredCached = filterByExplicitPreference(cached).filter { !excludedNow.contains($0.id) }
            recommendations = filteredCached
            let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
            let counts = explicitCounts(in: filteredCached)
            print("[Reels][Explicit][Cached] pref=\(showExplicit ? "ON" : "OFF") total=\(filteredCached.count) explicit=\(counts.explicit) clean=\(counts.clean)")
            restoreLastPositionIfAvailable()
            // Instant-start: if enabled and we have any items, unblock the UI immediately
            if PerformanceFeatures.enableReelsInstantStart, !filteredCached.isEmpty {
                isLoading = false
                // Pin the head order so subsequent reordering doesn't cause visible jumps
                if pinnedHeadCount == 0 {
                    pinnedHeadCount = min(filteredCached.count, 8)
                    pinnedHeadIds = Array(filteredCached.prefix(pinnedHeadCount)).map { $0.id }
                }
            }
        }

        // Preload exclusion set so we never show repeats (seen or listened)
        let excluded = await getExcludedSongIds()

        // 2) Fetch a smaller batch first for fast paint, then top up (or fetch target amount in one shot)
        do {
            let initialLimit = max(1, target ?? 16)
            let fastBatch = try await recommendationService.getRecommendations(limit: initialLimit)
            let fastFiltered = filterByExplicitPreference(fastBatch).filter { !excluded.contains($0.id) }
            if !fastFiltered.isEmpty {
                recommendations = mergeUnique(existing: recommendations, incoming: fastFiltered)
                // Pin head if this is the very first batch shown
                if pinnedHeadCount == 0 && PerformanceFeatures.enableReelsInstantStart {
                    pinnedHeadCount = min(recommendations.count, 8)
                    pinnedHeadIds = Array(recommendations.prefix(pinnedHeadCount)).map { $0.id }
                }
                // Apply ordering while preserving the pinned head
                recommendations = applyOrderingPreservingHead(recommendations)
                // Rotate only when we did not pin the head (to avoid jumps)
                if !didApplySessionRotation && pinnedHeadCount == 0 {
                    recommendations = rotatedForSessionStart(recommendations)
                    didApplySessionRotation = true
                }
                saveCachedRecommendations(recommendations)
                let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
                let counts = explicitCounts(in: recommendations)
                print("[Reels][Explicit][FastBatch] pref=\(showExplicit ? "ON" : "OFF") fetched=\(fastFiltered.count) explicit=\(counts.explicit) clean=\(counts.clean)")
                restoreLastPositionIfAvailable()
                // Instant-start: ensure loading ends after first batch so UI renders immediately
                if PerformanceFeatures.enableReelsInstantStart {
                    isLoading = false
                }
            }
            // Top up in background without blocking UI
            Task { [weak self] in
                guard let self else { return }
                do {
                    // If a target was requested, top up towards it (or beyond) to keep ahead buffer healthy
                    let topUpLimit = max(30, (target ?? 30))
                    let more = try await self.recommendationService.getRecommendations(limit: topUpLimit)
                    let excluded = await self.getExcludedSongIds()
                    let moreFiltered = self.filterByExplicitPreference(more).filter { !excluded.contains($0.id) }
                    await MainActor.run {
                        self.recommendations = self.mergeUnique(existing: self.recommendations, incoming: moreFiltered)
                        // Maintain diversity after top-up while preserving the pinned head
                        self.recommendations = self.applyOrderingPreservingHead(self.recommendations)
                        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
                        let counts = self.explicitCounts(in: self.recommendations)
                        print("[Reels][Explicit][TopUp] pref=\(showExplicit ? "ON" : "OFF") fetched=\(moreFiltered.count) explicit=\(counts.explicit) clean=\(counts.clean) totalNow=\(self.recommendations.count)")
                        self.saveCachedRecommendations(self.recommendations)
                    }
                    let prefillTarget = max(self.initialPrefillTarget, target ?? 0)
                    await self.prefillInitialBufferIfNeeded(target: prefillTarget)
                } catch {
                    // Silent failure for background top-up
                }
            }
        } catch {
            self.error = "Failed to load recommendations: \(error.localizedDescription)"
            print("Error fetching recommendations: \(error)")
        }

        isLoading = false
    }
    
    /// Fetch and append more recommendations, always ensuring some content is available
    private func loadMoreRecommendations() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        
        let existingIds = Set(recommendations.map { $0.id })
        let excluded = await getExcludedSongIds()
        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
        
        // 1) Try primary recommendation service
        if let more = try? await recommendationService.getRecommendations(limit: 28) {
            let filtered = filterByExplicitPreference(more)
            let unique = filtered.filter { !existingIds.contains($0.id) && !excluded.contains($0.id) }
            if !unique.isEmpty {
                recommendations.append(contentsOf: unique)
                recommendations = distributeByArtistFair(recommendations)
                recommendations = spacedByArtistGap(recommendations, minGap: 5)
                recommendations = spacedByArtistAlbum(recommendations)
                recommendations = enforceArtistCap(recommendations, cap: 3, scope: 100)
                let counts = explicitCounts(in: unique)
                print("[Reels][Explicit][LoadMore1] pref=\(showExplicit ? "ON" : "OFF") added=\(unique.count) explicit=\(counts.explicit) clean=\(counts.clean) totalNow=\(recommendations.count)")
                return
            }
        }
        
        // 2) Try a second pass with larger batch
        if let more = try? await recommendationService.getRecommendations(limit: 48) {
            let filtered = filterByExplicitPreference(more)
            let unique = filtered.filter { !existingIds.contains($0.id) && !excluded.contains($0.id) }
            if !unique.isEmpty {
                recommendations.append(contentsOf: unique)
                recommendations = distributeByArtistFair(recommendations)
                recommendations = spacedByArtistGap(recommendations, minGap: 5)
                recommendations = spacedByArtistAlbum(recommendations)
                recommendations = enforceArtistCap(recommendations, cap: 3, scope: 100)
                let counts = explicitCounts(in: unique)
                print("[Reels][Explicit][LoadMore2] pref=\(showExplicit ? "ON" : "OFF") added=\(unique.count) explicit=\(counts.explicit) clean=\(counts.clean) totalNow=\(recommendations.count)")
                return
            }
        }

        // 2.5) Trending fallback for variety
        do {
            var trending = try await supabaseService.fetchTrendingSongsAsync(genre: nil, limit: 300)
            trending = filterByExplicitPreference(trending)
            let unique = trending.filter { !existingIds.contains($0.id) && !excluded.contains($0.id) }
            if !unique.isEmpty {
                let added = Array(unique.shuffled().prefix(24))
                recommendations.append(contentsOf: added)
                recommendations = distributeByArtistFair(recommendations)
                recommendations = spacedByArtistGap(recommendations, minGap: 5)
                recommendations = spacedByArtistAlbum(recommendations)
                recommendations = enforceArtistCap(recommendations, cap: 3, scope: 100)
                let counts = explicitCounts(in: added)
                print("[Reels][Explicit][Trending] pref=\(showExplicit ? "ON" : "OFF") added=\(added.count) explicit=\(counts.explicit) clean=\(counts.clean) totalNow=\(recommendations.count)")
                return
            }
        } catch {
            // ignore and continue
        }
        
        // 3) Final DB fallback (recent catalog sample)
        do {
            let dbSongs: [Song] = try await supabaseService.client.database
                .from("songs")
                .select()
                .order("created_at", ascending: false)
                .limit(200)
                .execute()
                .value
            let filtered = filterByExplicitPreference(dbSongs)
            let unique = filtered.filter { !existingIds.contains($0.id) && !excluded.contains($0.id) }
            if !unique.isEmpty {
                // Add a shuffled slice
                recommendations.append(contentsOf: Array(unique.shuffled().prefix(24)))
                recommendations = distributeByArtistFair(recommendations)
                recommendations = spacedByArtistGap(recommendations, minGap: 5)
                recommendations = spacedByArtistAlbum(recommendations)
                recommendations = enforceArtistCap(recommendations, cap: 3, scope: 100)
                return
            }
        } catch {
            // ignore and proceed to last resort
        }
        
        // 4) Absolute last resort: ask recommendation service again with larger batch to avoid recycling
        if let more = try? await recommendationService.getRecommendations(limit: 64) {
            let filtered = filterByExplicitPreference(more)
            let unique = filtered.filter { !existingIds.contains($0.id) && !excluded.contains($0.id) }
            if !unique.isEmpty {
                recommendations.append(contentsOf: unique)
                recommendations = distributeByArtistFair(recommendations)
                recommendations = spacedByArtistGap(recommendations, minGap: 5)
                recommendations = spacedByArtistAlbum(recommendations)
                recommendations = enforceArtistCap(recommendations, cap: 3, scope: 100)
                let counts = explicitCounts(in: unique)
                print("[Reels][Explicit][LoadMore3] pref=\(showExplicit ? "ON" : "OFF") added=\(unique.count) explicit=\(counts.explicit) clean=\(counts.clean) totalNow=\(recommendations.count)")
                return
            }
        }
    }
    

    
    private func playSong(_ song: Song) async {
        // Prevent multiple simultaneous calls
        guard currentPlayingSong?.id != song.id else { return }
        let showExplicitPref = UserDefaults.standard.bool(forKey: "showExplicitContent")
        let explicitFlag = (song.isExplicit ?? false)
        print("[Reels][Explicit][PlayAttempt] title=\(song.title) isExplicit=\(explicitFlag) pref=\(showExplicitPref ? "ON" : "OFF")")
        
        // Light-weight stop of current playback instead of full teardown
        stopPlayback()
        
        let resolvedPreviewUrl: String? = await resolvePreviewURL(for: song)
        guard let previewUrl = resolvedPreviewUrl, !previewUrl.isEmpty else {
            // If a provider is connected, play via provider; otherwise, no playback
            if musicServiceManager.hasAnyConnection {
                configureAudioSessionForReelsPlayback()
                Task { await playFromMusicPlatform(song) }
            } else {
                self.error = "No preview available for this track."
            }
            return
        }
        
        // Ensure we interrupt other audio when actually starting reels playback
        configureAudioSessionForReelsPlayback()
        
        // Play preview audio
        guard let url = URL(string: previewUrl) else { return }
        
        // Create player item with error handling
        let playerItem = AVPlayerItem(url: url)
        
        // Add error observation to the player item
        playerItem.publisher(for: \.error)
            .sink { [weak self] error in
                if let error = error {
                    print("Player item error: \(error)")
                    DispatchQueue.main.async {
                        self?.isPlaying = false
                        self?.currentPlayingSong = nil
                        // Stop timer when there's an error
                        self?.stopPreviewTimer()
                        // Allow other audio to resume on error
                        self?.deactivateAudioSessionForReels()
                    }
                }
            }
            .store(in: &cancellables)
        #if DEBUG
        print("[MusicReels][VM] observers after item.error sink: \(cancellables.count)")
        #endif
        
        // Create new audio player
        audioPlayer = AVPlayer(playerItem: playerItem)
        
        // Ensure player is not nil before proceeding
        guard let player = audioPlayer else {
            print("Failed to create audio player")
            self.isPlaying = false
            self.currentPlayingSong = nil
            return
        }
        
        // Observe playback status
        player.currentItem?.publisher(for: \.status)
            .sink { [weak self] status in
                DispatchQueue.main.async {
                    switch status {
                    case .readyToPlay:
                        self?.audioPlayer?.play()
                        self?.isPlaying = true
                        self?.currentPlayingSong = song
                        // Ensure local exclusion cache reflects newly seen song immediately
                        self?.cachedExcludedSongIds.insert(song.id)
                        // Mark as seen with canonical ID when playback is ready
                        Task { await self?.markSeenCanonical(song) }
                        // Start the timer only when playback is actually ready
                        self?.startPreviewTimer()
                    case .failed:
                        do {
                            let pref = UserDefaults.standard.bool(forKey: "showExplicitContent")
                            let exp = (song.isExplicit ?? false)
                            print("Audio playback failed for song: \(song.title) [explicit=\(exp) pref=\(pref ? "ON" : "OFF")] ")
                        }
                        self?.isPlaying = false
                        self?.currentPlayingSong = nil
                        // Clean up failed player
                        self?.cleanup()
                    case .unknown:
                        break
                    @unknown default:
                        break
                    }
                }
            }
            .store(in: &cancellables)
        #if DEBUG
        print("[MusicReels][VM] observers after status sink: \(cancellables.count)")
        #endif
        
        // Observe when song finishes (scoped to this item)
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .filter { [weak playerItem = playerItem] notification in
                guard let finishedItem = notification.object as? AVPlayerItem,
                      let currentItem = playerItem else { return false }
                return finishedItem == currentItem
            }
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.isPlaying = false
                    self?.currentPlayingSong = nil
                    // Stop timer when song finishes naturally
                    self?.stopPreviewTimer()
                    // Keep session active across in-reels transitions; caller manages deactivation
                }
            }
            .store(in: &cancellables)
        #if DEBUG
        print("[MusicReels][VM] observers after didPlayToEnd sink: \(cancellables.count)")
        #endif
    }

    /// Resolve the most likely preview URL for a song using multiple strategies.
    private func resolvePreviewURL(for song: Song) async -> String? {
        if let direct = song.previewUrl, !direct.isEmpty { return direct }
        // Try iTunes 30s preview by title + artist
        let term = "\(song.title) \(song.artist)"
        let itunesUrl = await ItunesPreviewService.shared.lookupPreviewUrl(term: term)
        if !itunesUrl.isEmpty { return itunesUrl }
        // As a last resort (only when connected to Spotify), try to find a Spotify preview via search
        if musicServiceManager.isConnected(to: .spotify) {
            if let first = try? await musicServiceManager.spotifyService.searchSongs(query: term, limit: 1).first,
               let prev = first.previewUrl, !prev.isEmpty {
                return prev
            }
        }
        return nil
    }

    /// Prefetch artwork and audio for the neighbors of the current index.
    private func prefetchNeighbors(centerIndex: Int) async {
        guard !recommendations.isEmpty else { return }
        let neighborIndices = [centerIndex - 1, centerIndex + 1].filter { recommendations.indices.contains($0) }
        var artworkURLs: [URL] = []
        for idx in neighborIndices {
            let song = recommendations[idx]
            if let url = song.artworkURL, url.absoluteString.hasPrefix("http") { artworkURLs.append(url) }
            else if !song.albumArtUrl.isEmpty, let url = URL(string: song.albumArtUrl) { artworkURLs.append(url) }
        }
        if !artworkURLs.isEmpty {
            let prefetcher = ImagePrefetcher(urls: artworkURLs)
            prefetcher.start()
        }
        // Prefetch audio assets
        for idx in neighborIndices {
            let song = recommendations[idx]
            if let urlString = await resolvePreviewURL(for: song), let url = URL(string: urlString) {
                let asset = AVURLAsset(url: url)
                // Prime the 'playable' key; ignore result
                asset.loadValuesAsynchronously(forKeys: ["playable"]) {}
                await MainActor.run {
                    audioPrefetchAssets[song.id] = asset
                    // Keep only neighbors to avoid unbounded growth
                    let validIds = neighborIndices.compactMap { recommendations[$0].id }
                    audioPrefetchAssets = audioPrefetchAssets.filter { validIds.contains($0.key) }
                }
            }
        }
    }

    // MARK: - Preparation APIs (artwork + audio)
    func isSongPrepared(_ id: UUID) -> Bool { preparedAudio[id] != nil }

    func waitUntilPrepared(songId: UUID, timeout: TimeInterval = 0.6) async -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if preparedAudio[songId] != nil { return true }
            try? await Task.sleep(nanoseconds: 30_000_000) // 30ms poll
        }
        return preparedAudio[songId] != nil
    }

    func prepareAssets(for indices: [Int]) async {
        guard !indices.isEmpty else { return }
        for idx in indices {
            guard recommendations.indices.contains(idx) else { continue }
            let song = recommendations[idx]
            let songId = song.id
            #if DEBUG
            print("[Reels][VM][Prepare] idx=\(idx) title=\(song.title)")
            #endif
            // Artwork: warm up cache for visual readiness
            if preparedArtwork[songId] == nil {
                if let url = song.artworkURL ?? URL(string: song.albumArtUrl), url.absoluteString.hasPrefix("http") {
                    let cache = KingfisherManager.shared.cache
                    let result = await withCheckedContinuation { continuation in
                        cache.retrieveImage(forKey: url.absoluteString) { res in
                            continuation.resume(returning: res)
                        }
                    }
                    if case .success(let cacheResult) = result, let image = cacheResult.image {
                        await MainActor.run { self.preparedArtwork[songId] = image }
                    }
                }
            }
            // Audio: prepare AVURLAsset playable
            if preparedAudio[songId] == nil {
                if let urlString = await resolvePreviewURL(for: song), let url = URL(string: urlString) {
                    let asset = AVURLAsset(url: url)
                    preparedAudio[songId] = asset
                    asset.loadValuesAsynchronously(forKeys: ["playable"]) { }
                    #if DEBUG
                    print("[Reels][VM][Prepare] audio asset primed idx=\(idx) url=\(url.absoluteString)")
                    #endif
                }
            }
        }
    }

    func playPrepared(songId: UUID) {
        guard let song = recommendations.first(where: { $0.id == songId }) else { return }
        #if DEBUG
        print("[Reels][VM] playPrepared title=\(song.title)")
        #endif
        // Ensure session is configured to interrupt other audio for reels playback
        configureAudioSessionForReelsPlayback()
        if let asset = preparedAudio[songId] {
            let item = AVPlayerItem(asset: asset)
            audioPlayer = AVPlayer(playerItem: item)
            currentPlayingSong = song
            isPlaying = true
            audioPlayer?.play()
            startPreviewTimer()
            Task { await seenSongsService.markSongAsSeen(songId: songId, context: "reels") }
            return
        }
        Task { await playSong(song) }
    }
    
    private func playFromMusicPlatform(_ song: Song) async {
        do {
            try await musicServiceManager.playSong(song)
            currentPlayingSong = song
            isPlaying = true
            // Start the preview timer for platform playback
            startPreviewTimer()
        } catch {
            let pref = UserDefaults.standard.bool(forKey: "showExplicitContent")
            let exp = (song.isExplicit ?? false)
            print("Failed to play song from music platform: \(error) [explicit=\(exp) pref=\(pref ? "ON" : "OFF")] ")
            self.error = "Failed to play song"
        }
    }
    
    func pausePlayback() {
        // Pause local preview player if active
        audioPlayer?.pause()
        isPlaying = false
        // Do not log impression_end here; we consolidate logging on page transitions
        // Stop the preview timer when pausing
        stopPreviewTimer()
        // Also pause any active platform playback
        if currentPlayingSong != nil {
            Task { [weak self] in
                _ = try? await self?.musicServiceManager.pausePlayback()
            }
        }
        // Allow other audio to resume when pausing
        deactivateAudioSessionForReels()
    }
    
    func resumePlayback() {
        // Ensure session is configured to interrupt other audio when resuming reels
        configureAudioSessionForReelsPlayback()
        // Resume local preview player if available
        if let player = audioPlayer {
            player.play()
            isPlaying = true
            // Restart the preview timer when resuming
            startPreviewTimer()
            return
        }
        // Otherwise, resume via platform by attempting to play the current song again
        if let song = currentPlayingSong {
            Task { [weak self] in
                do {
                    try await self?.musicServiceManager.resumePlayback()
                    await MainActor.run { 
                        self?.isPlaying = true
                        // Restart the preview timer when resuming platform playback
                        self?.startPreviewTimer()
                    }
                } catch {
                }
            }
        }
    }
    
    private func stopPlayback() {
        // Remove time observer first to avoid callbacks after teardown
        if let token = timeObserverToken {
            timeObserverPlayer?.removeTimeObserver(token)
            timeObserverToken = nil
            timeObserverPlayer = nil
        }
        // Do not log impression_end here; we consolidate logging on page transitions
        audioPlayer?.pause()
        audioPlayer?.replaceCurrentItem(with: nil)
        isPlaying = false
        currentPlayingSong = nil
        // Stop the preview timer when stopping playback
        stopPreviewTimer()
        // Cancel all playback-related subscriptions to prevent accumulation
        cancellables.removeAll()
        // Keep audio session active for in-reels transitions; do not deactivate here
    }
    
    private func addToSpotifyLibrary(_ song: Song) async throws {
        guard let spotifyId = song.spotifyId, !spotifyId.isEmpty else { return }
        
        try await musicServiceManager.spotifyService.addTrackToLibrary(trackId: spotifyId)
    }
    
    private func addToAppleMusicLibrary(_ song: Song) async throws {
        // Use robust resolver/adder that handles multiple strategies
        try await musicServiceManager.appleMusicService.addSongToLibrary(song)
    }
    
    private func startPreviewTimer() {
        // Prevent multiple mechanisms from running
        stopPreviewTimer()
        
        // Reset progress
        previewProgress = 0.0
        previewTimeRemaining = 30
        previewStartTime = Date()
        
        #if DEBUG
        print("🎵 Preview tracking started for song: \(currentPlayingSong?.title ?? "unknown")")
        #endif
        
        // Use AVPlayer periodic time observer for accurate progress, on main queue
        guard let player = audioPlayer else { return }
        let interval = CMTime(seconds: 0.1, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            guard let self = self, let startTime = self.previewStartTime, self.currentPlayingSong != nil else {
                self?.stopPreviewTimer()
                return
            }
            let elapsed = Date().timeIntervalSince(startTime)
            let remaining = max(0, 30 - elapsed)
            if !self.isInTransition {
                self.previewProgress = min(1.0, elapsed / 30.0)
                self.previewTimeRemaining = Int(ceil(remaining))
            }
            if elapsed >= 30.0 {
                #if DEBUG
                print("🎵 Preview observer completed - 30 seconds reached")
                #endif
                self.stopPlayback()
                self.stopPreviewTimer()
            }
        }
        timeObserverPlayer = player
    }
    
    private func stopPreviewTimer() {
        #if DEBUG
        if previewTimer != nil || timeObserverToken != nil {
            print("🎵 Preview tracking stopped")
        }
        #endif
        
        // Invalidate any legacy timer
        previewTimer?.invalidate()
        previewTimer = nil
        
        // Remove time observer if present
        if let token = timeObserverToken {
            timeObserverPlayer?.removeTimeObserver(token)
            timeObserverToken = nil
            timeObserverPlayer = nil
        }
        
        previewStartTime = nil
        previewProgress = 0.0
        previewTimeRemaining = 30
    }

    // MARK: - Seen tracking with canonical ID
    private func markSeenCanonical(_ song: Song) async {
        do {
            // Ensure song exists and resolve canonical ID to avoid mismatches
            try await musicService.storeSong(song)
            let canonicalId = try await musicService.getCanonicalSongId(for: song)
            await seenSongsService.markSongAsSeen(songId: canonicalId, context: "reels")
            // Also add canonical to local exclusion cache to prevent re-surface immediately
            cachedExcludedSongIds.insert(canonicalId)
        } catch {
            // Best-effort fallback: mark with provided ID
            await seenSongsService.markSongAsSeen(songId: song.id, context: "reels")
            cachedExcludedSongIds.insert(song.id)
        }
    }
    private func logImpressionEndIfNeeded(for song: Song) {
        // Deprecated: impression_end is now logged only on page transitions in onPageSettled
        // Keeping function to avoid refactors; no-op intentionally.
        impressionStartAtBySongId.removeValue(forKey: song.id)
    }
    /// Ensure there are at least `minAhead` items available ahead of the given index.
    private func ensureAheadBuffer(minAhead: Int, fromIndex index: Int) async {
        guard minAhead > 0 else { return }
        var attempts = 0
        while (recommendations.count - index - 1) < minAhead && attempts < maxTopUpAttempts {
            await loadMoreRecommendations()
            attempts += 1
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    /// On initial load, prefill up to a comfortable buffer so users can swipe freely.
    private func prefillInitialBufferIfNeeded(target: Int) async {
        guard target > 0 else { return }
        var attempts = 0
        while recommendations.count < target && attempts < maxTopUpAttempts {
            await loadMoreRecommendations()
            attempts += 1
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    // Attempt to restore the last viewed reel position using persisted song ID first, then index
    private func restoreLastPositionIfAvailable() {
        if let songIdStr = UserDefaults.standard.string(forKey: lastReelsSongIdKey),
           let songId = UUID(uuidString: songIdStr),
           let idx = recommendations.firstIndex(where: { $0.id == songId }) {
            currentIndex = idx
            return
        }
        if let savedIndex = UserDefaults.standard.object(forKey: lastReelsIndexKey) as? Int,
           recommendations.indices.contains(savedIndex) {
            currentIndex = savedIndex
            return
        }
        // Clamp to bounds as a final fallback
        if !recommendations.isEmpty {
            currentIndex = min(currentIndex, max(0, recommendations.count - 1))
        } else {
            currentIndex = 0
        }
    }

    // If the saved song was filtered out by recommendation exclusions, fetch it and insert it
    private func ensureSavedSongPresentIfNeeded() async {
        guard let songIdStr = UserDefaults.standard.string(forKey: lastReelsSongIdKey),
              let songId = UUID(uuidString: songIdStr) else { return }
        // Already present, nothing to do
        if recommendations.contains(where: { $0.id == songId }) { return }
        do {
            // Fetch the song directly from DB
            let fetched: [Song] = try await supabaseService.client.database
                .from("songs")
                .select()
                .eq("id", value: songId.uuidString)
                .limit(1)
                .execute()
                .value
            if let song = fetched.first {
                // Respect explicit content preference when reinserting saved song
                let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
                print("[Reels][SavedSong] Fetched saved title=\(song.title) isExplicit=\(song.isExplicit ?? false) pref=\(showExplicit ? "ON" : "OFF")")
                if showExplicit == false, (song.isExplicit ?? false) {
                    print("[Reels][SavedSong] Skipping reinsertion of explicit song due to preference: \(song.title) - \(song.artist)")
                    return
                }
                // Insert at saved index if valid, else prepend
                let savedIndex = (UserDefaults.standard.object(forKey: lastReelsIndexKey) as? Int) ?? 0
                if recommendations.indices.contains(savedIndex) {
                    recommendations.insert(song, at: savedIndex)
                } else {
                    recommendations.insert(song, at: 0)
                }
                saveCachedRecommendations(recommendations)
                if let idx = recommendations.firstIndex(where: { $0.id == song.id }) {
                    print("[Reels][SavedSong] Reinserted saved song title=\(song.title) isExplicit=\(song.isExplicit ?? false) atIndex=\(idx)")
                }
            }
        } catch {
            // Best-effort; if fetch fails we proceed without reinserting
        }
    }

    // MARK: - Lightweight caching for instant first paint
    private var reelsCacheKey: String { "reels_cached_recommendations" }
    private func saveCachedRecommendations(_ songs: [Song]) {
        // Keep a small head for faster decode
        let head = Array(songs.prefix(25))
        if let data = try? JSONEncoder().encode(head) {
            UserDefaults.standard.set(data, forKey: reelsCacheKey)
        }
    }
    private func loadCachedRecommendations() -> [Song]? {
        guard let data = UserDefaults.standard.data(forKey: reelsCacheKey) else { return nil }
        return try? JSONDecoder().decode([Song].self, from: data)
    }

    private func mergeUnique(existing: [Song], incoming: [Song]) -> [Song] {
        var seen: Set<UUID> = Set(existing.map { $0.id })
        var out = existing
        for s in incoming {
            if !seen.contains(s.id) {
                seen.insert(s.id)
                out.append(s)
            }
        }
        return out
    }
    
    private func explicitCounts(in songs: [Song]) -> (explicit: Int, clean: Int) {
        let explicitCount = songs.reduce(0) { partial, s in partial + ((s.isExplicit ?? false) ? 1 : 0) }
        let cleanCount = max(0, songs.count - explicitCount)
        return (explicitCount, cleanCount)
    }

    // MARK: - Explicit preference + distribution helpers

    /// Honor the explicit-content preference. If OFF, remove explicit tracks.
    private func filterByExplicitPreference(_ songs: [Song]) -> [Song] {
        let showExplicit = UserDefaults.standard.bool(forKey: "showExplicitContent")
        guard showExplicit == false else { return songs }
        return songs.filter { !($0.isExplicit ?? false) }
    }

    /// Build a cached exclusion set of songs the user has already seen in Reels or listened to in history.
    private func getExcludedSongIds() async -> Set<UUID> {
        if !cachedExcludedSongIds.isEmpty { return cachedExcludedSongIds }
        let seenIds = await seenSongsService.fetchSeenSongIds()
        let listenedIds = await listeningHistoryService.fetchListenedSongIds()
        cachedExcludedSongIds = seenIds.union(listenedIds)
        return cachedExcludedSongIds
    }

    /// Spread songs fairly across artists to avoid oversaturation of a few artists.
    /// Greedy round-robin: group by artist, then cycle artists to build the sequence.
    private func distributeByArtistFair(_ songs: [Song]) -> [Song] {
        guard songs.count > 2 else { return songs }
        var buckets: [String: [Song]] = [:]
        for s in songs { buckets[s.artist, default: []].append(s) }
        // Shuffle each bucket a bit for variety
        for (k, v) in buckets { buckets[k] = v.shuffled() }
        var artistOrder = Array(buckets.keys).shuffled()
        var result: [Song] = []
        var iterationsWithoutPick = 0
        while !buckets.isEmpty {
            var pickedInRound = false
            for artist in artistOrder {
                guard var bucket = buckets[artist], !bucket.isEmpty else { continue }
                if let last = result.last, last.artist == artist {
                    continue
                }
                let next = bucket.removeFirst()
                result.append(next)
                buckets[artist] = bucket.isEmpty ? nil : bucket
                pickedInRound = true
            }
            if !pickedInRound {
                iterationsWithoutPick += 1
                if iterationsWithoutPick > 2 {
                    // Relax: allow same-artist if we're stuck
                    if let (artist, bucket) = buckets.first, !bucket.isEmpty {
                        var b = bucket
                        result.append(b.removeFirst())
                        buckets[artist] = b.isEmpty ? nil : b
                        iterationsWithoutPick = 0
                    }
                }
            } else {
                iterationsWithoutPick = 0
            }
            // Recompute order from remaining artists
            artistOrder = Array(buckets.keys).shuffled()
        }
        return result
    }

    /// Enforce a hard cap on the number of songs per artist in the first `scope` items.
    private func enforceArtistCap(_ songs: [Song], cap: Int, scope: Int) -> [Song] {
        guard cap > 0, scope > 0, !songs.isEmpty else { return songs }
        var countByArtist: [String: Int] = [:]
        var kept: [Song] = []
        var deferred: [Song] = []
        let limit = min(scope, songs.count)
        for (idx, s) in songs.enumerated() {
            if idx < limit {
                let c = countByArtist[s.artist, default: 0]
                if c < cap {
                    kept.append(s)
                    countByArtist[s.artist] = c + 1
                } else {
                    deferred.append(s)
                }
            } else {
                deferred.append(s)
            }
        }
        // After the first scope items, append deferred items in original order
        return kept + deferred
    }

    /// Reorder to avoid immediate back-to-back items by same artist or same album using a greedy swap.
    private func spacedByArtistAlbum(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var result = songs
        var i = 1
        while i < result.count {
            let prev = result[i - 1]
            let curr = result[i]
            if curr.artist == prev.artist || (!curr.album.isEmpty && curr.album == prev.album) {
                // Find the nearest future index that doesn't conflict
                var j = i + 1
                var found = false
                while j < result.count {
                    let candidate = result[j]
                    if candidate.artist != prev.artist && (candidate.album.isEmpty || candidate.album != prev.album) {
                        result.swapAt(i, j)
                        found = true
                        break
                    }
                    j += 1
                }
                if !found {
                    // As a fallback, try swapping with next
                    if i + 1 < result.count {
                        result.swapAt(i, i + 1)
                    }
                }
            }
            i += 1
        }
        return result
    }

    /// Enforce a minimum gap between songs of the same artist using a greedy forward-swap heuristic.
    /// Example: minGap=5 means at least 4 other songs must appear between two by the same artist.
    private func spacedByArtistGap(_ songs: [Song], minGap: Int) -> [Song] {
        guard songs.count > 2, minGap > 1 else { return songs }
        var result = songs
        var lastIndexByArtist: [String: Int] = [:]
        var i = 0
        while i < result.count {
            let artist = result[i].artist
            if let last = lastIndexByArtist[artist], i - last < minGap {
                // Need to move this item forward until the gap is satisfied
                var j = max(i + 1, last + minGap)
                var swapped = false
                while j < result.count {
                    let candArtist = result[j].artist
                    // Candidate shouldn't create a new violation at either position
                    let okHere = (lastIndexByArtist[candArtist].map { i - $0 >= minGap } ?? true)
                    let okThere = (lastIndexByArtist[artist].map { j - $0 >= minGap } ?? true)
                    if candArtist != artist && okHere && okThere {
                        result.swapAt(i, j)
                        swapped = true
                        break
                    }
                    j += 1
                }
                // If we couldn't find a good swap, leave as-is for now
            }
            lastIndexByArtist[result[i].artist] = i
            i += 1
        }
        return result
    }

    /// Rotate starting items once per session so the user doesn't start with the same first 10 songs each time.
    private func rotatedForSessionStart(_ songs: [Song]) -> [Song] {
        guard !songs.isEmpty else { return songs }
        // Derive a small offset from the session id to vary the start per session
        let base = abs(reelSessionId.uuidString.hashValue)
        let offset = songs.count > 1 ? base % min(max(10, songs.count / 5), songs.count) : 0
        if offset == 0 { return songs }
        let head = Array(songs[offset...])
        let tail = Array(songs[..<offset])
        return head + tail
    }

    // Preserve the first N items (pinned head) while applying diversity ordering to the tail.
    private func applyOrderingPreservingHead(_ songs: [Song]) -> [Song] {
        guard !songs.isEmpty else { return songs }
        let headCount = max(0, min(pinnedHeadCount, songs.count))
        if headCount == 0 { // no pinning, apply full ordering
            var ordered = distributeByArtistFair(songs)
            ordered = spacedByArtistGap(ordered, minGap: 5)
            ordered = spacedByArtistAlbum(ordered)
            ordered = enforceArtistCap(ordered, cap: 3, scope: 100)
            return ordered
        }
        // Build head in the original pinned order
        var head: [Song] = []
        var seen = Set<UUID>()
        for id in pinnedHeadIds {
            if let s = songs.first(where: { $0.id == id }) {
                head.append(s)
                seen.insert(id)
            }
            if head.count >= headCount { break }
        }
        // Tail is everything else
        let tail = songs.filter { !seen.contains($0.id) }
        var orderedTail = distributeByArtistFair(tail)
        orderedTail = spacedByArtistGap(orderedTail, minGap: 5)
        orderedTail = spacedByArtistAlbum(orderedTail)
        orderedTail = enforceArtistCap(orderedTail, cap: 3, scope: 100)
        return head + orderedTail
    }
}

// Add helper at file end
extension MusicReelsViewModel {
    fileprivate func prunePreparedCaches(around index: Int, window: Int = 5) {
        guard !recommendations.isEmpty else { return }
        let lower = max(0, index - window)
        let upper = min(recommendations.count - 1, index + window)
        let keepIds = Set(recommendations[lower...upper].map { $0.id })
        self.preparedArtwork = self.preparedArtwork.filter { keepIds.contains($0.key) }
        self.preparedAudio = self.preparedAudio.filter { keepIds.contains($0.key) }
    }
}