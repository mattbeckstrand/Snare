import Foundation
import Supabase
import SwiftUI

#if !DEBUG
private func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {}
#endif

@MainActor
class ScenarioService: ObservableObject {
    static let shared = ScenarioService()
    
    private let client: SupabaseClient
    private let authService = AuthService.shared
    private let musicService = MusicService.shared
    private let cacheService = CacheService.shared
    private let cacheKeyBase = "scenario_cache"
    
    @Published var currentScenario: ScenarioWithStats?
    @Published var scenarioTimeline: [ScenarioWithStats] = []
    @Published var isLoading = false
    @Published var error: Error?
    // Signal that a submission just occurred so UI can present voting once
    @Published var justSubmittedScenarioId: UUID?
    
    private init() {
        self.client = SupabaseClient(
            supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!,
            supabaseKey: AppConfig.shared.supabaseAnonKey
        )
        // Load cached scenario immediately for zero-shift UI
        if let cached: ScenarioWithStats = loadCachedScenario() {
            self.currentScenario = cached
        }
    }
    
    // MARK: - Public API
    
    /// Fetch today's active scenario with user stats
    func fetchTodaysScenario() async throws -> ScenarioWithStats? {
        print("[ScenarioService] Fetching today's scenario...")
        await MainActor.run { isLoading = true }
        defer { Task { await MainActor.run { isLoading = false } } }
        
        guard let userId = authService.session?.user.id.uuidString else {
            print("[ScenarioService] ERROR: User not authenticated for scenario fetch")
            throw ScenarioError.notAuthenticated
        }
        
        print("[ScenarioService] User ID: \(userId)")
        print("[ScenarioService] Current time: \(Date().iso8601)")
        
        // First try to get active scenarios
        var scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("is_active", value: true)
            .gte("expires_at", value: Date().iso8601)
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value
        
        print("[ScenarioService] Found \(scenarios.count) active scenarios")
        
        // If no active scenarios, look for recently expired ones (within last 24 hours)
        if scenarios.isEmpty {
            print("[ScenarioService] No active scenarios, checking for recently expired ones...")
            let twentyFourHoursAgo = Date().addingTimeInterval(-24 * 3600).iso8601
            
            scenarios = try await client.database
                .from("scenarios")
                .select()
                .eq("is_active", value: true)
                .gte("expires_at", value: twentyFourHoursAgo)
                .lt("expires_at", value: Date().iso8601)
                .order("expires_at", ascending: false)
                .limit(1)
                .execute()
                .value
            
            print("[ScenarioService] Found \(scenarios.count) recently expired scenarios")
        }
        
        guard let scenario = scenarios.first else {
            print("[ScenarioService] No active or recently expired scenario found")
            // Preserve cached scenario instead of clearing to nil
            if let cached: ScenarioWithStats = loadCachedScenario() {
                print("[ScenarioService] Returning cached scenario id=\(cached.scenario.id) expired=\(cached.isExpired)")
                await MainActor.run { currentScenario = cached }
                return cached
            } else {
                await MainActor.run { currentScenario = nil }
                return nil
            }
        }
        
        let expiredFlag = Date() > scenario.expiresAt
        print("[ScenarioService] Scenario selected:")
        print("[ScenarioService]   - ID: \(scenario.id)")
        print("[ScenarioService]   - Title: '\(scenario.title)'")
        print("[ScenarioService]   - Expires at: \(scenario.expiresAt) [expired=\(expiredFlag)]")
        print("[ScenarioService]   - Is active: \(scenario.isActive)")
        
        // Get submission count
        let submissionCountResult: [SubmissionCount] = try await client.database
            .from("scenario_submissions")
            .select("count", head: false, count: .exact)
            .eq("scenario_id", value: scenario.id.uuidString)
            .execute()
            .value
        
        let submissionCount = submissionCountResult.first?.count ?? 0
        print("[ScenarioService] Submission count for scenario=\(scenario.id) is \(submissionCount)")
        
        // Check if user has submitted
        let userSubmissions: [ScenarioSubmission] = try await client.database
            .from("scenario_submissions")
            .select("*, song:songs(*)")
            .eq("scenario_id", value: scenario.id.uuidString)
            .eq("user_id", value: userId)
            .execute()
            .value
        
        let userSubmission = userSubmissions.first
        print("[ScenarioService] userHasSubmitted=\(userSubmission != nil)")
        let timeRemaining = scenario.expiresAt.timeIntervalSinceNow
        
        let scenarioWithStats = ScenarioWithStats(
            scenario: scenario,
            submissionCount: submissionCount,
            userHasSubmitted: userSubmission != nil,
            userSubmission: userSubmission,
            timeRemaining: max(0, timeRemaining)
        )
        
        await MainActor.run { currentScenario = scenarioWithStats }
        print("[ScenarioService] Updated currentScenario cache. canSubmit=\(scenarioWithStats.canSubmit) canVote=\(scenarioWithStats.canVote) isExpired=\(scenarioWithStats.isExpired)")
        saveCachedScenario(scenarioWithStats)
        return scenarioWithStats
    }
    
    /// Submit a song for the current scenario
    func submitSong(_ song: Song, for scenarioId: UUID) async throws {
        print("[ScenarioService] Starting song submission for scenario: \(scenarioId)")
        print("[ScenarioService] Song details - Title: '\(song.title)', Artist: '\(song.artist)', ID: \(song.id)")
        
        guard let userId = authService.session?.user.id.uuidString else {
            print("[ScenarioService] ERROR: User not authenticated")
            throw ScenarioError.notAuthenticated
        }
        
        print("[ScenarioService] User ID: \(userId)")
        
        // Enforce: submissions stop when scenario ends
        do {
            let scenarios: [Scenario] = try await client.database
                .from("scenarios")
                .select()
                .eq("id", value: scenarioId.uuidString)
                .limit(1)
                .execute()
                .value
            if let scenario = scenarios.first, Date() >= scenario.expiresAt {
                print("[ScenarioService] Submission blocked: scenario has ended")
                throw ScenarioError.submissionClosed
            }
        } catch ScenarioError.submissionClosed {
            throw ScenarioError.submissionClosed
        } catch {
            // continue on lookup failure; DB constraints may still enforce
        }
        
        // Check if this is a user scenario and prevent owner from submitting
        do {
            struct OwnerCheck: Decodable { let type: String?; let owner_id: String? }
            let ownerData: [OwnerCheck] = try await client.database
                .from("scenarios")
                .select("type,owner_id")
                .eq("id", value: scenarioId.uuidString)
                .limit(1)
                .execute()
                .value
            if let data = ownerData.first,
               data.type == "user",
               let ownerId = data.owner_id,
               ownerId.lowercased() == userId.lowercased() {
                print("[ScenarioService] ERROR: Owner cannot submit to their own scenario")
                throw ScenarioError.ownerCannotSubmit
            }
        } catch ScenarioError.ownerCannotSubmit {
            throw ScenarioError.ownerCannotSubmit
        } catch {
            // Continue if ownership check fails for other reasons
        }
        
        // Ensure song exists in database
        print("[ScenarioService] Storing song in database...")
        try await musicService.storeSong(song)
        print("[ScenarioService] Song stored successfully")
        
        print("[ScenarioService] Getting canonical song ID...")
        let canonicalSongId = try await musicService.getCanonicalSongId(for: song)
        print("[ScenarioService] Canonical song ID: \(canonicalSongId)")
        
        // Prevent duplicate submission by same user for scenario
        do {
            struct IdOnly: Decodable { let id: UUID }
            let existing: [IdOnly] = try await client.database
                .from("scenario_submissions")
                .select("id")
                .eq("scenario_id", value: scenarioId.uuidString)
                .eq("user_id", value: userId.lowercased())
                .limit(1)
                .execute()
                .value
            if !existing.isEmpty {
                print("[ScenarioService] Duplicate submission attempt blocked for user \(userId) scenario \(scenarioId)")
                throw ScenarioError.alreadySubmitted
            }
        } catch {
            // If this check fails for transient reasons, continue; DB will still enforce RLS/constraints if present
        }

        // Create submission
        let submissionId = UUID().uuidString
        let submission = ScenarioSubmissionInsert(
            id: submissionId,
            scenario_id: scenarioId.uuidString,
            user_id: userId,
            song_id: canonicalSongId.uuidString,
            created_at: Date().iso8601
        )
        
        print("[ScenarioService] Created submission object:")
        print("[ScenarioService]   - Submission ID: \(submissionId)")
        print("[ScenarioService]   - Scenario ID: \(scenarioId.uuidString)")
        print("[ScenarioService]   - User ID: \(userId)")
        print("[ScenarioService]   - Song ID: \(canonicalSongId.uuidString)")
        
        print("[ScenarioService] Inserting submission into database...")
        try await client.database
            .from("scenario_submissions")
            .insert(submission)
            .execute()
        print("[ScenarioService] Submission inserted successfully!")
        
        // Refresh current scenario stats
        print("[ScenarioService] Refreshing scenario stats...")
        let updated = try await fetchTodaysScenario()
        // Also update the timeline entry to reflect new state immediately
        await MainActor.run {
            if let updated = updated {
                self.scenarioTimeline = self.scenarioTimeline.map { item in
                    item.scenario.id == updated.scenario.id ? updated : item
                }
            }
            // Emit one-time signal so UI can prompt vote once
            self.justSubmittedScenarioId = scenarioId
        }
        print("[ScenarioService] Song submission completed successfully")
    }

    /// Fetch a timeline of scenarios: today (active) plus recent expired within windowDays.
    /// Returns up to `limit` items (capped at 30 for performance) ordered by most recent first.
    func fetchScenarioTimeline(limit: Int = 3, windowDays: Int = 3) async throws -> [ScenarioWithStats] {
        await MainActor.run { isLoading = true }
        defer { Task { await MainActor.run { isLoading = false } } }

        guard let userId = authService.session?.user.id.uuidString else {
            throw ScenarioError.notAuthenticated
        }

        let cap = min(max(limit, 1), 30)
        let windowStart = Date().addingTimeInterval(-Double(windowDays) * 24 * 3600).iso8601

        // Use optimized per-user view that includes submission_count and user_has_submitted
        struct TimelineRow: Decodable {
            let id: UUID
            let title: String
            let description: String
            let created_at: Date
            let expires_at: Date
            let is_active: Bool
            let type: String?
            let owner_id: String?
            let visibility: String?
            let winner_submission_id: UUID?
            let submission_count: Int
            let user_has_submitted: Bool
        }

        let rows: [TimelineRow] = try await client.database
            .from("scenario_timeline")
            .select()
            .gte("expires_at", value: windowStart)
            .order("created_at", ascending: false)
            .limit(cap)
            .execute()
            .value

        if rows.isEmpty {
            print("[ScenarioService][Timeline] No scenarios in windowDays=\(windowDays)")
            await MainActor.run { self.scenarioTimeline = [] }
            return []
        }

        // Map rows to existing models
        let timeline: [ScenarioWithStats] = rows.map { row in
            let scenario = Scenario(
                id: row.id,
                title: row.title,
                description: row.description,
                createdAt: row.created_at,
                expiresAt: row.expires_at,
                isActive: row.is_active,
                type: row.type.flatMap { ScenarioType(rawValue: $0) },
                ownerId: row.owner_id,
                visibility: row.visibility.flatMap { ScenarioVisibility(rawValue: $0) },
                winnerSubmissionId: row.winner_submission_id
            )
            return ScenarioWithStats(
                scenario: scenario,
                submissionCount: row.submission_count,
                userHasSubmitted: row.user_has_submitted,
                userSubmission: nil,
                timeRemaining: max(0, scenario.expiresAt.timeIntervalSinceNow)
            )
        }

        await MainActor.run { self.scenarioTimeline = timeline }
        return timeline
    }
    // MARK: - Caching
    private func cacheKey() -> String {
        if let uid = authService.session?.user.id.uuidString { return "\(cacheKeyBase)_\(uid)" }
        return cacheKeyBase
    }
    private func saveCachedScenario(_ data: ScenarioWithStats) {
        cacheService.save(object: data, for: cacheKey())
    }
    private func loadCachedScenario() -> ScenarioWithStats? {
        return cacheService.load(type: ScenarioWithStats.self, for: cacheKey())
    }
    
    // Combined details: grouped submissions + current user's votes
    struct ScenarioDetailsData {
        let submissions: [SubmissionWithSong]
        let userVotes: [UUID]
    }

    /// Fetch grouped submissions and the user's current votes in parallel
    func fetchScenarioDetails(scenarioId: UUID) async throws -> ScenarioDetailsData {
        async let submissionsTask: [SubmissionWithSong] = fetchSubmissions(for: scenarioId)
        async let votesTask: [UUID] = fetchUserVotes(scenarioId: scenarioId)
        let (subs, votes) = try await (submissionsTask, votesTask)
        return ScenarioDetailsData(submissions: subs, userVotes: votes)
    }

    /// Get all submissions for a scenario (for voting)
    func fetchSubmissions(for scenarioId: UUID) async throws -> [SubmissionWithSong] {
        print("[ScenarioService] Fetching submissions (grouped) for scenario: \(scenarioId)")

        struct GroupRow: Decodable {
            let song_id: UUID
            let song_title: String
            let song_artist: String
            let artwork_url: String?
            let submission_ids: [UUID]
            let submitter_user_ids: [UUID]
            let submitter_count: Int
            let earliest_created_at: Date
        }

        struct RPCParams: Encodable { let p_scenario_id: String }

        let rows: [GroupRow] = try await client
            .rpc("get_scenario_submissions_grouped", params: RPCParams(p_scenario_id: scenarioId.uuidString))
            .execute()
            .value

        var result: [SubmissionWithSong] = []
        result.reserveCapacity(rows.count)

        for row in rows {
            let song = Song(
                id: row.song_id,
                title: row.song_title,
                artist: row.song_artist,
                album: "",
                albumArtUrl: row.artwork_url ?? "",
                duration: 0,
                genre: nil,
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil
            )

            var submitters: [ScenarioSubmission] = []
            let ids = row.submission_ids
            let userIds = row.submitter_user_ids
            let n = max(ids.count, userIds.count)
            for i in 0..<n {
                let sid = i < ids.count ? ids[i] : UUID()
                let uid = i < userIds.count ? userIds[i].uuidString : ""
                submitters.append(
                    ScenarioSubmission(
                        id: sid,
                        scenarioId: scenarioId,
                        userId: uid,
                        songId: row.song_id,
                        createdAt: row.earliest_created_at,
                        user: nil,
                        song: song
                    )
                )
            }

            result.append(SubmissionWithSong(song: song, submitters: submitters, voteCount: 0))
        }

        return result
    }
    
    /// Vote for submissions (user can vote for 2)
    func submitVotes(scenarioId: UUID, submissionIds: [UUID]) async throws {
        guard let userId = authService.session?.user.id.uuidString else {
            throw ScenarioError.notAuthenticated
        }
        
        // Block voting on user scenarios and ended scenarios
        do {
            let scenarios: [Scenario] = try await client.database
                .from("scenarios")
                .select()
                .eq("id", value: scenarioId.uuidString)
                .limit(1)
                .execute()
                .value
            if let scenario = scenarios.first {
                if scenario.type == .user {
                    print("[ScenarioService][Votes] Voting blocked: user-owned scenarios do not allow public voting")
                    throw ScenarioError.submissionClosed
                }
                if Date() >= scenario.expiresAt {
                    print("[ScenarioService][Votes] Voting blocked: scenario ended")
                    throw ScenarioError.submissionClosed
                }
            }
        } catch ScenarioError.submissionClosed {
            throw ScenarioError.submissionClosed
        } catch {
            // continue on lookup failure; downstream will still validate
        }

        guard submissionIds.count <= 2 else {
            throw ScenarioError.tooManyVotes
        }
        
        print("[ScenarioService][Votes] Begin submitVotes")
        print("[ScenarioService][Votes] scenarioId=\(scenarioId.uuidString)")
        print("[ScenarioService][Votes] userId=\(userId)")
        print("[ScenarioService][Votes] submissionIds=\(submissionIds.map { $0.uuidString })")

        // For visibility, attempt to resolve submissionIds -> song titles
        do {
            let ids = submissionIds.map { $0.uuidString }
            if !ids.isEmpty {
                let subs: [ScenarioSubmission] = try await client.database
                    .from("scenario_submissions")
                    .select("*, song:songs(*)")
                    .in("id", value: ids)
                    .execute()
                    .value
                let debugTitles = subs.compactMap { $0.song?.title }
                print("[ScenarioService][Votes] Resolved titles=\(debugTitles)")
            }
        } catch {
            print("[ScenarioService][Votes] Unable to resolve submission titles: \(error)")
        }

        // Prevent self-voting: remove user's own submission ids
        var filteredSubmissionIds = submissionIds
        do {
            struct IdOnly: Decodable { let id: UUID }
            let ownSubs: [IdOnly] = try await client.database
                .from("scenario_submissions")
                .select("id")
                .eq("scenario_id", value: scenarioId.uuidString)
                .eq("user_id", value: userId.lowercased())
                .execute()
                .value
            let ownIds = Set(ownSubs.map { $0.id })
            let before = filteredSubmissionIds
            filteredSubmissionIds.removeAll { ownIds.contains($0) }
            if before.count != filteredSubmissionIds.count {
                print("[ScenarioService][Votes] Removed self-submission from votes: before=\(before.map{ $0.uuidString }), after=\(filteredSubmissionIds.map{ $0.uuidString })")
            }
        } catch {
            print("[ScenarioService][Votes] Failed to check self-submissions: \(error)")
        }

        // Delete existing votes for this user/scenario
        try await client.database
            .from("scenario_votes")
            .delete()
            .eq("scenario_id", value: scenarioId.uuidString)
            .eq("user_id", value: userId)
            .execute()
        print("[ScenarioService][Votes] Cleared previous votes for user")
        
        // Insert new votes
        let votes = filteredSubmissionIds.map { submissionId in
            ScenarioVoteInsert(
                id: UUID().uuidString,
                scenario_id: scenarioId.uuidString,
                user_id: userId,
                submission_id: submissionId.uuidString,
                created_at: Date().iso8601
            )
        }
        
        if !votes.isEmpty {
            try await client.database
                .from("scenario_votes")
                .insert(votes)
                .execute()
            print("[ScenarioService][Votes] Inserted \(votes.count) vote(s)")
        } else {
            print("[ScenarioService][Votes] No votes to insert (empty selection)")
        }

        // Verify
        do {
            let verify: [ScenarioVote] = try await client.database
                .from("scenario_votes")
                .select()
                .eq("scenario_id", value: scenarioId.uuidString)
                .eq("user_id", value: userId)
                .execute()
                .value
            let submittedIds = verify.map { $0.submissionId }
            print("[ScenarioService][Votes] Post-insert verification count=\(verify.count), submissionIds=\(submittedIds)")
        } catch {
            print("[ScenarioService][Votes] Verification failed: \(error)")
        }
    }

    /// Fetch the current user's votes for a scenario (returns submission IDs)
    func fetchUserVotes(scenarioId: UUID) async throws -> [UUID] {
        guard let userId = authService.session?.user.id.uuidString else {
            throw ScenarioError.notAuthenticated
        }
        let votes: [ScenarioVote] = try await client.database
            .from("scenario_votes")
            .select()
            .eq("scenario_id", value: scenarioId.uuidString)
            .eq("user_id", value: userId)
            .execute()
            .value
        let ids = votes.map { $0.submissionId }
        print("[ScenarioService][Votes] fetchUserVotes count=\(ids.count) ids=\(ids)")
        return ids
    }
    
    /// Get results for a completed scenario
    func fetchResults(for scenarioId: UUID) async throws -> ScenarioResults {
        guard let userId = authService.session?.user.id.uuidString else {
            throw ScenarioError.notAuthenticated
        }
        
        // Get scenario
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("id", value: scenarioId.uuidString)
            .execute()
            .value
        
        guard let scenario = scenarios.first else {
            throw ScenarioError.scenarioNotFound
        }
        
        // Get submissions with vote counts using a SQL function or complex query
        // For now, we'll do it in multiple queries
        let submissions: [ScenarioSubmission] = try await client.database
            .from("scenario_submissions")
            .select("*, user:profiles(*), song:songs(*)")
            .eq("scenario_id", value: scenarioId.uuidString)
            .execute()
            .value
        
        // Get all votes for this scenario
        let votes: [ScenarioVote] = try await client.database
            .from("scenario_votes")
            .select()
            .eq("scenario_id", value: scenarioId.uuidString)
            .execute()
            .value
        
        // Calculate vote counts per song (consolidating duplicates)
        var songVotes: [String: Int] = [:]
        var songSubmissions: [String: [ScenarioSubmission]] = [:]
        
        // Group submissions by song
        for submission in submissions {
            guard let song = submission.song else { continue }
            let songKey = song.id.uuidString
            
            if songSubmissions[songKey] == nil {
                songSubmissions[songKey] = []
            }
            songSubmissions[songKey]?.append(submission)
        }
        
        // Count votes per song
        for vote in votes {
            // Find which song this submission belongs to
            if let submission = submissions.first(where: { $0.id == vote.submissionId }),
               let song = submission.song {
                let songKey = song.id.uuidString
                songVotes[songKey, default: 0] += 1
            }
        }
        
        // Create ranked submissions
        let rankedSubmissions = songSubmissions.compactMap { (songKey, subs) -> RankedSubmission? in
            guard let firstSubmission = subs.first, let song = firstSubmission.song else { return nil }
            
            let voteCount = songVotes[songKey] ?? 0
            let percentage = votes.isEmpty ? 0.0 : Double(voteCount) / Double(votes.count) * 100
            
            return RankedSubmission(
                submission: firstSubmission,
                voteCount: voteCount,
                rank: 0, // Will be set below
                percentage: percentage
            )
        }
        .sorted { $0.voteCount > $1.voteCount }
        
        // Assign ranks
        let finalRankedSubmissions = rankedSubmissions.enumerated().map { (index, submission) in
            RankedSubmission(
                submission: submission.submission,
                voteCount: submission.voteCount,
                rank: index + 1,
                percentage: submission.percentage
            )
        }
        
        // Find user's rank
        let userRank = finalRankedSubmissions.first { rankedSubmission in
            rankedSubmission.submission.userId == userId
        }?.rank
        
        // Get playlist if it exists
        let playlists: [ScenarioPlaylist] = try await client.database
            .from("scenario_playlists")
            .select()
            .eq("scenario_id", value: scenarioId.uuidString)
            .execute()
            .value
        
        return ScenarioResults(
            scenario: scenario,
            rankedSubmissions: finalRankedSubmissions,
            totalVotes: votes.count,
            userRank: userRank,
            playlist: playlists.first
        )
    }

    /// Get results when caller already has the scenario object; avoids fetching scenario row (useful if RLS hides it)
    func fetchResults(for scenario: Scenario) async throws -> ScenarioResults {
        guard let userId = authService.session?.user.id.uuidString else {
            throw ScenarioError.notAuthenticated
        }
        
        // Get submissions with joined song/user
        let submissions: [ScenarioSubmission] = try await client.database
            .from("scenario_submissions")
            .select("*, user:profiles(*), song:songs(*)")
            .eq("scenario_id", value: scenario.id.uuidString)
            .execute()
            .value
        
        // Get votes for scenario
        let votes: [ScenarioVote] = try await client.database
            .from("scenario_votes")
            .select()
            .eq("scenario_id", value: scenario.id.uuidString)
            .execute()
            .value
        
        // Aggregate by song
        var songVotes: [String: Int] = [:]
        var songSubmissions: [String: [ScenarioSubmission]] = [:]
        for submission in submissions {
            guard let song = submission.song else { continue }
            let key = song.id.uuidString
            songSubmissions[key, default: []].append(submission)
        }
        for vote in votes {
            if let submission = submissions.first(where: { $0.id == vote.submissionId }), let song = submission.song {
                songVotes[song.id.uuidString, default: 0] += 1
            }
        }
        let ranked = songSubmissions.compactMap { (songKey, subs) -> RankedSubmission? in
            guard let first = subs.first, first.song != nil else { return nil }
            let count = songVotes[songKey] ?? 0
            let pct = votes.isEmpty ? 0.0 : Double(count) / Double(votes.count) * 100
            return RankedSubmission(submission: first, voteCount: count, rank: 0, percentage: pct)
        }.sorted { $0.voteCount > $1.voteCount }
        let final = ranked.enumerated().map { (idx, item) in
            RankedSubmission(submission: item.submission, voteCount: item.voteCount, rank: idx + 1, percentage: item.percentage)
        }
        let userRank = final.first { $0.submission.userId == userId }?.rank
        let playlists: [ScenarioPlaylist] = try await client.database
            .from("scenario_playlists")
            .select()
            .eq("scenario_id", value: scenario.id.uuidString)
            .execute()
            .value
        return ScenarioResults(scenario: scenario, rankedSubmissions: final, totalVotes: votes.count, userRank: userRank, playlist: playlists.first)
    }
    
    /// Generate playlist from scenario results (admin function)
    func generatePlaylist(for scenarioId: UUID) async throws {
        let results = try await fetchResults(for: scenarioId)
        
        let playlistTitle = "\(results.scenario.title) - Top Songs"
        let topSongIds = results.rankedSubmissions.prefix(10).map { $0.submission.songId.uuidString }
        
        let playlist = ScenarioPlaylistInsert(
            id: UUID().uuidString,
            scenario_id: scenarioId.uuidString,
            title: playlistTitle,
            song_ids: topSongIds,
            created_at: Date().iso8601
        )
        
        try await client.database
            .from("scenario_playlists")
            .upsert(playlist)
            .execute()
    }
    
    /// Delete a user-owned scenario (owner only). Also cascades submissions/votes via FK.
    func deleteUserScenario(id: UUID) async throws {
        guard let currentUser = authService.session?.user.id else {
            throw ScenarioError.notAuthenticated
        }
        // Verify ownership and that it is a user scenario
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("id", value: id.uuidString)
            .limit(1)
            .execute()
            .value
        guard let scenario = scenarios.first else { throw ScenarioError.scenarioNotFound }
        guard scenario.type == .user, scenario.ownerId?.lowercased() == currentUser.uuidString.lowercased() else {
            throw ScenarioError.scenarioNotFound
        }
        // Perform delete (FK ON DELETE CASCADE cleans up submissions/votes)
        try await client.database
            .from("scenarios")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
        // Remove from cached timeline/current if present
        await MainActor.run {
            if let current = self.currentScenario, current.scenario.id == id {
                self.currentScenario = nil
            }
            self.scenarioTimeline.removeAll { $0.scenario.id == id }
        }
        print("[ScenarioService] Deleted user scenario id=\(id.uuidString)")
    }
    
    // MARK: - Admin Functions
    
    /// Create a new scenario (admin function)
    func createScenario(title: String, description: String, duration: TimeInterval = 24 * 3600) async throws {
        let expiresAt = Date().addingTimeInterval(duration)
        
        let scenario = ScenarioInsert(
            id: UUID().uuidString,
            title: title,
            description: description,
            created_at: Date().iso8601,
            expires_at: expiresAt.iso8601,
            is_active: true
        )
        
        try await client.database
            .from("scenarios")
            .insert(scenario)
            .execute()
        
        // Refresh current scenario
        _ = try await fetchTodaysScenario()
    }
    
    /// Fetch all active scenarios (admin)
    func fetchActiveScenarios() async throws -> [Scenario] {
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("is_active", value: true)
            .order("expires_at", ascending: true)
            .execute()
            .value
        print("[ScenarioService][Admin] Active scenarios count: \(scenarios.count)")
        return scenarios
    }

    /// Fetch recent scenarios (admin)
    func fetchRecentScenarios(limit: Int = 20) async throws -> [Scenario] {
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        print("[ScenarioService][Admin] Recent scenarios count: \(scenarios.count)")
        return scenarios
    }

    /// End a scenario immediately (admin)
    func endScenarioNow(id: UUID) async throws {
        let now = Date().iso8601
        try await client.database
            .from("scenarios")
            .update(["expires_at": AnyEncodable(now)])
            .eq("id", value: id.uuidString)
            .execute()
        print("[ScenarioService][Admin] Ended scenario now: \(id)")

        // After ending, notify participants that results are posted
        do {
            // Fetch scenario title for nicer messaging
            let scenarios: [Scenario] = try await client.database
                .from("scenarios")
                .select()
                .eq("id", value: id.uuidString)
                .limit(1)
                .execute()
                .value
            let scenarioTitle = scenarios.first?.title ?? "SongDrop"

            // Fetch distinct participants: submitters ∪ voters
            struct UserIdOnly: Decodable { let user_id: String }
            let submitters: [UserIdOnly] = try await client.database
                .from("scenario_submissions")
                .select("user_id")
                .eq("scenario_id", value: id.uuidString)
                .execute()
                .value
            let voters: [UserIdOnly] = try await client.database
                .from("scenario_votes")
                .select("user_id")
                .eq("scenario_id", value: id.uuidString)
                .execute()
                .value

            let submitterIds = submitters.map { $0.user_id }
            let voterIds = voters.map { $0.user_id }
            var unique = Set<String>()
            for uid in submitterIds { unique.insert(uid.lowercased()) }
            for uid in voterIds { unique.insert(uid.lowercased()) }

            print("[ScenarioService][Admin] Notifying participants count=\(unique.count) for scenario=\(id)")

            // Send notifications
            for userId in unique {
                await SocialNotificationService.shared.sendScenarioResultsNotification(
                    to: userId,
                    scenarioId: id.uuidString,
                    scenarioTitle: scenarioTitle
                )
            }
            print("[ScenarioService][Admin] Completed sending results notifications for scenario=\(id)")
        } catch {
            print("[ScenarioService][Admin] Failed to notify participants: \(error)")
        }
    }

    /// Deactivate a scenario (admin)
    func deactivateScenario(id: UUID) async throws {
        try await client.database
            .from("scenarios")
            .update(["is_active": AnyEncodable(false)])
            .eq("id", value: id.uuidString)
            .execute()
        print("[ScenarioService][Admin] Deactivated scenario: \(id)")
    }

    /// Deactivate expired scenarios (admin function)
    func deactivateExpiredScenarios() async throws {
        try await client.database
            .from("scenarios")
            .update(["is_active": false])
            .lt("expires_at", value: Date().iso8601)
            .execute()
    }

    // MARK: - User Scenario Posts

    /// Create a user-owned scenario post for friends
    func createUserScenario(description: String, duration: TimeInterval = 24 * 3600, visibility: ScenarioVisibility = .friends) async throws -> Scenario {
        guard let userUUID = authService.session?.user.id else {
            throw ScenarioError.notAuthenticated
        }

        let now = Date()
        let expiresAt = now.addingTimeInterval(duration)
        let id = UUID().uuidString
        let title = "Scenario Post"
        
        struct InsertRow: Codable {
            let id: String
            let title: String
            let description: String
            let created_at: String
            let expires_at: String
            let is_active: Bool
            let type: String
            let owner_id: String
            let visibility: String
        }
        
        let row = InsertRow(
            id: id,
            title: title,
            description: description,
            created_at: now.iso8601,
            expires_at: expiresAt.iso8601,
            is_active: true,
            type: "user",
            owner_id: userUUID.uuidString,
            visibility: visibility.rawValue
        )
        
        try await client.database
            .from("scenarios")
            .insert(row)
            .execute()
        
        // Return the inserted scenario row
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value
        
        guard let scenario = scenarios.first else { throw ScenarioError.scenarioNotFound }
        return scenario
    }

    /// Fetch user scenarios from friends (and self). Sorted by newest first.
    func fetchFriendScenarios(limit: Int = 20) async throws -> [ScenarioWithStats] {
        await MainActor.run { isLoading = true }
        defer { Task { await MainActor.run { isLoading = false } } }

        guard let currentUser = authService.session?.user.id else {
            throw ScenarioError.notAuthenticated
        }

        // Build owner list = following ∪ self
        var ownerIds: [UUID] = [currentUser]
        do {
            let following = try await RelationshipService.shared.fetchFollowing(for: currentUser)
            for p in following {
                if let uid = UUID(uuidString: p.id) { ownerIds.append(uid) }
            }
        } catch {
            // If relationships fail, fall back to self-only
        }

        let ownerIdStrings = ownerIds.map { $0.uuidString }

        // Pull user-type scenarios from owners
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("type", value: "user")
            .in("owner_id", value: ownerIdStrings)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value

        if scenarios.isEmpty {
            return []
        }

        // Preload submissions summary for stats
        let scenarioIds = scenarios.map { $0.id.uuidString }
        struct MinimalSub: Decodable { let id: UUID; let scenario_id: UUID; let user_id: String }
        let subs: [MinimalSub] = try await client.database
            .from("scenario_submissions")
            .select("id,scenario_id,user_id")
            .in("scenario_id", value: scenarioIds)
            .execute()
            .value

        var byScenario: [String: [MinimalSub]] = [:]
        for s in subs { byScenario[s.scenario_id.uuidString, default: []].append(s) }

        let currentUserIdLower = currentUser.uuidString.lowercased()
        let timeline: [ScenarioWithStats] = scenarios.map { sc in
            let subsFor = byScenario[sc.id.uuidString] ?? []
            let hasUser = subsFor.contains { $0.user_id.lowercased() == currentUserIdLower }
            let remaining = sc.expiresAt.timeIntervalSinceNow
            return ScenarioWithStats(
                scenario: sc,
                submissionCount: subsFor.count,
                userHasSubmitted: hasUser,
                userSubmission: nil,
                timeRemaining: max(0, remaining)
            )
        }

        return timeline
    }

    /// Owner selects a winner for a user scenario and ends it
    func selectWinner(scenarioId: UUID, submissionId: UUID) async throws {
        print("[ScenarioService] selectWinner called: scenarioId=\(scenarioId), submissionId=\(submissionId)")
        
        guard let currentUser = authService.session?.user.id else {
            print("[ScenarioService] selectWinner failed: not authenticated")
            throw ScenarioError.notAuthenticated
        }

        print("[ScenarioService] selectWinner currentUser=\(currentUser)")

        // Verify ownership
        let scenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("id", value: scenarioId.uuidString)
            .limit(1)
            .execute()
            .value

        guard let scenario = scenarios.first else { 
            print("[ScenarioService] selectWinner failed: scenario not found")
            throw ScenarioError.scenarioNotFound 
        }
        
        print("[ScenarioService] selectWinner found scenario: type=\(scenario.type), ownerId=\(scenario.ownerId ?? "nil")")
        
        guard scenario.type == .user, scenario.ownerId?.lowercased() == currentUser.uuidString.lowercased() else {
            print("[ScenarioService] selectWinner failed: not owner or not user scenario")
            throw ScenarioError.scenarioNotFound
        }

        print("[ScenarioService] selectWinner: ownership verified, updating database")

        // Verify submission exists and belongs to this scenario
        let submissions: [ScenarioSubmission] = try await client.database
            .from("scenario_submissions")
            .select()
            .eq("id", value: submissionId.uuidString)
            .eq("scenario_id", value: scenarioId.uuidString)
            .limit(1)
            .execute()
            .value
            
        guard submissions.first != nil else {
            print("[ScenarioService] selectWinner failed: submission \(submissionId) not found for scenario \(scenarioId)")
            throw ScenarioError.scenarioNotFound
        }
        
        print("[ScenarioService] selectWinner: submission verified, proceeding with update")

        // Update winner and end now
        let updateResult = try await client.database
            .from("scenarios")
            .update([
                "winner_submission_id": AnyEncodable(submissionId.uuidString),
                "expires_at": AnyEncodable(Date().iso8601)
            ])
            .eq("id", value: scenarioId.uuidString)
            .execute()
            
        print("[ScenarioService] selectWinner: database update completed, result count: \(updateResult.count)")
        
        // Verify the update worked
        let verifyScenarios: [Scenario] = try await client.database
            .from("scenarios")
            .select()
            .eq("id", value: scenarioId.uuidString)
            .limit(1)
            .execute()
            .value
            
        if let updated = verifyScenarios.first {
            print("[ScenarioService] selectWinner: verification - winnerSubmissionId=\(updated.winnerSubmissionId?.uuidString ?? "nil")")
        } else {
            print("[ScenarioService] selectWinner: verification failed - scenario not found after update")
        }

        // Refresh in-memory timeline/current scenario and notify UI
        await MainActor.run {
            // Update currentScenario if matches
            if let current = self.currentScenario, current.scenario.id == scenarioId {
                var updated = current
                updated = ScenarioWithStats(
                    scenario: Scenario(
                        id: current.scenario.id,
                        title: current.scenario.title,
                        description: current.scenario.description,
                        createdAt: current.scenario.createdAt,
                        expiresAt: Date(),
                        isActive: current.scenario.isActive,
                        type: current.scenario.type,
                        ownerId: current.scenario.ownerId,
                        visibility: current.scenario.visibility,
                        winnerSubmissionId: submissionId
                    ),
                    submissionCount: current.submissionCount,
                    userHasSubmitted: current.userHasSubmitted,
                    userSubmission: current.userSubmission,
                    timeRemaining: 0
                )
                self.currentScenario = updated
            }
            // Update timeline entry
            self.scenarioTimeline = self.scenarioTimeline.map { item in
                if item.scenario.id == scenarioId {
                    return ScenarioWithStats(
                        scenario: Scenario(
                            id: item.scenario.id,
                            title: item.scenario.title,
                            description: item.scenario.description,
                            createdAt: item.scenario.createdAt,
                            expiresAt: Date(),
                            isActive: item.scenario.isActive,
                            type: item.scenario.type,
                            ownerId: item.scenario.ownerId,
                            visibility: item.scenario.visibility,
                            winnerSubmissionId: submissionId
                        ),
                        submissionCount: item.submissionCount,
                        userHasSubmitted: item.userHasSubmitted,
                        userSubmission: item.userSubmission,
                        timeRemaining: 0
                    )
                }
                return item
            }
            NotificationCenter.default.post(name: .ScenariosUpdated, object: nil)
        }

        // Notify participants (reuse scenario results notification)
        do {
            struct UserIdOnly: Decodable { let user_id: String }
            let submitters: [UserIdOnly] = try await client.database
                .from("scenario_submissions")
                .select("user_id")
                .eq("scenario_id", value: scenarioId.uuidString)
                .execute()
                .value
            let userIds = Set(submitters.map { $0.user_id.lowercased() })

            let title = scenario.title
            for uid in userIds {
                await SocialNotificationService.shared.sendScenarioResultsNotification(
                    to: uid,
                    scenarioId: scenarioId.uuidString,
                    scenarioTitle: title
                )
            }
        } catch {
            // ignore notify failures
        }
    }
}

// MARK: - Supporting Types

struct SubmissionCount: Codable {
    let count: Int
}

struct SubmissionWithSong {
    let song: Song
    var submitters: [ScenarioSubmission]
    var voteCount: Int
    
    var primarySubmission: ScenarioSubmission {
        submitters.first!
    }
    
    var submitterCount: Int {
        submitters.count
    }
}

enum ScenarioError: Error, LocalizedError {
    case notAuthenticated
    case scenarioNotFound
    case tooManyVotes
    case alreadySubmitted
    case submissionClosed
    case ownerCannotSubmit
    
    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "You must be logged in to participate in scenarios"
        case .scenarioNotFound:
            return "Scenario not found"
        case .tooManyVotes:
            return "You can only vote for up to 2 songs"
        case .alreadySubmitted:
            return "You have already submitted a song for this scenario"
        case .submissionClosed:
            return "Submission period has ended"
        case .ownerCannotSubmit:
            return "You cannot submit to your own scenario post"
        }
    }
}

