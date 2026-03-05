import Foundation

extension SpotifyService {
    func pause() async throws {
        let userToken = await SpotifyAuthService.shared.getAccessToken()
        let appToken = await SpotifyAuthService.shared.getAppAccessToken()
        guard let token = userToken ?? appToken else { return }
        guard let url = URL(string: "https://api.spotify.com/v1/me/player/pause") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 3
        _ = try? await URLSession.shared.data(for: request)
    }

    func resume() async throws {
        let userToken = await SpotifyAuthService.shared.getAccessToken()
        let appToken = await SpotifyAuthService.shared.getAppAccessToken()
        guard let token = userToken ?? appToken else { return }
        guard let url = URL(string: "https://api.spotify.com/v1/me/player/play") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 3
        _ = try? await URLSession.shared.data(for: request)
    }
} 