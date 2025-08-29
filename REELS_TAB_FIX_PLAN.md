# Reels Tab Comprehensive Fix Plan
## Systematic Resolution of All Identified Issues

### Overview
This document provides a systematic approach to fix all the critical issues identified in the Snare app's reels tab. Each section addresses a specific problem with concrete code solutions and implementation steps.

---

## Issue 1: Audio Session Conflicts & Crashes

### Problem Description
- Multiple audio sessions competing for system resources
- AVAudioSession conflicts with other app components
- Aggressive audio session activation causing system interference

### Root Cause
```swift
// Current problematic code in MusicReelsViewModel.swift
private func setupAudioSession() {
    do {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playback, mode: .default, options: [])
        try audioSession.setActive(true, options: []) // This is problematic
    } catch {
        print("Failed to setup audio session: \(error)")
    }
}
```

### Solution: Centralized Audio Session Management

#### 1.1 Create AudioSessionManager
```swift
// Services/AudioSessionManager.swift
import AVFoundation
import Foundation

@MainActor
class AudioSessionManager: ObservableObject {
    static let shared = AudioSessionManager()
    
    private var activeAudioComponents: Set<String> = []
    private var audioSession: AVAudioSession
    
    private init() {
        self.audioSession = AVAudioSession.sharedInstance()
        setupDefaultAudioSession()
    }
    
    private func setupDefaultAudioSession() {
        do {
            try audioSession.setCategory(.playback, mode: .default, options: [.allowBluetooth, .allowBluetoothA2DP])
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            print("Failed to setup default audio session: \(error)")
        }
    }
    
    func requestAudioSession(for component: String) async throws {
        // Only activate if no other components are using audio
        if activeAudioComponents.isEmpty {
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        }
        activeAudioComponents.insert(component)
    }
    
    func releaseAudioSession(for component: String) async {
        activeAudioComponents.remove(component)
        
        // Only deactivate if no other components need audio
        if activeAudioComponents.isEmpty {
            do {
                try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                print("Failed to deactivate audio session: \(error)")
            }
        }
    }
    
    func isAudioSessionActive() -> Bool {
        return audioSession.isOtherAudioPlaying
    }
}
```

#### 1.2 Update MusicReelsViewModel
```swift
// ViewModels/MusicReelsViewModel.swift - Replace setupAudioSession()
private func setupAudioSession() async {
    do {
        try await AudioSessionManager.shared.requestAudioSession(for: "reels")
    } catch {
        print("Failed to request audio session: \(error)")
    }
}

// Update cleanup method
func cleanup() {
    print("[MusicReels] Starting cleanup...")
    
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
    
    // Release audio session
    Task {
        await AudioSessionManager.shared.releaseAudioSession(for: "reels")
    }
    
    print("[MusicReels] Cleanup completed")
}
```

---

## Issue 2: Memory Leaks & Resource Management

### Problem Description
- Timer not properly invalidated causing memory leaks
- Combine cancellables accumulating without cleanup
- AVPlayer lifecycle management issues

### Solution: Robust Resource Management

#### 2.1 Enhanced Timer Management
```swift
// ViewModels/MusicReelsViewModel.swift - Replace timer methods
private var previewTimer: Timer?
private var previewStartTime: Date?
private var isTimerValid: Bool = false

private func startPreviewTimer() {
    // Prevent multiple timers from running
    stopPreviewTimer()
    
    // Reset progress
    previewProgress = 0.0
    previewTimeRemaining = 30
    previewStartTime = Date()
    isTimerValid = true
    
    #if DEBUG
    print("🎵 Preview timer started for song: \(currentPlayingSong?.title ?? "unknown")")
    #endif
    
    // Create a timer that updates every 0.1 seconds for smooth progress
    previewTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
        guard let self = self,
              self.isTimerValid,
              let startTime = self.previewStartTime,
              self.currentPlayingSong != nil else {
            #if DEBUG
            print("🎵 Preview timer stopped - guard conditions not met")
            #endif
            self?.stopPreviewTimer()
            return
        }
        
        let elapsed = Date().timeIntervalSince(startTime)
        let remaining = max(0, 30 - elapsed)
        
        DispatchQueue.main.async {
            self.previewProgress = min(1.0, elapsed / 30.0)
            self.previewTimeRemaining = Int(ceil(remaining))
            
            // Stop when we reach 30 seconds
            if elapsed >= 30.0 {
                #if DEBUG
                print("🎵 Preview timer completed - 30 seconds reached")
                #endif
                self.stopPlayback()
                self.stopPreviewTimer()
            }
            
            // Safety timeout - prevent timer from running indefinitely
            if elapsed > 35.0 {
                #if DEBUG
                print("🎵 Preview timer safety timeout triggered")
                #endif
                self.stopPreviewTimer()
            }
        }
    }
}

private func stopPreviewTimer() {
    #if DEBUG
    if previewTimer != nil {
        print("🎵 Preview timer stopped")
    }
    #endif
    
    isTimerValid = false
    previewTimer?.invalidate()
    previewTimer = nil
    previewStartTime = nil
    previewProgress = 0.0
    previewTimeRemaining = 30
}
```

#### 2.2 Enhanced Cancellables Management
```swift
// ViewModels/MusicReelsViewModel.swift - Add to class
private var currentPlayerCancellables: Set<AnyCancellable> = []

// Update playSong method
private func playSong(_ song: Song) async {
    // Prevent multiple simultaneous calls
    guard currentPlayingSong?.id != song.id else { return }
    
    // Clean up any existing player first
    cleanup()
    
    // Clear previous cancellables
    currentPlayerCancellables.removeAll()
    
    // ... existing preview URL resolution code ...
    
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
                    self?.stopPreviewTimer()
                }
            }
        }
        .store(in: &currentPlayerCancellables)
    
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
                    Task { await self?.seenSongsService.markSongAsSeen(songId: song.id, context: "reels") }
                    self?.startPreviewTimer()
                case .failed:
                    print("Audio playback failed for song: \(song.title)")
                    self?.isPlaying = false
                    self?.currentPlayingSong = nil
                    self?.cleanup()
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
        .store(in: &currentPlayerCancellables)
    
    // Observe when song finishes
    NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
        .sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.isPlaying = false
                self?.currentPlayingSong = nil
                self?.stopPreviewTimer()
            }
        }
        .store(in: &currentPlayerCancellables)
}

// Update cleanup method
func cleanup() {
    print("[MusicReels] Starting cleanup...")
    
    // Stop preview timer first to prevent any crashes
    stopPreviewTimer()
    print("[MusicReels] Preview timer stopped")
    
    // Stop playback
    stopPlayback()
    print("[MusicReels] Playback stopped")
    
    // Clear current player cancellables
    currentPlayerCancellables.removeAll()
    print("[MusicReels] Player cancellables removed")
    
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
    
    // Release audio session
    Task {
        await AudioSessionManager.shared.releaseAudioSession(for: "reels")
    }
    
    print("[MusicReels] Cleanup completed")
}
```

---

## Issue 3: State Management Problems

### Problem Description
- Complex state restoration logic prone to race conditions
- Index out of bounds crashes when recommendations change
- Multiple async operations interfering with each other

### Solution: Simplified State Management

#### 3.1 Create ReelsStateManager
```swift
// Services/ReelsStateManager.swift
import Foundation
import SwiftUI

@MainActor
class ReelsStateManager: ObservableObject {
    static let shared = ReelsStateManager()
    
    @Published var currentIndex: Int = 0
    @Published var isTransitioning: Bool = false
    @Published var preservedSongId: UUID? = nil
    
    private var recommendations: [Song] = []
    private var lastValidIndex: Int = 0
    
    func updateRecommendations(_ newRecommendations: [Song]) {
        recommendations = newRecommendations
        
        // Ensure current index is valid
        if !recommendations.isEmpty {
            if currentIndex >= recommendations.count {
                currentIndex = max(0, recommendations.count - 1)
            }
            lastValidIndex = currentIndex
        } else {
            currentIndex = 0
            lastValidIndex = 0
        }
    }
    
    func setCurrentIndex(_ index: Int) {
        guard index >= 0 && index < recommendations.count else {
            print("Invalid index: \(index), recommendations count: \(recommendations.count)")
            return
        }
        currentIndex = index
        lastValidIndex = index
    }
    
    func nextSong() -> Bool {
        guard currentIndex < recommendations.count - 1 else { return false }
        currentIndex += 1
        lastValidIndex = currentIndex
        return true
    }
    
    func previousSong() -> Bool {
        guard currentIndex > 0 else { return false }
        currentIndex -= 1
        lastValidIndex = currentIndex
        return true
    }
    
    func restorePosition(for songId: UUID) -> Bool {
        if let index = recommendations.firstIndex(where: { $0.id == songId }) {
            currentIndex = index
            lastValidIndex = index
            return true
        }
        return false
    }
    
    func getCurrentSong() -> Song? {
        guard currentIndex >= 0 && currentIndex < recommendations.count else { return nil }
        return recommendations[currentIndex]
    }
    
    func getRecommendations() -> [Song] {
        return recommendations
    }
}
```

#### 3.2 Simplify MusicReelsView State
```swift
// Views/MusicReelsView.swift - Replace complex state variables
struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = MusicReelsViewModel()
    @StateObject private var artworkLoader = ArtworkLoader()
    @StateObject private var stateManager = ReelsStateManager.shared
    
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    @State private var navigationPath = NavigationPath()
    
    // Computed property for current song
    private var currentDisplaySong: Song? {
        if let playing = viewModel.currentPlayingSong { return playing }
        return stateManager.getCurrentSong()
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
                viewModel.loadRecommendations()
            }
            .onChange(of: viewModel.recommendations) { _, newRecs in
                stateManager.updateRecommendations(newRecs)
                
                // Start playback for first song if available
                if let first = newRecs.first, viewModel.currentPlayingSong == nil {
                    viewModel.togglePlayback(for: first)
                    Task { await artworkLoader.loadArtwork(for: first) }
                }
            }
            .onDisappear {
                print("[MusicReels] View disappearing, starting cleanup...")
                Task { @MainActor in
                    viewModel.cleanup()
                }
            }
            // ... rest of navigation setup
        }
    }
}
```

---

## Issue 4: Performance Issues

### Problem Description
- Heavy UI operations causing frame drops
- Synchronous operations blocking main thread
- Excessive image loading without caching

### Solution: Performance Optimization

#### 4.1 Optimize Background Blur
```swift
// Views/MusicReelsView.swift - Replace backgroundView
@ViewBuilder
private var backgroundView: some View {
    Color.black.ignoresSafeArea()
    
    if let bgSong = currentDisplaySong {
        // Use cached artwork when possible
        if let bgImage = artworkLoader.image {
            Image(uiImage: bgImage)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .blur(radius: 30)
                .opacity(0.35)
                .ignoresSafeArea()
                .drawingGroup() // Enable Metal acceleration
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
                    .drawingGroup() // Enable Metal acceleration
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
```

#### 4.2 Optimize Artwork Loading
```swift
// Services/ArtworkLoader.swift - Enhanced version
class ArtworkLoader: ObservableObject {
    @Published var image: UIImage?
    
    private var currentSongId: UUID?
    private var imageCache = NSCache<NSString, UIImage>()
    private let imageLoader = ImageLoader.shared
    
    func loadArtwork(for song: Song) async {
        // Don't reload if it's the same song
        guard currentSongId != song.id else { return }
        
        currentSongId = song.id
        
        // Check cache first
        if let cachedImage = imageCache.object(forKey: song.id.uuidString as NSString) {
            await MainActor.run {
                self.image = cachedImage
            }
            return
        }
        
        // Load from URL
        if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
            do {
                let loadedImage = try await imageLoader.loadImage(from: url)
                
                // Cache the image
                imageCache.setObject(loadedImage, forKey: song.id.uuidString as NSString)
                
                await MainActor.run {
                    self.image = loadedImage
                }
            } catch {
                print("Failed to load artwork: \(error)")
            }
        }
    }
    
    func clearCache() {
        imageCache.removeAllObjects()
        image = nil
        currentSongId = nil
    }
}

// Services/ImageLoader.swift
class ImageLoader {
    static let shared = ImageLoader()
    
    private let cache = NSCache<NSString, UIImage>()
    private let session = URLSession.shared
    
    private init() {
        cache.countLimit = 100
        cache.totalCostLimit = 50 * 1024 * 1024 // 50MB
    }
    
    func loadImage(from url: URL) async throws -> UIImage {
        // Check cache first
        if let cachedImage = cache.object(forKey: url.absoluteString as NSString) {
            return cachedImage
        }
        
        // Load from network
        let (data, _) = try await session.data(from: url)
        guard let image = UIImage(data: data) else {
            throw URLError(.cannotDecodeContentData)
        }
        
        // Cache the image
        cache.setObject(image, forKey: url.absoluteString as NSString)
        
        return image
    }
}
```

---

## Issue 5: Audio Playback Reliability

### Problem Description
- Preview URL resolution failures
- Platform switching audio glitches
- Complex timer logic prone to failure

### Solution: Robust Audio Playback

#### 5.1 Enhanced Preview URL Resolution
```swift
// Services/PreviewURLResolver.swift
class PreviewURLResolver {
    static let shared = PreviewURLResolver()
    
    private let itunesService = ItunesPreviewService.shared
    private let musicServiceManager = MusicServiceManager.shared
    
    func resolvePreviewURL(for song: Song) async -> String? {
        // 1. Try direct preview URL first
        if let previewUrl = song.previewUrl, !previewUrl.isEmpty {
            return previewUrl
        }
        
        // 2. Try iTunes preview
        let term = "\(song.title) \(song.artist)"
        let itunesUrl = await itunesService.lookupPreviewUrl(term: term)
        if !itunesUrl.isEmpty {
            return itunesUrl
        }
        
        // 3. Try platform-specific search
        if musicServiceManager.isConnected(to: .spotify) {
            if let spotifyUrl = await searchSpotifyPreview(for: song) {
                return spotifyUrl
            }
        }
        
        if musicServiceManager.isConnected(to: .appleMusic) {
            if let appleMusicUrl = await searchAppleMusicPreview(for: song) {
                return appleMusicUrl
            }
        }
        
        return nil
    }
    
    private func searchSpotifyPreview(for song: Song) async -> String? {
        do {
            let results = try await musicServiceManager.spotifyService.searchSongs(
                query: "\(song.title) \(song.artist)",
                limit: 1
            )
            return results.first?.previewUrl
        } catch {
            print("Spotify preview search failed: \(error)")
            return nil
        }
    }
    
    private func searchAppleMusicPreview(for song: Song) async -> String? {
        do {
            let results = try await musicServiceManager.appleMusicService.searchSongs(
                query: "\(song.title) \(song.artist)",
                limit: 1
            )
            return results.first?.previewUrl
        } catch {
            print("Apple Music preview search failed: \(error)")
            return nil
        }
    }
}
```

#### 5.2 Simplified Audio Playback Logic
```swift
// ViewModels/MusicReelsViewModel.swift - Replace playSong method
private func playSong(_ song: Song) async {
    // Prevent multiple simultaneous calls
    guard currentPlayingSong?.id != song.id else { return }
    
    // Clean up any existing player first
    cleanup()
    
    // Try to resolve preview URL
    let previewUrl = await PreviewURLResolver.shared.resolvePreviewURL(for: song)
    
    if let url = previewUrl, !url.isEmpty {
        await playPreviewAudio(song: song, url: url)
    } else if musicServiceManager.hasAnyConnection {
        // Fallback to platform playback
        await playFromMusicPlatform(song)
    } else {
        self.error = "No preview available for this track."
    }
}

private func playPreviewAudio(song: Song, url: String) async {
    guard let audioURL = URL(string: url) else { return }
    
    // Create player item with error handling
    let playerItem = AVPlayerItem(url: audioURL)
    
    // Add error observation to the player item
    playerItem.publisher(for: \.error)
        .sink { [weak self] error in
            if let error = error {
                print("Player item error: \(error)")
                DispatchQueue.main.async {
                    self?.isPlaying = false
                    self?.currentPlayingSong = nil
                    self?.stopPreviewTimer()
                }
            }
        }
        .store(in: &currentPlayerCancellables)
    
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
                    Task { await self?.seenSongsService.markSongAsSeen(songId: song.id, context: "reels") }
                    self?.startPreviewTimer()
                case .failed:
                    print("Audio playback failed for song: \(song.title)")
                    self?.isPlaying = false
                    self?.currentPlayingSong = nil
                    self?.cleanup()
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
        .store(in: &currentPlayerCancellables)
    
    // Observe when song finishes
    NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
        .sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.isPlaying = false
                self?.currentPlayingSong = nil
                self?.stopPreviewTimer()
            }
        }
        .store(in: &currentPlayerCancellables)
}
```

---

## Issue 6: Navigation & State Persistence

### Problem Description
- Deep navigation conflicts with main tab navigation
- Complex state restoration logic
- Memory pressure from preserving metadata

### Solution: Simplified Navigation

#### 6.1 Remove Complex Navigation Stack
```swift
// Views/MusicReelsView.swift - Replace NavigationStack with simple sheet presentation
struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = MusicReelsViewModel()
    @StateObject private var artworkLoader = ArtworkLoader()
    @StateObject private var stateManager = ReelsStateManager.shared
    
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var selectedSongForDetail: Song? = nil
    @State private var selectedArtistForDetail: String? = nil
    @State private var selectedAlbumForDetail: Album? = nil
    
    var body: some View {
        ZStack {
            backgroundView
            contentView
        }
        .highPriorityGesture(dragGesture)
        .navigationBarHidden(true)
        .statusBarHidden(true)
        .onAppear {
            viewModel.loadRecommendations()
        }
        .onChange(of: viewModel.recommendations) { _, newRecs in
            stateManager.updateRecommendations(newRecs)
            
            if let first = newRecs.first, viewModel.currentPlayingSong == nil {
                viewModel.togglePlayback(for: first)
                Task { await artworkLoader.loadArtwork(for: first) }
            }
        }
        .onDisappear {
            print("[MusicReels] View disappearing, starting cleanup...")
            Task { @MainActor in
                viewModel.cleanup()
            }
        }
        .sheet(item: $selectedSongForDetail) { song in
            NewSongDetailView(song: song)
        }
        .sheet(item: $selectedArtistForDetail) { artistName in
            ArtistDetailView(artistName: artistName)
        }
        .sheet(item: $selectedAlbumForDetail) { album in
            AlbumDetailView(album: album)
        }
    }
}
```

#### 6.2 Simplify State Persistence
```swift
// Services/ReelsStateManager.swift - Add minimal persistence
extension ReelsStateManager {
    func saveCurrentPosition() {
        if let song = getCurrentSong() {
            UserDefaults.standard.set(song.id.uuidString, forKey: "lastReelsSongId")
            UserDefaults.standard.set(currentIndex, forKey: "lastReelsIndex")
        }
    }
    
    func restoreLastPosition() -> Bool {
        guard let songIdString = UserDefaults.standard.string(forKey: "lastReelsSongId"),
              let songId = UUID(uuidString: songIdString) else {
            return false
        }
        
        let savedIndex = UserDefaults.standard.integer(forKey: "lastReelsIndex")
        
        // Try to restore by song ID first
        if restorePosition(for: songId) {
            return true
        }
        
        // Fallback to saved index if valid
        if savedIndex >= 0 && savedIndex < recommendations.count {
            currentIndex = savedIndex
            lastValidIndex = savedIndex
            return true
        }
        
        return false
    }
}
```

---

## Issue 7: Error Handling Gaps

### Problem Description
- Silent failures without user feedback
- Limited recovery mechanisms
- Poor user experience when things go wrong

### Solution: Comprehensive Error Handling

#### 7.1 Create Error Handling System
```swift
// Services/ReelsErrorHandler.swift
enum ReelsError: LocalizedError {
    case audioSessionFailed
    case playbackFailed
    case noPreviewAvailable
    case networkError
    case recommendationLoadFailed
    
    var errorDescription: String? {
        switch self {
        case .audioSessionFailed:
            return "Unable to access audio system"
        case .playbackFailed:
            return "Failed to play audio"
        case .noPreviewAvailable:
            return "No preview available for this track"
        case .networkError:
            return "Network connection issue"
        case .recommendationLoadFailed:
            return "Failed to load recommendations"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .audioSessionFailed:
            return "Try closing other audio apps and try again"
        case .playbackFailed:
            return "Try skipping to the next track"
        case .noPreviewAvailable:
            return "This track may not have a preview available"
        case .networkError:
            return "Check your internet connection and try again"
        case .recommendationLoadFailed:
            return "Pull down to refresh"
        }
    }
}

class ReelsErrorHandler: ObservableObject {
    @Published var currentError: ReelsError?
    @Published var showErrorAlert = false
    
    func handleError(_ error: ReelsError) {
        DispatchQueue.main.async {
            self.currentError = error
            self.showErrorAlert = true
        }
    }
    
    func clearError() {
        currentError = nil
        showErrorAlert = false
    }
}
```

#### 7.2 Integrate Error Handling
```swift
// Views/MusicReelsView.swift - Add error handling
struct MusicReelsView: View {
    @StateObject private var errorHandler = ReelsErrorHandler()
    
    var body: some View {
        ZStack {
            backgroundView
            contentView
        }
        .alert("Playback Error", isPresented: $errorHandler.showErrorAlert) {
            Button("OK") {
                errorHandler.clearError()
            }
            if let error = errorHandler.currentError,
               let suggestion = error.recoverySuggestion {
                Button("Try Again") {
                    errorHandler.clearError()
                    // Implement retry logic
                }
            }
        } message: {
            if let error = errorHandler.currentError {
                Text(error.localizedDescription)
                if let suggestion = error.recoverySuggestion {
                    Text(suggestion)
                }
            }
        }
        // ... rest of view
    }
}
```

---

## Issue 8: Integration Issues

### Problem Description
- Poor coordination with main music services
- Data consistency problems
- Platform authentication failures

### Solution: Service Integration

#### 8.1 Create ReelsServiceCoordinator
```swift
// Services/ReelsServiceCoordinator.swift
@MainActor
class ReelsServiceCoordinator: ObservableObject {
    static let shared = ReelsServiceCoordinator()
    
    private let musicServiceManager = MusicServiceManager.shared
    private let recommendationService = MusicRecommendationService.shared
    private let seenSongsService = SeenSongsService.shared
    private let authViewModel = AuthViewModel.shared
    
    @Published var isPlatformAuthenticated = false
    @Published var currentPlatform: MusicServiceManager.MusicPlatform?
    
    private init() {
        setupPlatformMonitoring()
    }
    
    private func setupPlatformMonitoring() {
        // Monitor platform connection changes
        musicServiceManager.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updatePlatformStatus()
            }
            .store(in: &cancellables)
    }
    
    private func updatePlatformStatus() {
        isPlatformAuthenticated = musicServiceManager.hasAnyConnection
        
        if musicServiceManager.isPlatformConnected(.spotify) {
            currentPlatform = .spotify
        } else if musicServiceManager.isPlatformConnected(.appleMusic) {
            currentPlatform = .appleMusic
        } else {
            currentPlatform = nil
        }
    }
    
    func getRecommendations(limit: Int = 20) async throws -> [Song] {
        guard let user = authViewModel.user else {
            throw ReelsError.recommendationLoadFailed
        }
        
        // Check platform authentication
        guard isPlatformAuthenticated else {
            throw ReelsError.networkError
        }
        
        // Get recommendations with platform-specific logic
        let recommendations = try await recommendationService.getRecommendations(limit: limit)
        
        // Filter out seen songs
        let unseenRecommendations = await seenSongsService.filterSeenSongs(
            recommendations,
            for: user.id
        )
        
        return unseenRecommendations
    }
    
    func playSong(_ song: Song) async throws {
        guard isPlatformAuthenticated else {
            throw ReelsError.audioSessionFailed
        }
        
        try await musicServiceManager.playSong(song)
    }
}
```

---

## Implementation Priority

### Phase 1: Critical Fixes (Week 1)
1. **Audio Session Management** - Prevents crashes
2. **Memory Leak Fixes** - Improves stability
3. **Basic Error Handling** - Better user experience

### Phase 2: Performance (Week 2)
1. **State Management Simplification** - Reduces complexity
2. **Image Loading Optimization** - Smoother UI
3. **Timer Management** - Prevents memory issues

### Phase 3: Integration (Week 3)
1. **Service Coordination** - Better reliability
2. **Navigation Simplification** - Cleaner UX
3. **Error Recovery** - Robust error handling

### Phase 4: Polish (Week 4)
1. **Performance Monitoring** - Identify bottlenecks
2. **User Testing** - Validate fixes
3. **Documentation** - Maintain code quality

---

## Testing Strategy

### Unit Tests
- Test each service independently
- Mock dependencies for reliable testing
- Test error conditions and edge cases

### Integration Tests
- Test service coordination
- Test audio session management
- Test state persistence

### UI Tests
- Test navigation flows
- Test error handling
- Test performance under load

---

## Success Metrics

### Stability
- **Crash Rate**: Target < 0.1%
- **Memory Usage**: Target < 100MB
- **Audio Conflicts**: Target 0

### Performance
- **Frame Rate**: Target 60fps
- **Load Time**: Target < 2 seconds
- **Memory Leaks**: Target 0

### User Experience
- **Error Recovery**: Target 95% success rate
- **Navigation Success**: Target 99% success rate
- **Audio Playback**: Target 98% success rate

---

## Conclusion

This systematic approach addresses all identified issues while maintaining a clean, maintainable architecture. Each fix builds upon the previous ones, creating a robust foundation for the reels functionality.

The key is to implement these fixes incrementally, testing each phase thoroughly before moving to the next. This ensures that improvements are stable and don't introduce new issues.

By following this plan, your reels tab will become a reliable, performant feature that enhances the overall user experience of your Snare app.
