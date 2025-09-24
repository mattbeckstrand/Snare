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
            // Silent failure for production
        }
        
        return ""
    }

    /// Returns a sized artwork URL selected from multiple results by preferred artist match; empty string if none
    func lookup(term: String, entity: String = "album", expectedArtist: String?, limit: Int = 10) async -> String {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { 
            print("ARTWORK DEBUG · iTunes lookup: empty query for entity=\(entity)")
            return "" 
        }

        var components = URLComponents(string: "https://itunes.apple.com/search")
        var items: [URLQueryItem] = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: String(max(1, min(limit, 25))))
        ]
        components?.queryItems = items
        guard let url = components?.url else { 
            print("ARTWORK DEBUG · iTunes lookup: failed to build URL for term='\(query)' entity=\(entity)")
            return "" 
        }

        print("ARTWORK DEBUG · iTunes lookup START: term='\(query)' entity=\(entity) expected='\(expectedArtist ?? "<nil>")' url=\(url.absoluteString)")

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                print("ARTWORK DEBUG · iTunes lookup HTTP status=\(httpResponse.statusCode) for term='\(query)')");
                return ""
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]], !results.isEmpty else {
                print("ARTWORK DEBUG · iTunes lookup: 0 results for term='\(query)' entity=\(entity)")
                return ""
            }

            print("ARTWORK DEBUG · iTunes lookup: resultsCount=\(results.count) for term='\(query)')")

            let normalize: (String) -> String = { str in
                let lowered = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let collapsed = lowered.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                return collapsed
            }

            if let expected = expectedArtist, !expected.isEmpty {
                let target = normalize(expected)
                // Log top 5 candidates for debugging
                for (idx, row) in results.prefix(5).enumerated() {
                    let rArtist = (row["artistName"] as? String) ?? "<none>"
                    let rCollArtist = (row["collectionArtistName"] as? String) ?? "<none>"
                    let rAlbum = (row["collectionName"] as? String) ?? (row["trackName"] as? String) ?? "<none>"
                    print("ARTWORK DEBUG · candidate[\(idx)]: artist='\(rArtist)' collArtist='\(rCollArtist)' album/track='\(rAlbum)'")
                }

                if let matched = results.first(where: { row in
                    if let rowArtist = row["artistName"] as? String {
                        return normalize(rowArtist) == target
                    }
                    return false
                }), let artworkUrl = matched["artworkUrl100"] as? String {
                    let chosenArtist = (matched["artistName"] as? String) ?? "<unknown>"
                    print("ARTWORK DEBUG · matched expected artist: '" + chosenArtist + "' for expected='" + expected + "'")
                    return artworkUrl.replacingOccurrences(of: "100x100", with: "600x600")
                }
            }

            // Fallback to first
            if let artworkUrl = results.first?["artworkUrl100"] as? String {
                let chosenArtist = (results.first?["artistName"] as? String) ?? "<unknown>"
                print("ARTWORK DEBUG · no exact artist match, falling back to first result artist='\(chosenArtist)'")
                return artworkUrl.replacingOccurrences(of: "100x100", with: "600x600")
            }
        } catch {
            // Silent failure for production
            print("ARTWORK DEBUG · iTunes lookup error: \(error.localizedDescription) term='\(query)'")
        }

        return ""
    }
}