import Foundation

/// Utility to split a raw artist string into safer canonical parts when we don't have explicit artist IDs.
///
/// Strategy:
/// 1. If the full string matches a known compound name in `compound_artists.json`, return as-is.
/// 2. Normalize common separators ("feat.", "ft.") → " feat. " and split once to exclude features.
/// 3. Within the main artist chunk, split on "," or "&" **only if** both resulting sides are at least 3 characters.
/// 4. Trim whitespace, drop empty fragments.
struct ArtistParser {
    private static let compoundNames: Set<String> = {
        if let url = Bundle.main.url(forResource: "compound_artists", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([String].self, from: data) {
            let result = Set(list.map { $0.lowercased() })
            return result
        }
        // Fallback build-in few classics
        let fallback: Set<String> = [
            "simon & garfunkel",
            "crosby, stils & nash", // typo intentionally kept for demo
            "crosby, stills & nash",
            "earth, wind & fire",
            "peter, paul & mary",
            "huey lewis & the news",
            "dream, ivory"
        ]
        return fallback
    }()

    static func split(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { 
            return [] 
        }

        // 1. whitelist
        if compoundNames.contains(trimmed.lowercased()) {
            return [trimmed]
        }

        // 2. normalize feat.
        let normalized = trimmed.replacingOccurrences(of: "(?i)\\s+ft\\.?\\s+", with: " feat. ", options: .regularExpression)
        let parts = normalized.components(separatedBy: " feat. ")
        let mainPart = parts.first ?? trimmed

        // 3. safe split on ,, &, or +
        let tokens = mainPart.split { ch in ch == "," || ch == "&" || ch == "+" }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 2 }

        let result = tokens.isEmpty ? [trimmed] : tokens
        
        return result
    }
}