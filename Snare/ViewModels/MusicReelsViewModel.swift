import SwiftUI
import AVFoundation
import Combine

@MainActor
class MusicReelsViewModel: ObservableObject {
    @Published var recommendations: [Song] = []
    @Published var isLoading = false
    @Published var currentPlayingSong: Song? = nil
    @Published var isPlaying = false
    @Published var error: String? = nil
    
    private var audioPlayer: AVPlayer?
    private var cancellables = Set<AnyCancellable>()
    private let musicServiceManager = MusicServiceManager.shared
    private let musicService = MusicService.shared
    private let recommendationService = MusicRecommendationService.shared
    
    init() {
        setupAudioSession()
    }
    
    deinit {
        // In deinit, we need to clean up directly since we can't call @MainActor methods
        // Just set the properties to nil to avoid memory leaks
        audioPlayer?.pause()
        audioPlayer?.replaceCurrentItem(with: nil)
        audioPlayer = nil
        cancellables.removeAll()
    }
    
    // MARK: - Public Methods
    
    func loadRecommendations() {
        Task {
            await fetchRecommendations()
        }
    }
    
    func refreshRecommendations() {
        Task {
            await fetchRecommendations()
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
            playSong(song)
        }
    }
    
    func onSongChanged(to index: Int) {
        guard index < recommendations.count else { return }
        let newSong = recommendations[index]
        
        // Prevent rapid successive calls
        guard currentPlayingSong?.id != newSong.id else { return }
        
        // Stop current playback
        stopPlayback()
        
        // Small delay to ensure smooth transition and prevent initialization conflicts
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.playSong(newSong)
        }
    }
    
    func addToLibrary(_ song: Song) async {
        do {
            // Store the song in our database first
            try await musicService.storeSong(song)
            
            // Try to add to connected music platforms
            if musicServiceManager.isConnected(to: .spotify) {
                try await addToSpotifyLibrary(song)
            }
            
            if musicServiceManager.isConnected(to: .appleMusic) {
                try await addToAppleMusicLibrary(song)
            }
            
        } catch {
            print("Error adding song to library: \(error)")
            self.error = "Failed to add song to library"
        }
    }
    
    func cleanup() {
        stopPlayback()
        
        // Remove all observers before setting to nil
        cancellables.removeAll()
        
        // Ensure player is properly deallocated
        audioPlayer?.replaceCurrentItem(with: nil)
        audioPlayer = nil
    }
    
    // MARK: - Private Methods
    
    private func setupAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, options: [])
            try audioSession.setActive(true, options: [])
        } catch {
            print("Failed to setup audio session: \(error)")
            // Don't fail completely, just log the error
        }
    }
    
    private func fetchRecommendations() async {
        isLoading = true
        error = nil
        
        do {
            let songs = try await recommendationService.getRecommendations(limit: 20)
            recommendations = songs
        } catch {
            self.error = "Failed to load recommendations: \(error.localizedDescription)"
            print("Error fetching recommendations: \(error)")
        }
        
        isLoading = false
    }
    

    
    private func playSong(_ song: Song) {
        // Prevent multiple simultaneous calls
        guard currentPlayingSong?.id != song.id else { return }
        
        // Clean up any existing player first
        cleanup()
        
        guard let previewUrl = song.previewUrl, !previewUrl.isEmpty else {
            // If no preview URL, try to play from the music platform
            Task {
                await playFromMusicPlatform(song)
            }
            return
        }
        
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
                    }
                }
            }
            .store(in: &cancellables)
        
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
                                            case .failed:
                            print("Audio playback failed for song: \(song.title)")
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
        
        // Observe when song finishes
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.isPlaying = false
                    self?.currentPlayingSong = nil
                }
            }
            .store(in: &cancellables)
        
        // Set up 30-second preview timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 30.0) { [weak self] in
            guard let self = self,
                  self.currentPlayingSong?.id == song.id,
                  self.isPlaying else { return }
            
            // Stop playback after 30 seconds for preview
            self.stopPlayback()
        }
    }
    
    private func playFromMusicPlatform(_ song: Song) async {
        do {
            try await musicServiceManager.playSong(song)
            currentPlayingSong = song
            isPlaying = true
        } catch {
            print("Failed to play song from music platform: \(error)")
            self.error = "Failed to play song"
        }
    }
    
    func pausePlayback() {
        // Pause local preview player if active
        audioPlayer?.pause()
        isPlaying = false
        // Also pause any active platform playback
        if currentPlayingSong != nil {
            Task { [weak self] in
                _ = try? await self?.musicServiceManager.pausePlayback()
            }
        }
    }
    
    func resumePlayback() {
        // Resume local preview player if available
        if let player = audioPlayer {
            player.play()
            isPlaying = true
            return
        }
        // Otherwise, resume via platform by attempting to play the current song again
        if let song = currentPlayingSong {
            Task { [weak self] in
                do {
                    try await self?.musicServiceManager.resumePlayback()
                    await MainActor.run { self?.isPlaying = true }
                } catch {
                }
            }
        }
    }
    
    private func stopPlayback() {
        audioPlayer?.pause()
        audioPlayer?.replaceCurrentItem(with: nil)
        isPlaying = false
        currentPlayingSong = nil
    }
    
    private func addToSpotifyLibrary(_ song: Song) async throws {
        guard let spotifyId = song.spotifyId, !spotifyId.isEmpty else { return }
        
        try await musicServiceManager.spotifyService.addTrackToLibrary(trackId: spotifyId)
    }
    
    private func addToAppleMusicLibrary(_ song: Song) async throws {
        guard let appleMusicId = song.appleMusicId, !appleMusicId.isEmpty else { return }
        
        try await musicServiceManager.appleMusicService.addTrackToLibrary(trackId: appleMusicId)
    }
}


