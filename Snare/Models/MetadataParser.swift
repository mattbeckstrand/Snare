import Foundation

/// Shared helper for extracting values from JSON metadata strings used by
/// UserFavorite, Discovery, and other models that store artwork URLs in a
/// JSONB `item_metadata` / `metadata` column.
enum MetadataParser {
    /// Attempt to extract an artwork URL from a JSON metadata string.
    /// Tries each key in order and returns the first non-empty match.
    static func extractArtworkUrl(
        from jsonString: String?,
        keys: [String] = ["albumArtUrl", "artworkUrl"]
    ) -> String? {
        guard let jsonString,
              let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        for key in keys {
            if let url = json[key] as? String, !url.isEmpty {
                return url
            }
        }
        return nil
    }
}
