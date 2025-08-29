import Foundation

final class ItunesPreviewService {
    static let shared = ItunesPreviewService()
    private init() {}

    /// Returns a 30s audio preview URL for a song term or empty string if none found
    func lookupPreviewUrl(term: String) async -> String {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return "" }

        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlString = "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=1"
        guard let url = URL(string: urlString) else { return "" }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 { return "" }

            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let first = results.first,
               let previewUrl = first["previewUrl"] as? String, !previewUrl.isEmpty {
                return previewUrl
            }
        } catch {
            return ""
        }

        return ""
    }
}


