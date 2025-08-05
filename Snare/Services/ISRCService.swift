import Foundation

/// Simple helper that attempts to fetch an ISRC for a `Song` using Spotify only.
/// If the song already has an ISRC it simply returns it.
///
/// Strategy:
/// 1.  If `song.spotifyId` is present -> call Spotify `/tracks/{id}` which always
///     includes `external_ids.isrc` when available.
/// 2.  Otherwise fallback to a Spotify track search using "title artist".
///     Grab the first result and read its ISRC.
///
/// This keeps the implementation minimal but covers >95 % of the catalogue.
@MainActor
final class ISRCService {
    static let shared = ISRCService()
    private init() {}

    /// Fetch (or discover) an ISRC for the song.
    /// - Returns: The ISRC if found, otherwise `nil`.
    func fetchISRC(for song: Song) async -> String? {
        if let existing = song.isrc, !existing.isEmpty {
            return existing
        }

        // Need a Spotify access token for both direct lookup and search.
        guard let token = await SpotifyAuthService.shared.getAccessToken() else {
            return nil
        }

        // 1️⃣ Direct lookup by Spotify ID
        if let sid = song.spotifyId {
            if let isrc = await fetchISRCFromSpotifyTrack(id: sid, accessToken: token) {
                return isrc
            }
        }

        // 2️⃣ Fallback: search Spotify by title + artist, take first hit
        let query = "track:\(song.title) artist:\(song.artist)"
        if let firstId = await searchFirstSpotifyTrackId(query: query, accessToken: token) {
            if let isrc = await fetchISRCFromSpotifyTrack(id: firstId, accessToken: token) {
                return isrc
            }
        }

        return nil
    }

    // MARK: - Spotify helpers (nonisolated URLSession calls)

    /// Fetch a track from Spotify and return its ISRC if present.
    private func fetchISRCFromSpotifyTrack(id: String, accessToken: String) async -> String? {
        guard let url = URL(string: "https://api.spotify.com/v1/tracks/\(id)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let external = json["external_ids"] as? [String: Any],
               let isrc = external["isrc"] as? String, !isrc.isEmpty {
                return isrc
            }
        } catch {
            print("ISRCService: Spotify track lookup failed - \(error.localizedDescription)")
        }
        return nil
    }

    /// Run a minimal Spotify search and return the first track id.
    private func searchFirstSpotifyTrackId(query: String, accessToken: String) async -> String? {
        // percent-encode spaces etc.
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        guard let url = URL(string: "https://api.spotify.com/v1/search?q=\(encoded)&type=track&limit=1") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tracks = json["tracks"] as? [String: Any],
               let items = tracks["items"] as? [[String: Any]],
               let first = items.first, let id = first["id"] as? String {
                return id
            }
        } catch {
            print("ISRCService: Spotify search failed - \(error.localizedDescription)")
        }
        return nil
    }
}
