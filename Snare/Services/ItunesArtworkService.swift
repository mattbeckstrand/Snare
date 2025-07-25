// Snare/Services/ItunesArtworkService.swift
import Foundation

final class ItunesArtworkService {
    static let shared = ItunesArtworkService()
    private init() {}

    /// Returns a 300×300 artwork URL or empty string
    func lookup(term: String, entity: String = "album") async -> String {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return ""
        }
        
        let urlString = "https://itunes.apple.com/search?term=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")&entity=\(entity)&limit=1"
        guard let url = URL(string: urlString) else {
            return ""
        }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            if let httpResponse = response as? HTTPURLResponse {
                guard httpResponse.statusCode == 200 else { return "" }
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]] {
                
                if let firstResult = results.first,
                   let artworkUrl = firstResult["artworkUrl100"] as? String {
                    let highResUrl = artworkUrl.replacingOccurrences(of: "100x100", with: "600x600")
                    return highResUrl
                }
            }
        } catch {
            // Only log critical network errors in DEBUG builds
            #if DEBUG
            print("❌ [ItunesArtworkService] Network error: \(error.localizedDescription)")
            #endif
        }
        
        return ""
    }
}