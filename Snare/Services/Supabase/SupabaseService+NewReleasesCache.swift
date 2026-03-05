import Foundation

// MARK: - New Releases Cache (Region + Week)

extension SupabaseService {

    struct NewReleasesCacheRow: Codable {
        let region: String
        let week_start: String
        let items_json: String
        let created_at: String?
    }

    private func weekDateString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    /// Read cached new releases for a given region/week. Returns nil if not found or decode fails.
    func getNewReleasesCache(region: String, weekStart: Date) async -> [Album]? {
        let weekStr = weekDateString(weekStart)
        do {
            let rows: [NewReleasesCacheRow] = try await client.database
                .from("new_releases_cache")
                .select()
                .eq("region", value: region)
                .eq("week_start", value: weekStr)
                .limit(1)
                .execute()
                .value

            guard let row = rows.first else { return nil }
            let data = Data(row.items_json.utf8)
            let albums = try JSONDecoder().decode([Album].self, from: data)
            return albums
        } catch {
            return nil
        }
    }

    /// Read cached new releases for the given week from ANY region, used as fallback for Spotify-only users
    func getAnyRegionNewReleasesCache(weekStart: Date) async -> [Album]? {
        let weekStr = weekDateString(weekStart)
        do {
            let rows: [NewReleasesCacheRow] = try await client.database
                .from("new_releases_cache")
                .select()
                .eq("week_start", value: weekStr)
                .limit(1)
                .execute()
                .value

            guard let row = rows.first else { return nil }
            let data = Data(row.items_json.utf8)
            let albums = try JSONDecoder().decode([Album].self, from: data)
            return albums
        } catch {
            return nil
        }
    }

    /// Upsert cached new releases for a region/week. Overwrites existing row.
    func upsertNewReleasesCache(region: String, weekStart: Date, items: [Album]) async {
        let weekStr = weekDateString(weekStart)
        do {
            let itemsData = try JSONEncoder().encode(items)
            let itemsJson = String(data: itemsData, encoding: .utf8) ?? "[]"

            struct UpsertRow: Encodable {
                let region: String
                let week_start: String
                let items_json: String
                let created_at: String
            }

            let upsert = UpsertRow(
                region: region,
                week_start: weekStr,
                items_json: itemsJson,
                created_at: Date().iso8601String
            )

            _ = try await client.database
                .from("new_releases_cache")
                .upsert(upsert, onConflict: "region,week_start")
                .execute()
        } catch {
            // Silent failure; cache is best-effort
        }
    }
}
