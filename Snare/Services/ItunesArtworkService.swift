// Snare/Services/ItunesArtworkService.swift
import Foundation

final class ItunesArtworkService {
    static let shared = ItunesArtworkService()
    private init() {}

    /// Returns a 300×300 artwork URL or empty string
    func lookup(term: String, entity: String = "album") async -> String {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return "" }

        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=\(entity)&limit=1"
        guard let url = URL(string: urlString) else { return "" }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let art100 = first["artworkUrl100"] as? String {
                return art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
            }
        } catch {
            print("❌ iTunes lookup failed: \(error)")
        }
        return ""
    }
}