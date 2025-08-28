import Foundation
import MusicKit

extension AppleMusicService {
    func pause() async throws {
        let player = ApplicationMusicPlayer.shared
        try await player.pause()
    }

    func resume() async throws {
        let player = ApplicationMusicPlayer.shared
        try await player.play()
    }
} 