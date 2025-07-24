// Snare/Services/ItunesArtworkService.swift
import Foundation

final class ItunesArtworkService {
    static let shared = ItunesArtworkService()
    private init() {}

    /// Returns a 300×300 artwork URL or empty string
    func lookup(term: String, entity: String = "album") async -> String {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { 
            print("❌ [ItunesArtworkService] Empty or invalid query: '\(term)'")
            return "" 
        }

        let urlString = "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=\(entity)&limit=1"
        guard let url = URL(string: urlString) else { 
            print("❌ [ItunesArtworkService] Invalid URL: \(urlString)")
            return "" 
        }

        print("🔍 [ItunesArtworkService] Searching for '\(query)' (entity: \(entity))")
        print("🔍 [ItunesArtworkService] URL: \(urlString)")

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("📡 [ItunesArtworkService] HTTP Status: \(httpResponse.statusCode)")
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]] {
                print("📊 [ItunesArtworkService] Found \(results.count) results")
                
                if let first = results.first,
                   let art100 = first["artworkUrl100"] as? String {
                    let highResUrl = art100.replacingOccurrences(of: "100x100bb.jpg", with: "300x300bb.jpg")
                    print("✅ [ItunesArtworkService] Found artwork: \(highResUrl)")
                    return highResUrl
                } else {
                    print("❌ [ItunesArtworkService] No artwork URL in first result")
                }
            } else {
                print("❌ [ItunesArtworkService] Invalid JSON response or no results")
            }
        } catch {
            print("❌ [ItunesArtworkService] Network error: \(error.localizedDescription)")
        }
        return ""
    }
}