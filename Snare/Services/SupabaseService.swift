import Foundation
import Combine
import SwiftUI
import Supabase
import Realtime


@MainActor
class SupabaseService: ObservableObject {
    static let shared = SupabaseService()
    
    // Use environment configuration instead of hardcoded values
    private let supabaseUrl = AppConfig.shared.supabaseUrl
    private let supabaseKey = AppConfig.shared.supabaseAnonKey
    private let spotifyClientId = AppConfig.shared.spotifyClientId
    private let appleTeamId = AppConfig.shared.appleTeamId
    
    let client: SupabaseClient
    private var messageChannels: [String: RealtimeChannel] = [:]
    private var allMessagesChannel: RealtimeChannel?
    private lazy var authService = AuthService.shared
    private let musicService = MusicService.shared
    
    // Cache for song ratings (optional lightweight session cache)
    private var songRatingCache: [String: SongRating] = [:]
    
    public var useMockData: Bool = false
    
    // Simple in-memory cache so we don't repeatedly hit Supabase for song records we already fetched this session.
    private var songCache: [String: Song] = [:]
    private let songFetchChunkSize = 10
    
    /// Fetch a list of songs by ID with retry + chunking to avoid huge URL queries and reduce time-outs.
    /// - Parameters:
    ///   - ids: Array of song UUID strings (canonical lower-case). Order will be preserved in the returned array.
    ///   - retries: Number of retry attempts per chunk on transient failure.
    /// - Returns: `[Song]` in the same order as the incoming `ids` (where found).
    private func fetchSongsByIds(ids: [String], retries: Int = 2) async throws -> [Song] {
        // Separate already-cached IDs from ones we still need.
        var remainingIds = ids.filter { songCache[$0] == nil }
        var fetchedSongs: [Song] = []

        // Chunk the remaining IDs to keep each request URL reasonable (and Supabase happier).
        while !remainingIds.isEmpty {
            let chunk = Array(remainingIds.prefix(songFetchChunkSize))
            remainingIds.removeFirst(min(songFetchChunkSize, remainingIds.count))

            var attempt = 0
            var success = false
            while attempt <= retries && !success {
                do {
                    let songs: [Song] = try await client.database
                        .from("songs")
                        .select()
                        .in("id", values: chunk)
                        .execute()
                        .value

                    // Cache and accumulate.
                    for song in songs { songCache[song.id.uuidString] = song }
                    fetchedSongs.append(contentsOf: songs)
                    success = true
                } catch {
                    attempt += 1
                    if attempt > retries {
                        // Failed to fetch songs chunk after retries
                    } else {
                        // Exponential back-off (0.2s * 2^attempt)
                        let delayNs = UInt64(200_000_000 * Int(pow(2.0, Double(attempt - 1))))
                        try await Task.sleep(nanoseconds: delayNs)
                    }
                }
            }
        }

        // Assemble final list preserving original order where we have songs.
        var ordered: [Song] = []
        for id in ids {
            if let song = songCache[id] {
                ordered.append(song)
            }
        }
        return ordered
    }

    /// Public wrapper to fetch songs by canonical UUIDs while preserving input order
    func fetchSongsByIdsOrdered(_ ids: [UUID]) async throws -> [Song] {
        guard !ids.isEmpty else { return [] }
        let idStrings = ids.map { $0.uuidString }
        return try await fetchSongsByIds(ids: idStrings)
    }

    // MARK: - New Releases Cache (Region + Week)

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
    
    private init() {
        let supabaseUrlString = AppConfig.shared.supabaseUrl
        let supabaseAnonKey = AppConfig.shared.supabaseAnonKey
        

        
        guard let supabaseUrl = URL(string: supabaseUrlString) else {

            fatalError("Supabase configuration missing")
        }
        
        // Validate configuration
        if !AppConfig.shared.isConfigurationValid {
            fatalError("Supabase configuration invalid: \(AppConfig.shared.configurationError ?? "Unknown error")")
        }
        
        // Configure a custom URLSession with a 15-second timeout
        let sessionConfiguration = URLSessionConfiguration.default
        sessionConfiguration.timeoutIntervalForRequest = 60.0
        let customSession = URLSession(configuration: sessionConfiguration)


        self.client = SupabaseClient(
            supabaseURL: supabaseUrl,
            supabaseKey: supabaseAnonKey,
            options: .init(
                global: .init(
                    session: customSession
                )
            )
        )

    }

    // MARK: - Realtime Auth Binding
    func configureRealtimeAuthForCurrentSession() {
        if let accessToken = authService.session?.accessToken {
            // Ensure Realtime uses the user JWT for the next connect/subscribe
            print("[SupabaseService][Realtime] setAuth token prefix=\(accessToken.prefix(8))")
            client.realtime.setAuth(accessToken)
        } else {
            // No user session → drop realtime connections so we don't keep anon sockets around
            print("[SupabaseService][Realtime] no session; disconnecting realtime")
            client.realtime.disconnect()
            // Clear any cached channels
            messageChannels.removeAll()
            allMessagesChannel = nil
        }
    }
    
    // MARK: - Music Listening
    
    func trackListening(entry: ListeningHistory) -> AnyPublisher<Void, Error> {
        // Session type implementation pending
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        
        do {
            request.httpBody = try encoder.encode(entry)
        } catch {
            return Fail(error: error).eraseToAnyPublisher()
        }
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map { _ in () }
            .mapError { $0 as Error }
            .eraseToAnyPublisher()
    }
    
    func fetchUserListeningHistory(userID: String) -> AnyPublisher<[ListeningHistory], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        // Use user access token for RLS; fall back to anon if missing (shouldn't happen due to guard)
        if let accessToken = AuthService.shared.session?.accessToken {
            request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        } else {
            request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        }
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchFriendsListeningActivity() -> AnyPublisher<[ListeningHistory], Error> {
        guard let session = AuthService.shared.session else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would use a JOIN query in actual Supabase
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": session.user.id.uuidString]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Genre and Trending
    
    func fetchTrendingSongs(genre: String? = nil, limit: Int = 20) -> AnyPublisher<[Song], Error> {
        let urlString = "\(supabaseUrl)/rest/v1/rpc/get_trending_songs"
        var body: [String: Any] = ["limit": limit]
        
        if let genre = genre {
            body["genre"] = genre
        }
        
        let url = URL(string: urlString)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [Song].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchTrendingSongsAsync(genre: String? = nil, limit: Int = 20) async throws -> [Song] {
        let urlString = "\(supabaseUrl)/rest/v1/rpc/get_trending_songs"
        var body: [String: Any] = ["limit": limit]
        
        if let genre = genre {
            body["genre"] = genre
        }
        
        let url = URL(string: urlString)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([Song].self, from: data)
    }
    
    
    func fetchUserProfile(userID: String) -> AnyPublisher<User, Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(userID)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [User].self, decoder: JSONDecoder())
            .compactMap { $0.first }
            .eraseToAnyPublisher()
    }
    
    func fetchUserProfileAsync(userId: String) async throws -> Profile {
        let response: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .execute()
            .value
        
        guard let profile = response.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "User not found"])
        }
        
        return profile
    }
    
    func fetchConversations() -> AnyPublisher<[Conversation], Error> {
        guard let userId = authService.session?.user.id.uuidString else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        print("[SupabaseService][DM] fetchConversations via SDK for user=\(userId.prefix(8))")
        return Future { promise in
            Task {
                do {
                    let conversations: [Conversation] = try await self.client.database
                        .from("conversations")
                        .select("id, participantIds:participant_ids, updatedAt:updated_at")
                        .contains("participant_ids", value: [userId])
                        .order("updated_at", ascending: false)
                        .execute()
                        .value
                    print("[SupabaseService][DM] fetchConversations count=\(conversations.count)")
                    promise(.success(conversations))
                } catch {
                    print("[SupabaseService][Error][DM] fetchConversations failed: \(error)")
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    func fetchDirectMessages(conversationID: String) -> AnyPublisher<[DirectMessage], Error> {
        print("[SupabaseService][DM] fetchDirectMessages via SDK convo=\(conversationID.prefix(8))")
        return Future { promise in
            Task {
                do {
                    let messages: [DirectMessage] = try await self.client.database
                        .from("direct_messages")
                        .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                        .eq("conversation_id", value: conversationID)
                        .order("timestamp", ascending: true)
                        .execute()
                        .value
                    print("[SupabaseService][DM] fetchDirectMessages count=\(messages.count)")
                    promise(.success(messages))
                } catch {
                    print("[SupabaseService][Error][DM] fetchDirectMessages failed: \(error)")
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }

    /// Fetch direct messages with pagination support. Returns messages in ascending (oldest->newest) order.
    func fetchDirectMessages(conversationID: String, limit: Int, before: Date? = nil) -> AnyPublisher<[DirectMessage], Error> {
        print("[SupabaseService][DM] fetchDirectMessages paged convo=\(conversationID.prefix(8)) limit=\(limit) before=\(before?.iso8601String ?? "nil")")
        return Future { promise in
            Task {
                do {
                    let base = self.client.database
                        .from("direct_messages")
                        .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
                        .eq("conversation_id", value: conversationID)

                    let filtered = {
                        if let before = before {
                            return base.lt("timestamp", value: before.iso8601String)
                        } else {
                            return base
                        }
                    }()

                    let rowsQuery = filtered
                        .order("timestamp", ascending: false)
                        .limit(limit)

                    var messages: [DirectMessage] = try await rowsQuery.execute().value
                    // Reverse to chronological ascending for UI
                    messages.reverse()
                    print("[SupabaseService][DM] fetchDirectMessages paged count=\(messages.count)")
                    promise(.success(messages))
                } catch {
                    print("[SupabaseService][Error][DM] fetchDirectMessages paged failed: \(error)")
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }
    
    
    
    func createOrGetConversation(withUserID otherUserID: String) -> AnyPublisher<Conversation, Error> {
        guard let session = AuthService.shared.session else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // First check if conversation exists
        let me = session.user.id.uuidString
        let twoParticipantArray = "{\"\(me)\",\"\(otherUserID)\"}"
        let encodedTwoParticipantArray = twoParticipantArray.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? twoParticipantArray
        let checkUrl = URL(string: "\(supabaseUrl)/rest/v1/conversations?participant_ids=cs.\(encodedTwoParticipantArray)")!
        print("[SupabaseService] createOrGetConversation check URL=\(checkUrl.absoluteString)")
        var checkRequest = URLRequest(url: checkUrl)
        if let accessToken = AuthService.shared.session?.accessToken {
            checkRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        } else {
            checkRequest.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        }
        checkRequest.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: checkRequest)
            .map(\.data)
            .handleEvents(receiveOutput: { data in
                if let json = String(data: data, encoding: .utf8) {
                    print("[SupabaseService] createOrGetConversation check response=\(json)")
                }
            })
            .decode(type: [Conversation].self, decoder: {
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .convertFromSnakeCase
                // Accept ISO8601 with and without fractional seconds
                decoder.dateDecodingStrategy = .custom { decoder in
                    let container = try decoder.singleValueContainer()
                    let dateString = try container.decode(String.self)

                    // Formatter with fractional seconds
                    let f1 = ISO8601DateFormatter()
                    f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    if let d1 = f1.date(from: dateString) {
                        return d1
                    }

                    // Fallback: standard internet date time
                    let f2 = ISO8601DateFormatter()
                    f2.formatOptions = [.withInternetDateTime]
                    if let d2 = f2.date(from: dateString) {
                        return d2
                    }

                    // If parsing fails, throw a decoding error
                    throw DecodingError.dataCorrupted(
                        DecodingError.Context(
                            codingPath: decoder.codingPath,
                            debugDescription: "Expected ISO8601 date (with or without fractional seconds)")
                    )
                }
                return decoder
            }())
            .flatMap { conversations -> AnyPublisher<Conversation, Error> in
                if let existingConversation = conversations.first {
                    return Just(existingConversation)
                        .setFailureType(to: Error.self)
                        .eraseToAnyPublisher()
                } else {
                    // Create new conversation (request server to return the created row)
                    let createUrl = URL(string: "\(self.supabaseUrl)/rest/v1/conversations?select=*")!
                    print("[SupabaseService] createOrGetConversation create URL=\(createUrl.absoluteString)")
                    var createRequest = URLRequest(url: createUrl)
                    createRequest.httpMethod = "POST"
                    createRequest.addValue("application/json", forHTTPHeaderField: "Content-Type")
                    createRequest.addValue("return=representation", forHTTPHeaderField: "Prefer")
                    if let accessToken = AuthService.shared.session?.accessToken {
                        createRequest.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                    } else {
                        createRequest.addValue("Bearer \(self.supabaseKey)", forHTTPHeaderField: "Authorization")
                    }
                    createRequest.addValue(self.supabaseKey, forHTTPHeaderField: "apikey")
                    
                    let now = ISO8601DateFormatter().string(from: Date())
                    let body: [String: Any] = [
                        "participant_ids": [session.user.id.uuidString, otherUserID],
                        "updated_at": now,
                        "created_at": now
                    ]
                    createRequest.httpBody = try? JSONSerialization.data(withJSONObject: body)
                    if let bodyString = String(data: createRequest.httpBody ?? Data(), encoding: .utf8) {
                        print("[SupabaseService] createOrGetConversation create body=\(bodyString)")
                    }
                    
                    return URLSession.shared.dataTaskPublisher(for: createRequest)
                        .mapError { $0 as Error }
                        .flatMap { data, response -> AnyPublisher<Conversation, Error> in
                            if let http = response as? HTTPURLResponse {
                                print("[SupabaseService] createOrGetConversation create status=\(http.statusCode) length=\(data.count)")
                            }
                            // If server returned the row JSON, decode it
                            if !data.isEmpty {
                                if let json = String(data: data, encoding: .utf8) {
                                    print("[SupabaseService] createOrGetConversation create response=\(json)")
                                }
                                let decoder = JSONDecoder()
                                decoder.keyDecodingStrategy = .convertFromSnakeCase
                                decoder.dateDecodingStrategy = .iso8601
                                return Just(data)
                                    .setFailureType(to: Error.self)
                                    .decode(type: Conversation.self, decoder: decoder)
                                    .mapError { $0 as Error }
                                    .eraseToAnyPublisher()
                            }
                            // Fallback: empty body (201 No Content) → re-query using the same check URL
                            print("[SupabaseService] createOrGetConversation empty body; falling back to check fetch")
                            var fallbackCheck = URLRequest(url: checkUrl)
                            if let accessToken = AuthService.shared.session?.accessToken {
                                fallbackCheck.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                            } else {
                                fallbackCheck.addValue("Bearer \(self.supabaseKey)", forHTTPHeaderField: "Authorization")
                            }
                            fallbackCheck.addValue(self.supabaseKey, forHTTPHeaderField: "apikey")
                            let decoder = JSONDecoder()
                            decoder.keyDecodingStrategy = .convertFromSnakeCase
                            decoder.dateDecodingStrategy = .iso8601
                            return URLSession.shared.dataTaskPublisher(for: fallbackCheck)
                                .mapError { $0 as Error }
                                .map(\.data)
                                .handleEvents(receiveOutput: { data in
                                    if let json = String(data: data, encoding: .utf8) {
                                        print("[SupabaseService] createOrGetConversation fallback check response=\(json)")
                                    }
                                })
                                .decode(type: [Conversation].self, decoder: decoder)
                                .mapError { $0 as Error }
                                .tryMap { list in
                                    guard let convo = list.first else {
                                        throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Conversation not found after insert"])
                                    }
                                    return convo
                                }
                                .mapError { $0 as Error }
                                .eraseToAnyPublisher()
                        }
                        .handleEvents(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                print("[SupabaseService][Error] createOrGetConversation create flow failed: \(error)")
                            }
                        })
                        .eraseToAnyPublisher()
                }
            }
            .eraseToAnyPublisher()
    }

    // MARK: - Direct Messages (Async helpers)

    /// Send a direct message (async) using the current authenticated user as sender
    func sendDirectMessageAsync(conversationId: String, content: String, messageType: String? = nil, attachment: MessageAttachment? = nil) async throws -> DirectMessage {
        // Content filter
        let filter = ContentFilterService.shared.filterContent(content)
        guard filter.isAppropriate else {
            throw NSError(domain: "SupabaseService", code: 400, userInfo: [NSLocalizedDescriptionKey: filter.errorMessage ?? "Inappropriate content"])
        }
        guard let userId = authService.session?.user.id.uuidString else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct Insert: Encodable {
            let id: String
            let conversation_id: String
            let sender_id: String
            let content: String
            let timestamp: String
            let is_read: Bool
            let message_type: String?
            let attachment: EncodableValue?
        }

        let newId = UUID().uuidString
        let attachmentValue: EncodableValue? = attachment.map { EncodableValue($0) }

        let insert = Insert(
            id: newId,
            conversation_id: conversationId,
            sender_id: userId,
            content: content,
            timestamp: Date().iso8601,
            is_read: false,
            message_type: messageType,
            attachment: attachmentValue
        )

        // Insert message
        try await client.database
            .from("direct_messages")
            .insert(insert)
            .execute()

        // Return minimal local model (optimistic)
        let decoder = ISO8601DateFormatter()
        let ts = decoder.date(from: insert.timestamp) ?? Date()
        let attachmentObj: MessageAttachment? = attachment
        return DirectMessage(id: newId, conversationId: conversationId, senderId: userId, content: content, timestamp: ts, isRead: false, messageType: messageType, attachment: attachmentObj)
    }

    /// Mark all messages in a conversation as read for the current user
    func markMessagesRead(conversationId: String) async throws {
        guard let userId = authService.session?.user.id.uuidString else { throw DataExportError.notAuthenticated }
        _ = try await client.database
            .from("direct_messages")
            .update(["is_read": true])
            .eq("conversation_id", value: conversationId)
            .neq("sender_id", value: userId)
            .eq("is_read", value: false)
            .execute()
    }

    /// Count unread messages across all conversations for the current user
    func fetchTotalUnreadMessages() async throws -> Int {
        guard let userId = authService.session?.user.id.uuidString else { return 0 }
        print("[DM][Unread] fetchTotalUnreadMessages for user=\(userId.prefix(8))")

        // Get my conversations first
        let convos: [Conversation] = try await client.database
            .from("conversations")
            .select("id, participantIds:participant_ids, updatedAt:updated_at")
            .contains("participant_ids", value: [userId])
            .execute()
            .value
        print("[DM][Unread] conversations count=\(convos.count)")

        guard !convos.isEmpty else { return 0 }
        let convoIds = Set(convos.map { $0.id })

        // Fetch unread messages and count client-side to avoid complex server filters
        let unread: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("id, conversationId:conversation_id, senderId:sender_id, content, timestamp, isRead:is_read, messageType:message_type, attachment")
            .in("conversation_id", values: Array(convoIds))
            .eq("is_read", value: false)
            .execute()
            .value
        print("[DM][Unread] unread fetched (all senders) count=\(unread.count)")

        let otherSenderUnread = unread.filter { $0.senderId.lowercased() != userId.lowercased() }
        let total = otherSenderUnread.count
        print("[DM][Unread] unread from others count=\(total)")

        // Optional: per-conversation sample breakdown (top 5)
        var perConvo: [String: Int] = [:]
        for msg in otherSenderUnread { perConvo[msg.conversationId, default: 0] += 1 }
        let top5 = perConvo.sorted { $0.value > $1.value }.prefix(5)
        if !top5.isEmpty {
            let preview = top5.map { "\($0.key.prefix(6)):\($0.value)" }.joined(separator: ", ")
            print("[DM][Unread] top convos: \(preview)")
        }
        return total
    }
    
    /// Fetch recently messaged people for share sheet
    func fetchRecentlyMessaged(limit: Int = 8) async throws -> [Profile] {
        guard let userId = authService.session?.user.id.uuidString else { 
            print("[SupabaseService] fetchRecentlyMessaged: Not authenticated")
            return [] 
        }
        
        print("[SupabaseService] fetchRecentlyMessaged for user \(userId.prefix(8))")
        
        // Try conversations approach first
        do {
            let profiles = try await fetchRecentlyMessagedFromConversations(userId: userId, limit: limit)
            if !profiles.isEmpty {
                print("[SupabaseService] fetchRecentlyMessaged returning \(profiles.count) profiles from conversations")
                return profiles
            }
        } catch {
            print("[SupabaseService] Conversations approach failed: \(error), trying direct messages approach")
        }
        
        // Fallback to direct messages approach
        return try await fetchRecentlyMessagedFromDirectMessages(userId: userId, limit: limit)
    }
    
    private func fetchRecentlyMessagedFromConversations(userId: String, limit: Int) async throws -> [Profile] {
        // Get conversations ordered by most recent activity
        let conversations: [Conversation] = try await client.database
            .from("conversations")
            .select("id, participantIds:participant_ids, updatedAt:updated_at")
            .contains("participant_ids", value: [userId])
            .order("updated_at", ascending: false)
            .limit(limit * 2) // Get more than needed in case some fail to resolve
            .execute()
            .value
        
        print("[SupabaseService] Found \(conversations.count) recent conversations")
        
        var recentProfiles: [Profile] = []
        
        for conversation in conversations {
            print("[SupabaseService] Processing conversation \(conversation.id) with participants: \(conversation.participantIds)")
            
            // Find the other participant (not the current user) - use case-insensitive comparison
            let userIdLower = userId.lowercased()
            let otherParticipantIds = conversation.participantIds.filter { $0.lowercased() != userIdLower }
            
            print("[SupabaseService] Other participants after filtering: \(otherParticipantIds)")
            
            guard let otherParticipantId = otherParticipantIds.first else {
                print("[SupabaseService] No other participant found in conversation \(conversation.id) - this might be a solo conversation")
                continue
            }
            
            do {
                print("[SupabaseService] Fetching profile for user \(otherParticipantId.prefix(8))")
                let profile = try await fetchUserProfileAsync(userId: otherParticipantId)
                recentProfiles.append(profile)
                print("[SupabaseService] Added recent contact: \(profile.displayName ?? profile.username ?? "Unknown") (id: \(profile.id.prefix(8)))")
                
                // Stop when we have enough
                if recentProfiles.count >= limit {
                    break
                }
            } catch {
                print("[SupabaseService] Failed to fetch profile for \(otherParticipantId): \(error)")
                continue
            }
        }
        
        return recentProfiles
    }
    
    private func fetchRecentlyMessagedFromDirectMessages(userId: String, limit: Int) async throws -> [Profile] {
        print("[SupabaseService] Using direct messages approach to find recent contacts")
        
        // Get unique sender IDs from direct messages I've received, ordered by most recent
        let incomingMessages: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("senderId:sender_id, timestamp")
            .neq("sender_id", value: userId) // Messages from others
            .order("timestamp", ascending: false)
            .limit(limit * 10) // Get more to find unique senders
            .execute()
            .value
        
        // Get unique sender IDs from direct messages I've sent, ordered by most recent  
        let outgoingMessages: [DirectMessage] = try await client.database
            .from("direct_messages")
            .select("conversationId:conversation_id, timestamp")
            .eq("sender_id", value: userId) // Messages I sent
            .order("timestamp", ascending: false)
            .limit(limit * 10) // Get more to analyze conversations
            .execute()
            .value
        
        // Get conversation details for my outgoing messages to find recipients
        var recipientIds: Set<String> = []
        for message in outgoingMessages {
            do {
                let conversations: [Conversation] = try await client.database
                    .from("conversations")
                    .select("participantIds:participant_ids")
                    .eq("id", value: message.conversationId)
                    .execute()
                    .value
                
                if let conversation = conversations.first {
                    let userIdLower = userId.lowercased()
                    let otherParticipants = conversation.participantIds.filter { $0.lowercased() != userIdLower }
                    recipientIds.formUnion(otherParticipants)
                }
            } catch {
                print("[SupabaseService] Failed to get conversation for message: \(error)")
            }
        }
        
        // Combine senders from incoming messages with recipients from outgoing messages
        let senderIds = Set(incomingMessages.map { $0.senderId })
        let allContactIds = Array(senderIds.union(recipientIds))
        
        print("[SupabaseService] Found \(allContactIds.count) unique contacts from direct messages")
        
        var recentProfiles: [Profile] = []
        for contactId in allContactIds.prefix(limit) {
            do {
                let profile = try await fetchUserProfileAsync(userId: contactId)
                recentProfiles.append(profile)
                print("[SupabaseService] Added recent contact: \(profile.displayName ?? profile.username ?? "Unknown") (id: \(profile.id.prefix(8)))")
            } catch {
                print("[SupabaseService] Failed to fetch profile for \(contactId): \(error)")
            }
        }
        
        return recentProfiles
    }

    // MARK: - Realtime Messaging
    func subscribeToMessages(conversationId: String, onInsert: @escaping (DirectMessage) -> Void) async {
        // Guard: avoid duplicate channels
        if messageChannels[conversationId] != nil { return }
        // Ensure we have a user session so Realtime uses the correct JWT
        guard let token = authService.session?.accessToken else {
            print("[SupabaseService][Realtime][DM] No session; skipping subscribe for convo=\(conversationId)")
            return
        }

        // Connect realtime and create channel
        print("[SupabaseService][Realtime][DM] Connecting, token prefix=\(token.prefix(8))")
        client.realtime.setAuth(token)
        client.realtime.connect()
        let channel = client.realtime.channel("realtime:public:direct_messages")

        channel.on(
            "postgres_changes",
            filter: ChannelFilter(
                event: "INSERT",
                schema: "public",
                table: "direct_messages",
                filter: "conversation_id=eq.\(conversationId)"
            )
        ) { message in
            // Decode payload
            if let record = message.payload["record"] as? [String: Any] {
                if let msg = Self.decodeDirectMessage(from: record) {
                    Task { @MainActor in onInsert(msg) }
                }
            }
        }

        await channel.subscribe()
        messageChannels[conversationId] = channel
    }

    func unsubscribeFromMessages(conversationId: String) {
        if let channel = messageChannels[conversationId] {
            channel.unsubscribe()
            messageChannels.removeValue(forKey: conversationId)
        }
    }

    private static func decodeDirectMessage(from dict: [String: Any]) -> DirectMessage? {
        guard let id = dict["id"] as? String,
              let conversationId = dict["conversation_id"] as? String,
              let senderId = dict["sender_id"] as? String,
              let content = dict["content"] as? String,
              let timestampString = dict["timestamp"] as? String,
              let isRead = dict["is_read"] as? Bool else { return nil }
        let formatter = ISO8601DateFormatter()
        let ts = formatter.date(from: timestampString) ?? Date()
        var attachmentObj: MessageAttachment? = nil
        if let attachmentAny = dict["attachment"] {
            if let jsonString = attachmentAny as? String, let data = jsonString.data(using: .utf8) {
                attachmentObj = try? JSONDecoder().decode(MessageAttachment.self, from: data)
            } else if JSONSerialization.isValidJSONObject(attachmentAny),
                      let data = try? JSONSerialization.data(withJSONObject: attachmentAny) {
                attachmentObj = try? JSONDecoder().decode(MessageAttachment.self, from: data)
            }
        }
        let messageType = dict["message_type"] as? String
        return DirectMessage(id: id, conversationId: conversationId, senderId: senderId, content: content, timestamp: ts, isRead: isRead, messageType: messageType, attachment: attachmentObj)
    }

    // Wrapper to encode arbitrary JSON values when using PostgREST insert
    struct EncodableValue: Encodable {
        let value: Any
        init(_ value: Any) { self.value = value }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if let v = value as? Encodable {
                if let v = v as? String { try container.encode(v) }
                else if let v = v as? Int { try container.encode(v) }
                else if let v = v as? Double { try container.encode(v) }
                else if let v = v as? Bool { try container.encode(v) }
                else if let v = v as? [Encodable] {
                    // Fallback encode array via JSONSerialization
                    let data = try JSONSerialization.data(withJSONObject: v.map { $0 }, options: [])
                    let text = String(data: data, encoding: .utf8)
                    try container.encode(text)
                } else {
                    let data = try JSONEncoder().encode(AnyEncodable(value))
                    let text = String(data: data, encoding: .utf8)
                    try container.encode(text)
                }
            } else {
                let data = try JSONSerialization.data(withJSONObject: value, options: [])
                let text = String(data: data, encoding: .utf8)
                try container.encode(text)
            }
        }
    }

    struct AnyEncodable: Encodable {
        private let _encode: (Encoder) throws -> Void
        init(_ encodable: Any) {
            if let enc = encodable as? Encodable {
                _encode = { try enc.encode(to: $0) }
            } else {
                _encode = { encoder in
                    var container = encoder.singleValueContainer()
                    try container.encodeNil()
                }
            }
        }
        func encode(to encoder: Encoder) throws { try _encode(encoder) }
    }

    // Subscribe to all message inserts (used for conversation list refresh)
    func subscribeToAllMessages(onInsert: @escaping (DirectMessage) -> Void) async {
        if allMessagesChannel != nil { return }
        client.realtime.connect()
        let channel = client.realtime.channel("realtime:public:direct_messages")
        channel.on(
            "postgres_changes",
            filter: ChannelFilter(
                event: "INSERT",
                schema: "public",
                table: "direct_messages"
            )
        ) { message in
            if let record = message.payload["record"] as? [String: Any],
               let msg = Self.decodeDirectMessage(from: record) {
                Task { @MainActor in onInsert(msg) }
            }
        }
        await channel.subscribe()
        allMessagesChannel = channel
    }

    func unsubscribeFromAllMessages() {
        allMessagesChannel?.unsubscribe()
        allMessagesChannel = nil
    }

    // MARK: - Music Platform Integration

    func fetchMusicPlatforms() -> AnyPublisher<[MusicPlatform], Error> {
        let url = URL(string: "\(supabaseUrl)/rest/v1/music_platforms?select=*&is_active=eq.true")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [MusicPlatform].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }

    
    func fetchUserPlatformConnections() -> AnyPublisher<[PlatformConnection], Error> {
        guard let session = AuthService.shared.session else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(session.user.id.uuidString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [PlatformConnection].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    func fetchUserPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        return try await client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: session.user.id.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }
    
    func updatePrimaryMusicPlatform(platformID: String) -> AnyPublisher<User, Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/profiles?id=eq.\(AuthService.shared.session?.user.id.uuidString ?? "")")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["primary_music_platform": platformID]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .mapError { $0 as Error }
            .flatMap { _ -> AnyPublisher<User, Error> in
                return self.fetchUserProfile(userID: AuthService.shared.session?.user.id.uuidString ?? "")
            }
            .eraseToAnyPublisher()
    }
    
    func syncMusicPlatformHistory() -> AnyPublisher<[ListeningHistory], Error> {
        guard AuthService.shared.session != nil else {
            return Fail(error: NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"]))
                .eraseToAnyPublisher()
        }
        
        // This would call a server function that handles syncing with music platform APIs
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/sync_music_platform_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let body: [String: Any] = ["user_id": AuthService.shared.session?.user.id.uuidString ?? ""]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [ListeningHistory].self, decoder: JSONDecoder())
            .eraseToAnyPublisher()
    }
    
    // MARK: - Async Methods
    
    func trackListeningAsync(entry: ListeningHistory) async throws {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(entry)
        
        let (_, _) = try await URLSession.shared.data(for: request)
    }
    
    func fetchFriendsListeningActivityAsync() async throws -> [ListeningHistory] {
        // Try to get the current user session properly
        do {
            let session = try await client.auth.session
            let userId = session.user.id
            
            // For now, return an empty array since this is a mock endpoint
            // In a real implementation, this would query the database for friends' activity
            return []
            
            // Commented out the original implementation that was causing the crash:
            /*
            let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_friends_listening")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.addValue("application/json", forHTTPHeaderField: "Content-Type")
            request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
            request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
            
            let body: [String: Any] = ["user_id": userId.uuidString]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            
            let (data, _) = try await URLSession.shared.data(for: request)
            return try JSONDecoder().decode([ListeningHistory].self, from: data)
            */
        } catch {
            // If user is not authenticated, return empty array instead of crashing
    
            return []
        }
    }
    
    func signOutAsync() async throws {
        let url = URL(string: "\(supabaseUrl)/auth/v1/logout")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (_, _) = try await URLSession.shared.data(for: request)
        AuthService.shared.session = nil
    }
    
    enum SupabaseServiceError: Error {
        case profileNotFound
    }
    
    func fetchUserListeningHistoryAsync(userID: String) async throws -> [ListeningHistory] {
        let url = URL(string: "\(supabaseUrl)/rest/v1/listening_history?user_id=eq.\(userID)&order=timestamp.desc")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode([ListeningHistory].self, from: data)
    }
    
    // MARK: - Platform Connections
    
    func fetchPlatformConnectionsAsync() async throws -> [PlatformConnection] {
        guard AuthService.shared.session != nil else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        let userIdString = AuthService.shared.session?.user.id.uuidString ?? ""
        let url = URL(string: "\(supabaseUrl)/rest/v1/platform_connections?user_id=eq.\(userIdString)")!
        var request = URLRequest(url: url)
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        
        let (data, _) = try await URLSession.shared.data(for: request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([PlatformConnection].self, from: data)
    }
    

    // MARK: - Platform Connection Operations
    
    func savePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .insert(connection)
            .execute()
    }
    
    func fetchPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .eq("is_active", value: true)
            .execute()
            .value
    }
    
    func fetchAllPlatformConnections(userId: UUID) async throws -> [PlatformConnection] {
        return try await client
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .execute()
            .value
    }
    
    func updatePlatformConnection(_ connection: PlatformConnection) async throws {
        try await client
            .from("platform_connections")
            .update(connection)
            .eq("id", value: connection.id)
            .execute()
    }
    

    // MARK: - Listening History Operations
    
    func saveListeningHistory<T: Codable>(_ history: T) async throws {
        try await client.database
            .from("listening_history")
            .insert(history)
            .execute()
        
        // ULTRA-FAST: Clear listening history cache when new data is added
        listeningHistoryCache.removeAll()
    }
    
    /// Clear the listening history cache for a specific user or all users
    func clearListeningHistoryCache(for userId: UUID? = nil) {
        if let userId = userId {
            // Clear cache for specific user
            let keysToRemove = listeningHistoryCache.keys.filter { $0.hasPrefix(userId.uuidString) }
            for key in keysToRemove {
                listeningHistoryCache.removeValue(forKey: key)
            }
        } else {
            // Clear all cache
            listeningHistoryCache.removeAll()
        }
    }
    
    // ULTRA-FAST: Simple cache for listening history to avoid repeated API calls
    private var listeningHistoryCache: [String: (data: [ListeningHistory], timestamp: Date)] = [:]
    private let listeningHistoryCacheDuration: TimeInterval = 300 // 5 minutes
    
    /// Check if listening history is cached for a given key
    func hasListeningHistoryCache(for cacheKey: String) async -> Bool {
        if let cached = listeningHistoryCache[cacheKey],
           Date().timeIntervalSince(cached.timestamp) < listeningHistoryCacheDuration {
            return true
        }
        return false
    }
    
    /// Clear listening history cache for a specific user
    func clearListeningHistoryCache(for userId: UUID) {
        // Clear all cache entries for this user
        let keysToRemove = listeningHistoryCache.keys.filter { $0.contains(userId.uuidString) }
        for key in keysToRemove {
            listeningHistoryCache.removeValue(forKey: key)
        }
    }
    
    /// Clear all listening history caches
    func clearAllListeningHistoryCaches() {
        listeningHistoryCache.removeAll()
    }
    
    func fetchListeningHistory(userId: UUID, limit: Int = 50, offset: Int = 0) async throws -> [ListeningHistory] {
        // ULTRA-FAST: Check cache first for instant response
        let cacheKey = "\(userId.uuidString)_\(limit)_\(offset)"
        if let cached = listeningHistoryCache[cacheKey],
           Date().timeIntervalSince(cached.timestamp) < listeningHistoryCacheDuration {
            return cached.data
        }
        
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles!user_id(*), music_platforms(*)")
            .eq("user_id", value: userId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .range(from: offset, to: offset + limit - 1)
            .execute()
            .value
        
        // Filter out blocked songs
        let filteredResponse = await filterBlockedSongs(response, for: userId)
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        let normalizedResponse = normalizeListeningHistoryArtworkUrls(filteredResponse)
        
        // ULTRA-FAST: Cache the result for future requests
        listeningHistoryCache[cacheKey] = (data: normalizedResponse, timestamp: Date())
        
        return normalizedResponse
    }

    // PERFORMANCE: Batched check for users who have any listening history
    /// Returns a Set of user_id strings (lowercased) for users who have at least one listening_history row.
    /// Optimized to perform a single IN query instead of N sequential lookups.
    func getUsersWhoHaveTracked(userIds: [UUID]) async throws -> Set<String> {
        guard !userIds.isEmpty else { return [] }
        #if DEBUG
        let __perf_start = CFAbsoluteTimeGetCurrent()
        #endif
        // Use server-side DISTINCT via RPC to avoid row-cap bias and heavy-listener skew.
        // Chunk requests to stay under payload limits for very large following lists.
        struct RPCParams: Encodable { let p_user_ids: [String] }
        var distinctUserIdsLower: Set<String> = []
        let chunkSize = 200
        var idx = 0
        while idx < userIds.count {
            let end = min(idx + chunkSize, userIds.count)
            let chunk = Array(userIds[idx..<end]).map { $0.uuidString }
            let rows: [String] = try await client.database
                .rpc("get_users_who_have_tracked", params: RPCParams(p_user_ids: chunk))
                .execute()
                .value
            for id in rows { distinctUserIdsLower.insert(id.lowercased()) }
            idx = end
        }
        #if DEBUG
        let __perf_ms = (CFAbsoluteTimeGetCurrent() - __perf_start) * 1000
        print(String(format: "PERF Supabase.batched_hasEverTracked: %.1f ms (in=%d, out=%d)", __perf_ms, userIds.count, distinctUserIdsLower.count))
        #endif
        return distinctUserIdsLower
    }
    
    func getListeningHistoryCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("listening_history")
            .select("id", count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()
        return response.count ?? 0
    }
    
    func deleteListeningHistoryEntry(entryId: UUID) async throws {
        let userId = try await client.auth.session.user.id
        try await client.database
            .from("listening_history")
            .delete()
            .eq("id", value: entryId.uuidString)
            .eq("user_id", value: userId.uuidString) // Ensure user can only delete their own entries
            .execute()
    }
    
    // PERFORMANCE OPTIMIZATION: Bulk fetch most recent listening history for multiple users
    func fetchBulkMostRecentListeningHistory(userIds: [UUID]) async throws -> [ListeningHistory] {
        guard !userIds.isEmpty else { return [] }
        
        let userIdStrings = userIds.map { $0.uuidString }
        
        // Use window function to get the most recent song for each user
        // This is much more efficient than individual queries
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*), user:profiles!user_id(*), music_platforms(*)")
            .in("user_id", values: userIdStrings)
            .order("timestamp", ascending: false)
            .execute()
            .value
        
        // Normalize artwork URLs for songs to fix musicKit:// URL issues
        return normalizeListeningHistoryArtworkUrls(response)
    }
    
    /// Normalizes artwork URLs for songs in listening history loaded from database
    private func normalizeListeningHistoryArtworkUrls(_ histories: [ListeningHistory]) -> [ListeningHistory] {
        return histories.map { history in
            guard var song = history.song else { return history }
            
            // Apply artwork URL normalization
            if song.albumArtUrl.hasPrefix("musicKit://") {
        
                // User-specific URLs won't work cross-user, return empty to trigger fallback in UI
                song = Song(
                    id: song.id,
                    title: song.title,
                    artist: song.artist,
                    album: song.album,
                    albumArtUrl: "", // Empty URL will trigger fallback in MusicArtworkView
                    duration: song.duration,
                    genre: song.genre,
                    releaseDate: song.releaseDate,
                    createdAt: song.createdAt,
                    spotifyId: song.spotifyId,
                    appleMusicId: song.appleMusicId,
                    previewUrl: song.previewUrl,
                    externalUrls: song.externalUrls,
                    playedAt: song.playedAt,
                    isrc: song.isrc
                )
            }
            
            // Create new ListeningHistory with normalized song
            return ListeningHistory(
                id: history.id,
                userId: history.userId,
                songId: history.songId,
                platformId: history.platformId,
                timestamp: history.timestamp,
                durationSeconds: history.durationSeconds,
                importedAt: history.importedAt,
                source: history.source,
                externalReference: history.externalReference,
                shareType: history.shareType,
                shareMessage: history.shareMessage,
                isPromoted: history.isPromoted,
                user: history.user,
                song: song,
                platform: history.platform
            )
        }
    }
    
    // SHARE DISCOVERY: Promote a song from routine listening to intentional sharing
    func promoteToShare(song: Song, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // First, ensure the song is stored in the database
        try await musicService.storeSong(song)
        
        // Get the canonical song ID from the database
        let canonicalSongId = try await musicService.getCanonicalSongId(for: song)
        
        // Fetch existing review for this user/song
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "song")
            .eq("item_id", value: canonicalSongId.uuidString)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }
        
        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: canonicalSongId.uuidString,
            song_id: canonicalSongId.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: song.title,
            artist: song.artist,
            album: song.album,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    // SHARE DISCOVERY: Share an album to friends
    func promoteAlbumToShare(album: Album, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // Fetch existing review for this user/album
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "album")
            .eq("item_id", value: album.id.uuidString)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }
        
        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: album.id.uuidString,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    // SHARE DISCOVERY: Share an artist to friends
    func promoteArtistToShare(artist: String, shareType: ShareType, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // Fetch existing review for this user/artist
        let existing: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("user_id", value: userId.uuidString)
            .eq("item_type", value: "artist")
            .eq("item_id", value: artist)
            .limit(1)
            .execute()
            .value
        let reviewId: String
        if let existingReview = existing.first {
            reviewId = existingReview.id.uuidString
        } else {
            reviewId = UUID().uuidString
        }
        
        // Prepare metadata for the share
        let metadata: [String: Any] = [
            "share_type": shareType.rawValue,
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "artist": artist
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a share record in the reviews table
        let shareRecord = UserFavoriteInsert(
            id: reviewId,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: artist,
            artist: artist,
            album: nil,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Use upsert to prevent duplicates
        try await client.database
            .from("reviews")
            .upsert(shareRecord, onConflict: "user_id,item_type,item_id")
            .execute()
    }
    
    // MARK: - Song Operations
    
    func fetchSong(id: UUID) async throws -> Song {
        return try await client.database
            .from("songs")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }
    
    struct FavoriteArtistInsert: Encodable {
        let user_id: String
        let artist: String
    }
    

    
    // MARK: - Platform Connections
    
    func fetchPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
            .eq("is_active", value: true)
        return try await query.execute().value
    }
    
    func getPlatformConnections() async throws -> [PlatformConnection] {
        let userIdString = try await client.auth.session.user.id
        let query = client.database
            .from("platform_connections")
            .select("*, music_platforms(*)")
            .eq("user_id", value: userIdString)
            .eq("is_active", value: true)
        return try await query.execute().value
    }

    func connectToMusicPlatformAsync(platformID: String, authCode: String) async throws -> PlatformConnection {
        guard let session = AuthService.shared.session else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }

        struct ConnectParams: Encodable {
            let platform_id: String
            let auth_code: String
            let user_id: String
        }

        let params = ConnectParams(
            platform_id: platformID,
            auth_code: authCode,
            user_id: session.user.id.uuidString
        )

        return try await client.functions
            .invoke("connect_music_platform", options: .init(body: params))
    }

    // MARK: - User Activity
    
    func fetchFollowingListeningActivity() async throws -> [ListeningHistory] {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        struct RPCParams: Encodable { let user_id: String }
        let params = RPCParams(user_id: user.id.uuidString)

        return try await client
            .rpc("get_following_listening_activity", params: params)
            .select()
            .execute()
            .value
    }
    
    func fetchRecentReviewsFromUsers(_ userIds: [UUID], currentUserId: UUID? = nil) async throws -> [UserFavorite] {
        guard !userIds.isEmpty else { return [] }
        
        let userIdStrings = userIds.map { $0.uuidString }
        
        var reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: userIdStrings)
            .order("created_at", ascending: false)
            .limit(50)
            .execute()
            .value
        
        // Filter out discovery shares since they're handled separately
        reviews = reviews.filter { review in
            if let metadata = review.itemMetadata,
               let data = metadata.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let shareType = json["share_type"] as? String {
                return shareType != "discovery"
            }
            return true // Keep reviews without share_type metadata
        }
        
        // Filter out reviews from blocked users if currentUserId is provided
        if let currentUserId = currentUserId {
            reviews = await filterBlockedUsers(from: reviews, currentUserId: currentUserId)
        }
        
        return reviews
    }
    
    // MARK: - Block Filtering
    
    /// Filter out reviews from users that the current user has blocked
    private func filterBlockedUsers(from reviews: [UserFavorite], currentUserId: UUID) async -> [UserFavorite] {
        var filteredReviews = reviews
        
        // Get all users that the current user has blocked
        do {
            let blockedProfiles = try await BlockService.shared.getBlockedUsers(for: currentUserId)
            let blockedUserIds = Set(blockedProfiles.compactMap { UUID(uuidString: $0.id) })
            
            // Filter out reviews from blocked users
            filteredReviews = reviews.filter { review in
                guard let reviewUserId = UUID(uuidString: review.userId) else { return true }
                return !blockedUserIds.contains(reviewUserId)
            }
        } catch {
            // If filtering fails, return original reviews
            return reviews
        }
        
        return filteredReviews
    }
    
    /// Filter out profiles from users who have blocked the current user
    private func filterUsersWhoBlockedMe(from profiles: [Profile]) async -> [Profile] {
        var filteredProfiles = profiles
        
        // Get current user ID
        guard let currentUser = authService.session?.user else { return profiles }
        
        do {
            let usersWhoBlockedMe = try await BlockService.shared.getUsersWhoBlockedMe(userId: currentUser.id)
            let usersWhoBlockedMeSet = Set(usersWhoBlockedMe)
            
            // Filter out profiles from users who have blocked the current user
            filteredProfiles = profiles.filter { profile in
                guard let profileUserId = UUID(uuidString: profile.id) else { return true }
                return !usersWhoBlockedMeSet.contains(profileUserId)
            }
        } catch {
            // If filtering fails, return original profiles
            return profiles
        }
        
        return filteredProfiles
    }
    
    // MARK: - Genre and Trending
    
    func fetchTrendingGenres() async throws -> [Genre] {
        // ... existing implementation ...
        return []
    }

    // MARK: - Popular Songs (Daily)
    
    /// Fetch songs with the most plays today
    func fetchMostListenedSongsToday(limit: Int = 10) async throws -> [SongCount] {

        
        // Calendar day start in UTC to avoid timezone skew
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfDayUTC = utcCalendar.startOfDay(for: Date())
        
        let response: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select()
            .gte("timestamp", value: startOfDayUTC)
            .execute()
            .value
        

        
        // Aggregate play counts by song_id (String)
        var songPlayCounts: [String: Int] = [:]
        for entry in response {
            let songId = entry.songId.uuidString
            songPlayCounts[songId, default: 0] += 1
        }
        
        for (id, count) in songPlayCounts.sorted(by: { $0.value > $1.value }) {
        }
        
        // Get top song IDs sorted by play count desc
        let topSongIds = Array(songPlayCounts.sorted { $0.value > $1.value }
            .prefix(limit)
            .map { $0.key })
        
        
        guard !topSongIds.isEmpty else {
            return []
        }
        
        // Fetch song records for those IDs
        let songs: [Song] = try await fetchSongsByIds(ids: topSongIds)
        
        
        // Build lookup and sort songs to preserve order by play count
        var playCountLookup: [String: Int] = [:]
        for (id, count) in songPlayCounts {
            playCountLookup[id] = count
        }
        let sortedSongs = songs.sorted { first, second in
            let firstCount = playCountLookup[first.id.uuidString] ?? 0
            let secondCount = playCountLookup[second.id.uuidString] ?? 0
            return firstCount > secondCount
        }
        
        for song in sortedSongs {
            let count = playCountLookup[song.id.uuidString] ?? 0
        }
        
        
        let songCounts = sortedSongs.map { song in
            SongCount(song: song, count: playCountLookup[song.id.uuidString] ?? 0)
        }
        return songCounts
    }
    
    /// Fetch songs with the most reviews today
    func fetchMostReviewedSongsToday(limit: Int = 10) async throws -> [SongCount] {
        
        // Calendar day start in UTC for reviews
        var utcCalendarReview = Calendar(identifier: .gregorian)
        utcCalendarReview.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfDayUTCReview = utcCalendarReview.startOfDay(for: Date())
        
        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "song")
            .gte("created_at", value: startOfDayUTCReview)
            .execute()
            .value
        
        // Filter to only reviews (has rating or review text) and exclude discovery shares
        let reviewsOnly = response.filter { review in
            let hasContent = review.rating != nil || (review.review != nil && !review.review!.isEmpty)
            let isNotDiscovery = {
                if let metadata = review.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let shareType = json["share_type"] as? String {
                    return shareType != "discovery"
                }
                return true // Keep reviews without share_type metadata
            }()
            return hasContent && isNotDiscovery
        }
        
        // Aggregate by song and count reviews
        var songReviewCounts: [String: (songId: String, reviewCount: Int)] = [:]
        
        for review in reviewsOnly {
            let songId = review.itemId
            
            if let existing = songReviewCounts[songId] {
                songReviewCounts[songId] = (songId: existing.songId, reviewCount: existing.reviewCount + 1)
            } else {
                songReviewCounts[songId] = (songId: songId, reviewCount: 1)
            }
        }
        
        // Sort by review count and get song IDs
        let topSongIds = Array(songReviewCounts.values
            .sorted { $0.reviewCount > $1.reviewCount }
            .prefix(limit)
            .map { $0.songId })
        
        // Fetch the actual songs
        if topSongIds.isEmpty {
            return []
        }
        
        let songs: [Song] = try await fetchSongsByIds(ids: topSongIds)
        
        // Preserve the review-count ordering
        // Build a lookup of song ID -> review count (using the earlier aggregation)
        var reviewCountLookup: [String: Int] = [:]
        for (songId, tuple) in songReviewCounts {
            reviewCountLookup[songId] = tuple.reviewCount
        }

        let sortedSongs = songs.sorted { first, second in
            let firstCount = reviewCountLookup[first.id.uuidString] ?? 0
            let secondCount = reviewCountLookup[second.id.uuidString] ?? 0
            return firstCount > secondCount
        }

        
        let songCounts = sortedSongs.map { song in
            SongCount(song: song, count: reviewCountLookup[song.id.uuidString] ?? 0)
        }
        return songCounts
    }
    
    /// Fetch the most liked review of today
    func fetchMostLikedReviewToday() async throws -> MostLikedReview? {
        
        let today = Calendar.current.startOfDay(for: Date())
        
        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .eq("item_type", value: "song")
            .gte("created_at", value: today)
            .execute()
            .value
        
        // Filter to only reviews with content and exclude discovery shares
        let reviewsWithContent = response.filter { review in
            let hasContent = (review.rating != nil && review.rating! > 0) || (review.review != nil && !review.review!.isEmpty)
            let isNotDiscovery = {
                if let metadata = review.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let shareType = json["share_type"] as? String {
                    return shareType != "discovery"
                }
                return true // Keep reviews without share_type metadata
            }()
            return hasContent && isNotDiscovery
        }
        
        // For now, just return the first review as a placeholder
        // In the future, you might want to implement a like system
        if let firstReview = reviewsWithContent.first {
            // Fetch the song details
            let songId = firstReview.itemId
            let songs: [Song] = try await fetchSongsByIds(ids: [songId])
            
            if let song = songs.first {
                let mostLikedReview = MostLikedReview(
                    review: firstReview,
                    song: song,
                    likeCount: 1 // Placeholder
                )
                return mostLikedReview
            }
        }
        
        return nil
    }
    
    // MARK: - Popular Songs (Weekly)
    
    /// Fetch songs with the most plays during the last 7×24 h **via RPC**
    /// Uses `get_top_songs_rolling_week` which does the aggregation in PostgreSQL.
    func fetchMostListenedSongsThisWeek(limit: Int = 10) async throws -> [SongCount] {
        struct RPCParams: Encodable { let p_limit: Int }
        struct RPCRow: Decodable { let song_id: UUID; let play_count: Int }

        let rows: [RPCRow] = try await client
            .rpc("get_top_songs_rolling_week", params: RPCParams(p_limit: limit))
            .execute()
            .value

        guard !rows.isEmpty else { return [] }

        // Fetch Song records and build lookup
        let songIds = rows.map { $0.song_id.uuidString }
        let songs = try await fetchSongsByIds(ids: songIds)
        let songLookup = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })

        // Preserve RPC ordering
        let songCounts: [SongCount] = rows.compactMap { row in
            guard let song = songLookup[row.song_id] else { return nil }
            return SongCount(song: song, count: row.play_count)
        }

        return songCounts
    }
    
    /// Fetch songs with the most reviews this week
    func fetchMostReviewedSongsThisWeek(limit: Int = 10) async throws -> [SongCount] {
        
        // Calendar week start in UTC for reviews
        var utcCalendarReview = Calendar(identifier: .gregorian)
        utcCalendarReview.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfWeekUTCReview = utcCalendarReview.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        
        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "song")
            .gte("created_at", value: startOfWeekUTCReview)
            .execute()
            .value
        
        // Filter to only reviews (has rating or review text) and exclude discovery shares
        let reviewsOnly = response.filter { review in
            let hasContent = review.rating != nil || (review.review != nil && !review.review!.isEmpty)
            let isNotDiscovery = {
                if let metadata = review.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let shareType = json["share_type"] as? String {
                    return shareType != "discovery"
                }
                return true // Keep reviews without share_type metadata
            }()
            return hasContent && isNotDiscovery
        }
        
        // Aggregate by song and count reviews
        var songReviewCounts: [String: (songId: String, reviewCount: Int)] = [:]
        
        for review in reviewsOnly {
            let songId = review.itemId
            
            if let existing = songReviewCounts[songId] {
                songReviewCounts[songId] = (songId: existing.songId, reviewCount: existing.reviewCount + 1)
            } else {
                songReviewCounts[songId] = (songId: songId, reviewCount: 1)
            }
        }
        
        // Sort by review count and get song IDs
        let topSongIds = Array(songReviewCounts.values
            .sorted { $0.reviewCount > $1.reviewCount }
            .prefix(limit)
            .map { $0.songId })
        
        // Fetch the actual songs
        if topSongIds.isEmpty {
            return []
        }
        
        let songs: [Song] = try await fetchSongsByIds(ids: topSongIds)
        
        // Preserve the review-count ordering
        // Build a lookup of song ID -> review count (using the earlier aggregation)
        var reviewCountLookup: [String: Int] = [:]
        for (songId, tuple) in songReviewCounts {
            reviewCountLookup[songId] = tuple.reviewCount
        }

        let sortedSongs = songs.sorted { first, second in
            let firstCount = reviewCountLookup[first.id.uuidString] ?? 0
            let secondCount = reviewCountLookup[second.id.uuidString] ?? 0
            return firstCount > secondCount
        }
        
        let songCounts = sortedSongs.map { song in
            SongCount(song: song, count: reviewCountLookup[song.id.uuidString] ?? 0)
        }
        return songCounts
    }
    
    /// Fetch the most liked review of this week
    func fetchMostLikedReviewThisWeek() async throws -> MostLikedReview? {
        
        let startOfWeek = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        
        let response: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .eq("item_type", value: "song")
            .gte("created_at", value: startOfWeek)
            .execute()
            .value
        
        // Filter to only reviews with content and exclude discovery shares
        let reviewsWithContent = response.filter { review in
            let hasContent = (review.rating != nil && review.rating! > 0) || (review.review != nil && !review.review!.isEmpty)
            let isNotDiscovery = {
                if let metadata = review.itemMetadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let shareType = json["share_type"] as? String {
                    return shareType != "discovery"
                }
                return true // Keep reviews without share_type metadata
            }()
            return hasContent && isNotDiscovery
        }
        
        // For now, just return the first review as a placeholder
        // In the future, you might want to implement a like system
        if let firstReview = reviewsWithContent.first {
            // Fetch the song details
            let songId = firstReview.itemId
            let songs: [Song] = try await fetchSongsByIds(ids: [songId])
            
            if let song = songs.first {
                let mostLikedReview = MostLikedReview(
                    review: firstReview,
                    song: song,
                    likeCount: 1 // Placeholder
                )
                return mostLikedReview
            }
        }
        
        return nil
    }
    
    /// Fetch friends who listened to specific songs within a time window
    /// - Parameters:
    ///   - songIds: Array of song UUIDs to check
    ///   - timeWindow: Time window in hours (24 for day, 168 for week)
    /// - Returns: Dictionary mapping song IDs to arrays of friends who listened
    func fetchFriendsWhoListenedToSongs(_ songIds: [UUID], timeWindow: Int) async throws -> [UUID: [Profile]] {
        guard !songIds.isEmpty else { return [:] }
        
        guard let currentUser = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        
        // Calculate time threshold
        let timeThreshold = Date().addingTimeInterval(-Double(timeWindow * 3600))
        
        // First, get the users that the current user is following
        let followingRelationships: [UserRelationship] = try await client.database
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUser.id.uuidString)
            .eq("status", value: "following")
            .execute()
            .value
        
        let followingUserIds = followingRelationships.map { $0.followingId }
        
        guard !followingUserIds.isEmpty else {
            return [:]
        }
        
        // Get listening history for these users for the specified songs within the time window
        let listeningHistory: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: followingUserIds.map { $0.uuidString })
            .in("song_id", values: songIds.map { $0.uuidString })
            .gte("timestamp", value: timeThreshold)
            .execute()
            .value
        
        // Group by song ID and filter by privacy settings
        var result: [UUID: [Profile]] = [:]
        
        for entry in listeningHistory {
            guard let user = entry.user else { continue }
            
            // Check privacy settings - only respect show_listening_activity
            if let privacySettings = user.privacy_settings,
               !(privacySettings.show_listening_activity ?? true) {
                continue
            }
            
            let songId = entry.songId
            if result[songId] == nil {
                result[songId] = []
            }
            
            // Avoid duplicates
            if !result[songId]!.contains(where: { $0.id == user.id }) {
                result[songId]!.append(user)
            }
        }
        
        return result
    }
    
    /// Fetch followed users who have reviewed (or rated) the given songs within a time window
    /// - Parameters:
    ///   - songIds: song UUIDs to inspect
    ///   - timeWindow: hours back from now (e.g. 24 for daily)
    /// - Returns: [songId: [Profile]]
    func fetchFriendsWhoReviewedSongs(_ songIds: [UUID], timeWindow: Int) async throws -> [UUID: [Profile]] {
        guard !songIds.isEmpty else { return [:] }
        guard let currentUser = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }


        // Who do I follow?
        let followingRelationships: [UserRelationship] = try await client.database
            .from("user_relationships")
            .select()
            .eq("follower_id", value: currentUser.id.uuidString)
            .eq("status", value: "following")
            .execute()
            .value

        let followingUserIds = followingRelationships.map { $0.followingId }
        guard !followingUserIds.isEmpty else { return [:] }

        // Time threshold
        let timeThreshold = Date().addingTimeInterval(-Double(timeWindow * 3600))

        // Fetch reviews (user_favorites) joined with profiles
        let favorites: [UserFavorite] = try await client.database
            .from("reviews")
            .select("*, user:profiles!user_id(*)")
            .in("user_id", values: followingUserIds)
            .in("item_id", values: songIds.map { $0.uuidString })
            .eq("item_type", value: "song")
            .gte("created_at", value: timeThreshold)
            .execute()
            .value

        var result: [UUID: [Profile]] = [:]
        for fav in favorites {
            // Must have review text or rating
            guard (fav.review?.isEmpty == false) || (fav.rating != nil && fav.rating! > 0) else { continue }
            guard let user = fav.user else { continue }
            // Respect privacy (same as listening)
            if let privacy = user.privacy_settings, !(privacy.show_listening_activity ?? true) {
                continue
            }
            
            // Find the corresponding UUID from the original songIds parameter
            guard let songId = songIds.first(where: { $0.uuidString == fav.itemId }) else { continue }
            
            if result[songId] == nil { result[songId] = [] }
            if !(result[songId]!.contains { $0.id == user.id }) {
                result[songId]!.append(user)
            }
        }

        return result
    }
    
    // MARK: - Review Likes
    
    /// Like a review
    func likeReview(_ reviewId: String) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: -1, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let like = ReviewLikeInsert(
            user_id: user.id.uuidString,
            review_id: reviewId
        )
        
        do {
            let result = try await client.database
                .from("review_likes")
                .upsert(like, onConflict: "user_id,review_id")
                .execute()
            
            // Send notification to review author (Swift-based approach like reposts)
            await sendLikeNotification(reviewId: reviewId, from: user.id.uuidString)
            
        } catch {
            throw error
        }
    }
    
    // MARK: - Swift-based Notification Helpers
    
    private func sendLikeNotification(reviewId: String, from likerId: String) async {
        do {
            // Get review details
            let review: [UserFavorite] = try await client.database
                .from("reviews")
                .select()
                .eq("id", value: reviewId)
                .execute()
                .value
            
            guard let reviewData = review.first else {
                return
            }
            
            // Don't send notification if liking own review
            if reviewData.userId == likerId {
                return
            }
            
            // Get liker profile
            let likerProfile: [Profile] = try await client.database
                .from("profiles")
                .select()
                .eq("id", value: likerId)
                .execute()
                .value
            
            guard let liker = likerProfile.first else {
                return
            }
            
            let likerName = liker.displayName ?? liker.username ?? "Someone"
            
            // Send notification
            await SocialNotificationService.shared.sendLikeNotification(
                to: reviewData.userId,
                from: likerName,
                contentType: "review",
                contentId: reviewId,
                contentTitle: reviewData.title,
                contentArtist: reviewData.artist
            )
            
        } catch {
            // Error sending like notification
        }
    }
    
    /// Unlike a review
    func unlikeReview(_ reviewId: String) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        
        try await client.database
            .from("review_likes")
            .delete()
            .eq("user_id", value: user.id.uuidString)
            .eq("review_id", value: reviewId)
            .execute()
        
    }
    
    /// Check if user has liked a review
    func hasLikedReview(_ reviewId: String) async throws -> Bool {
        guard let user = authService.session?.user else {
            return false
        }
        
        let likes: [ReviewLike] = try await client.database
            .from("review_likes")
            .select()
            .eq("user_id", value: user.id.uuidString)
            .eq("review_id", value: reviewId)
            .execute()
            .value
        
        return !likes.isEmpty
    }
    
    // MARK: - Notification Helpers (Deprecated - Now handled by database triggers)
    
    // These functions are no longer needed as notifications are handled by database triggers
    // Keeping for reference but they should not be called
    
    /// Send push notification via Supabase Edge Function
    func sendPushNotification(
        userId: String,
        title: String,
        body: String,
        type: String,
        data: [String: Any],
        badge: Int
    ) async throws {
        // Convert [String: Any] to [String: String] for Encodable conformance
        let stringData = data.mapValues { String(describing: $0) }
        
        struct PushNotificationPayload: Encodable {
            let userId: String
            let title: String
            let body: String
            let type: String
            let data: [String: String]
            let badge: Int
        }
        
        let payload = PushNotificationPayload(
            userId: userId,
            title: title,
            body: body,
            type: type,
            data: stringData,
            badge: badge
        )
        
        try await client.functions
            .invoke("send-push-notification", options: .init(body: payload))
    }
    
    /// Get like count for a review
    func getLikeCount(for reviewId: String) async throws -> Int {
        let likes: [ReviewLike] = try await client
            .from("review_likes")
            .select()
            .eq("review_id", value: reviewId)
            .execute()
            .value
        
        return likes.count
    }

    // DISCOVERY SHARES: Create discovery shares for homepage feed only
    func createDiscoveryShare(song: Song, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // First, ensure the song is stored in the database
        try await musicService.storeSong(song)
        
        // Get the canonical song ID from the database
        let canonicalSongId = try await musicService.getCanonicalSongId(for: song)
        
        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "albumArtUrl": song.albumArtUrl,
            "spotifyId": song.spotifyId ?? "",
            "appleMusicId": song.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "song",
            item_id: canonicalSongId.uuidString,
            song_id: canonicalSongId.uuidString,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: song.title,
            artist: song.artist,
            album: song.album,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Insert the discovery share (no upsert to allow multiple discoveries of the same song)
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }
    
    // DISCOVERY SHARES: Create album discovery share
    func createAlbumDiscoveryShare(album: Album, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "title": album.title,
            "artist": album.artist,
            "artworkUrl": album.artworkUrl,
            "spotifyId": album.spotifyId ?? "",
            "appleMusicId": album.appleMusicId ?? ""
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "album",
            item_id: album.id.uuidString,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: album.title,
            artist: album.artist,
            album: album.title,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Insert the discovery share
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }
    
    // DISCOVERY SHARES: Create artist discovery share
    func createArtistDiscoveryShare(artist: String, shareMessage: String?) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "AuthError", code: 401, userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        
        let userId = user.id
        
        // Prepare metadata for the discovery share
        let metadata: [String: Any] = [
            "share_type": "discovery",
            "share_message": shareMessage ?? "",
            "is_promoted": true,
            "artist": artist
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJson = String(data: metadataData, encoding: .utf8)
        
        // Create a discovery share record in the reviews table
        let discoveryRecord = UserFavoriteInsert(
            id: UUID().uuidString,
            user_id: userId.uuidString,
            item_type: "artist",
            item_id: artist,
            song_id: nil,
            display_order: 0,
            created_at: Date().iso8601String,
            item_metadata: metadataJson,
            title: artist,
            artist: artist,
            album: nil,
            review: shareMessage, // Use the share message as the review text
            rating: nil
        )
        
        // Insert the discovery share
        try await client.database
            .from("reviews")
            .insert(discoveryRecord)
            .execute()
    }

}

// MARK: - Batch Last Listen
extension SupabaseService {
    struct LastListenRow: Decodable { let user_id: UUID; let last_listen_at: Date? }

    /// Fetch last listen timestamps for a batch of users using the SQL RPC `batch_last_listen_at`.
    /// - Parameters:
    ///   - userIds: UUIDs to query
    ///   - since: Optional lower bound to filter recent plays
    /// - Returns: Map of userId -> last_listen_at
    func fetchLastListenAtForUsers(userIds: [UUID], since: Date? = nil) async -> [UUID: Date] {
        guard !userIds.isEmpty else { return [:] }
        do {
            struct Params: Encodable { let p_user_ids: [UUID]; let p_since: Date? }
            let params = Params(p_user_ids: userIds, p_since: since)
            let rows: [LastListenRow] = try await client
                .rpc("batch_last_listen_at", params: params)
                .execute()
                .value
            var result: [UUID: Date] = [:]
            for row in rows {
                if let ts = row.last_listen_at { result[row.user_id] = ts }
            }
            #if DEBUG
            print(String(format: "[SupabaseService] batch_last_listen_at users=%d hits=%d", userIds.count, result.count))
            #endif
            return result
        } catch {
            #if DEBUG
            print("[SupabaseService][Error] batch_last_listen_at failed: \(error)")
            #endif
            return [:]
        }
    }
}

// MARK: - Song Ratings
extension SupabaseService {
    /// Upsert a song rating for the current user and song.
    /// - Parameters:
    ///   - rating: The rating payload
    ///   - addedToLibrary: When true, mark this rating event as resulting from an Add-to-Library action
    func saveSongRating(_ rating: SongRating, addedToLibrary: Bool = false) async throws {
        guard let user = authService.session?.user else {
            throw NSError(domain: "SupabaseService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])
        }
        // Prepare unified reel_events payload (rating as an event)
        struct RatingEventInsert: Encodable {
            let user_id: String
            let song_id: String
            let event_type: String
            let started_at: Date?
            let ended_at: Date?
            let dwell_seconds: Double?
            let pct_watched: Double?
            let session_id: String?
            let position_in_session: Int?
            let context: [String: AnyEncodable]
            let rating: String?
            let added_to_library: Bool
        }
        let payload = RatingEventInsert(
            user_id: user.id.uuidString,
            song_id: rating.songId.uuidString,
            event_type: rating.rating.rawValue, // 'thumbs_up' | 'thumbs_down' | 'neutral'
            started_at: rating.timestamp,
            ended_at: rating.timestamp,
            dwell_seconds: rating.context.listenDuration,
            pct_watched: nil,
            session_id: rating.context.sessionId,
            position_in_session: nil,
            context: [
                "timeOfDay": AnyEncodable(rating.context.timeOfDay),
                "dayOfWeek": AnyEncodable(rating.context.dayOfWeek),
                "sessionId": AnyEncodable(rating.context.sessionId),
                "previousRating": AnyEncodable(rating.context.previousRating?.rawValue ?? "null"),
                "listenDuration": AnyEncodable(rating.context.listenDuration ?? 0),
                "source": AnyEncodable(rating.context.source)
            ],
            rating: rating.rating.rawValue,
            added_to_library: addedToLibrary
        )
        // Insert with basic retry for transient failures
        var attempt = 0
        var lastError: Error?
        while attempt < 2 {
            do {
                try await client.database
                    .from("reel_events")
                    .insert(payload)
                    .execute()
                lastError = nil
                break
            } catch {
                lastError = error
                attempt += 1
                if attempt < 2 {
                    // brief backoff ~150ms
                    try? await Task.sleep(nanoseconds: 150_000_000)
                }
            }
        }
        if let err = lastError { throw err }
    }
}

// MARK: - Supporting Data Structures

struct FavoriteSongRecord: Codable {
    let id: String
    let userId: String
    let songId: String
    let title: String
    let artist: String
    let album: String
    let albumArtUrl: String
    let appleMusicId: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case songId = "song_id"
        case title
        case artist
        case album
        case albumArtUrl = "album_art_url"
        case appleMusicId = "apple_music_id"
    }
}

// Helper to wrap Encodable for type-erased encoding
struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ encodable: Encodable) {
        self._encode = encodable.encode
    }
    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}

enum DataExportError: Error {
    case notAuthenticated
    case exportFailed(Error)
}

enum DatabaseError: Error {
    case updateFailed(String)
}

struct Genre: Identifiable, Decodable {
    let id: UUID
    let name: String
    let popularity: Int
}

struct ReviewLike: Codable {
    let id: UUID
    let userId: UUID
    let reviewId: UUID
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case reviewId = "review_id"
        case createdAt = "created_at"
    }
}

struct ReviewLikeInsert: Codable {
    let user_id: String
    let review_id: String
}

struct MostLikedReview: Codable {
    let review: UserFavorite
    let song: Song
    let likeCount: Int
}

// MARK: - Date Extension

extension Date {
    var iso8601: String {
        let formatter = ISO8601DateFormatter()
        return formatter.string(from: self)
    }
}

// MARK: - Song Stats
public struct SongStats {
    let reviewCount: Int
    let listenCount: Int
    let shareCount: Int
    let averageRating: Double
    let ratingDistribution: [Double: Int] // [rating: count]
}

extension SupabaseService {
    // MARK: - Song Stats API
    func fetchSongStats(songId: UUID) async throws -> SongStats {
        
        // Fetch reviews/ratings from reviews
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "song")
            .eq("item_id", value: songId.uuidString)
            .execute()
            .value
        
        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]
        
        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }
        
        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0
        
        // Fetch complete listening history for the song (no date filter)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select()
            .eq("song_id", value: songId.uuidString)
            .execute()
            .value
        
        // Calculate listen and share counts
        // Listen count should include every play (any shareType) so it aligns with top-song stats.
        let listenCount = history.count
        let shareCount = history.filter { $0.isPromoted }.count
        
        
        return SongStats(
            reviewCount: reviewCount,
            listenCount: listenCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }

    // MARK: - Helper Functions
    /// Fetch a list of users who have listened to a song recently.
    /// - Parameters:
    ///   - songId: The song UUID.
    ///   - limit: Maximum number of listening history rows to inspect. Defaults to 50.
    /// - Returns: An array of unique `Profile`s who listened, most recent first.
    func fetchListenersForSong(songId: UUID, limit: Int = 50) async throws -> [Profile] {

        // Query listening_history joined with profiles
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, user:profiles!user_id(*)")
            .eq("song_id", value: songId.uuidString)
            .order("timestamp", ascending: false)
            .limit(limit)
            .execute()
            .value

        // Extract unique profiles while preserving order
        var seenIds = Set<String>()
        var listeners: [Profile] = []
        for entry in history {
            if let user = entry.user, !seenIds.contains(user.id) {
                seenIds.insert(user.id)
                listeners.append(user)
            }
        }

        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)

        return filteredListeners
    }

    /// Fetch a list of users who have listened to any song by the given artist recently.
    /// - Parameters:
    ///   - artistName: The artist name (case-insensitive, substring match).
    ///   - limit: Maximum number of listening history rows to inspect (default 100).
    /// - Returns: Unique `Profile`s who listened, most-recent first.
    func fetchListenersForArtist(artistName: String, limit: Int = 100) async throws -> [Profile] {
        // Simplified: use RPC which handles query and de-duplication server-side
        struct RPCParams: Encodable { let p_artist: String; let p_limit: Int }
        let listeners: [Profile] = try await client
            .rpc("artist_recent_listeners", params: RPCParams(p_artist: artistName, p_limit: limit))
            .execute()
            .value

        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)

        return filteredListeners
    }

    /// Fetch a list of users who have listened to an album recently.
    /// - Parameters:
    ///   - albumId: Album UUID.
    ///   - limit: Max users to return.
    func fetchListenersForAlbum(albumTitle: String, albumArtist: String, limit: Int = 100) async throws -> [Profile] {
        struct RPCParams: Encodable { let p_album: String; let p_artist: String; let p_limit: Int }
        let listeners: [Profile] = try await client
            .rpc("album_recent_listeners", params: RPCParams(p_album: albumTitle, p_artist: albumArtist, p_limit: limit))
            .execute()
            .value
        
        // Filter out users who have blocked the current user
        let filteredListeners = await filterUsersWhoBlockedMe(from: listeners)
        
        return filteredListeners
    }
}

public struct SongCount {
    let song: Song
    let count: Int
}

// MARK: - Artist Stats
extension SupabaseService {
    /// Fetch artist statistics
    /// - Parameter artistName: The name of the artist
    /// - Returns: ArtistStats containing listen count, review count, share count, and rating info
    func fetchArtistStats(artistName: String) async throws -> ArtistStats {
        
        // Fetch reviews/ratings for the artist
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "artist")
            .eq("item_id", value: artistName)
            .execute()
            .value
        
        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]
        
        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }
        
        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0
        
        // ------ Listen & Share counts via RPC for efficiency ------
        struct ArtistCounts: Decodable { let listen_count: Int; let share_count: Int }
        let rows: [ArtistCounts] = try await client
            .rpc("artist_listen_stats", params: ["p_artist": artistName])
            .execute()
            .value

        let listenCount = rows.first?.listen_count ?? 0
        let shareCount  = rows.first?.share_count ?? 0
        
        return ArtistStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }
    
    /// Fetch album statistics
    /// - Parameter albumId: The UUID of the album
    /// - Returns: AlbumStats containing listen count, review count, share count, and rating info
    func fetchAlbumStats(albumId: UUID) async throws -> AlbumStats {
        
        // Fetch reviews/ratings for the album
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "album")
            .eq("item_id", value: albumId.uuidString)
            .execute()
            .value
        
        // Calculate review stats
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]
        
        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }
        
        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0
        
        // Retrieve album title & artist from any song that references this album (albums table may not exist)
        let sampleSongs: [Song] = try await client.database
            .from("songs")
            .select()
            .eq("album_id", value: albumId.uuidString)
            .limit(1)
            .execute()
            .value

        guard let sampleSong = sampleSongs.first else {
            throw NSError(domain: "SupabaseService", code: 404, userInfo: [NSLocalizedDescriptionKey: "Album not found via songs"])
        }

        let albumTitle = sampleSong.album
        let albumArtist = sampleSong.artist



        // Use SQL RPC that handles multi-artist comparisons robustly
        let listenCount: Int = try await client
            .rpc("album_listen_count_by_title_artist", params: [
                "p_album":  albumTitle,
                "p_artist": albumArtist
            ])
            .execute()
            .value

        // Optional: share count still computed via history filter (may be optimized later)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*)")
            .execute()
            .value

        let albumHistory: [ListeningHistory] = history.compactMap { entry in
            guard let song = entry.song else { return nil }
            let albumMatch = song.album.lowercased() == albumTitle.lowercased()
            let artistToken = albumArtist.lowercased().components(separatedBy: " & ").first ?? albumArtist.lowercased()
            let artistMatch = song.artist.lowercased().contains(artistToken)
            return (albumMatch && artistMatch) ? entry : nil
        }

        let shareCount = albumHistory.filter { $0.isPromoted }.count
        

        return AlbumStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }
}

// MARK: - Album Stats by Title & Artist
extension SupabaseService {
    @MainActor
    func fetchAlbumStats(albumTitle: String, albumArtist: String) async throws -> AlbumStats {
        // Fetch reviews/ratings for the album (by UUID title/artist hash) fallback to title/artist match
        let reviews: [UserFavorite] = try await client.database
            .from("reviews")
            .select()
            .eq("item_type", value: "album")
            .ilike("title", value: albumTitle)
            .ilike("artist", value: "%\(albumArtist)%")
            .execute()
            .value
        let reviewCount = reviews.count
        var ratingSum: Double = 0
        var ratingCount = 0
        var ratingDistribution: [Double: Int] = [:]
        for review in reviews {
            if let rating = review.rating, rating > 0 {
                ratingSum += rating
                ratingCount += 1
                ratingDistribution[rating, default: 0] += 1
            }
        }
        let averageRating = ratingCount > 0 ? Double(ratingSum) / Double(ratingCount) : 0.0
        // Listen count via RPC
        let listenCount: Int = try await client
            .rpc("album_listen_count_by_title_artist", params: [
                "p_album": albumTitle,
                "p_artist": albumArtist
            ])
            .execute()
            .value
        // Share count (promotions)
        let history: [ListeningHistory] = try await client.database
            .from("listening_history")
            .select("*, song:songs(*)")
            .execute()
            .value
        let token = albumArtist.lowercased().components(separatedBy: " & ").first ?? albumArtist.lowercased()
        let shareCount = history.filter { entry in
            guard let song = entry.song else { return false }
            return song.album.lowercased() == albumTitle.lowercased() && song.artist.lowercased().contains(token) && entry.isPromoted
        }.count

        
        return AlbumStats(
            listenCount: listenCount,
            reviewCount: reviewCount,
            shareCount: shareCount,
            averageRating: averageRating,
            ratingDistribution: ratingDistribution
        )
    }
    
    // MARK: - User Content Counts
    
    /// Get total count of user favorites/reviews
    func getUserFavoriteCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("reviews")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()
        
        return response.count ?? 0
    }
    
    /// Get total count of user discoveries
    func getUserDiscoveryCount(userId: UUID) async throws -> Int {
        let response = try await client.database
            .from("discoveries")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userId.uuidString)
            .execute()
        
        return response.count ?? 0
    }
}

// MARK: - Push Notifications
extension SupabaseService {
    /// Send push notification to multiple users
    func sendPushNotificationToUsers(
        userIds: [String],
        title: String,
        body: String,
        type: String = "default",
        data: [String: Any] = [:],
        badge: Int = 1
    ) async throws {
        for userId in userIds {
            try await sendPushNotification(
                userId: userId,
                title: title,
                body: body,
                type: type,
                data: data,
                badge: badge
            )
        }
    }
}

// MARK: - Song Updates
extension SupabaseService {
    /// Persist newly discovered ISRC for a song (fire-and-forget).
    func updateSongISRC(id: UUID, isrc: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["isrc": isrc])
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Persist newly resolved Apple Music ID for a song (fire-and-forget).
    func updateSongAppleMusicId(id: UUID, appleMusicId: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["apple_music_id": appleMusicId])
            .eq("id", value: id.uuidString)
            .execute()
    }

    /// Persist newly resolved Spotify ID for a song (fire-and-forget).
    func updateSongSpotifyId(id: UUID, spotifyId: String) async throws {
        _ = try await client.database
            .from("songs")
            .update(["spotify_id": spotifyId])
            .eq("id", value: id.uuidString)
            .execute()
    }
    
    // MARK: - Blocked Songs Filtering
    
    /// Filter out blocked songs from listening history
    /// - Parameters:
    ///   - history: The listening history to filter
    ///   - userId: The user ID to check blocked songs for
    /// - Returns: Filtered listening history without blocked songs
    private func filterBlockedSongs(_ history: [ListeningHistory], for userId: UUID) async -> [ListeningHistory] {
        do {
            let blockedSongIds = try await SongBlockService.shared.getBlockedSongs(for: userId)
            return history.filter { !blockedSongIds.contains($0.songId) }
        } catch {
            // If we can't get blocked songs, return original history
            return history
        }
    }
}

// MARK: - User Data Export
extension SupabaseService {
    func exportUserData() async throws -> Data {
        guard let user = authService.session?.user else {
            throw DataExportError.notAuthenticated
        }

        // Build REST RPC request to fetch raw JSON
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/export_user_data")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")

        let body: [String: Any] = ["p_user_id": user.id.uuidString]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            return data
        } catch {
            throw DataExportError.exportFailed(error)
        }
    }
}

// MARK: - Sync Event Logging
extension SupabaseService {
    struct SyncEvent: Codable {
        let id: String
        let user_id: String
        let platform: String
        let status: String // "success", "failed"
        let error_message: String?
        let tracks_processed: Int?
        let timestamp: Date
        
        init(userId: String, platform: String, status: String, errorMessage: String? = nil, tracksProcessed: Int? = nil) {
            self.id = UUID().uuidString
            self.user_id = userId
            self.platform = platform
            self.status = status
            self.error_message = errorMessage
            self.tracks_processed = tracksProcessed
            self.timestamp = Date()
        }
    }
    
    /// Log sync events for debugging and monitoring
    func logSyncEvent(platform: String, status: String, errorMessage: String? = nil, tracksProcessed: Int? = nil) async {
        do {
            guard let user = authService.session?.user else { return }
            
            let event = SyncEvent(
                userId: user.id.uuidString,
                platform: platform,
                status: status,
                errorMessage: errorMessage,
                tracksProcessed: tracksProcessed
            )
            
            try await client.database
                .from("sync_events")
                .insert(event)
                .execute()
        } catch {
            // Silent fail for logging - we don't want logging errors to break sync

        }
    }
}

// MARK: - Recommendations & Reel Events
extension SupabaseService {
    // MARK: - Curated Onboarding Albums
    struct CuratedOnboardingAlbumRow: Decodable {
        let title: String
        let artist: String
        let spotify_id: String
        let apple_music_id: String?
        let display_order: Int
        let active: Bool
    }

    /// Fetch curated onboarding Spotify album IDs ordered by display_order, active rows only
    func fetchCuratedOnboardingSpotifyIds() async -> [String] {
        do {
            let rows: [CuratedOnboardingAlbumRow] = try await client.database
                .from("curated_onboarding_albums")
                .select("title,artist,spotify_id,apple_music_id,display_order,active")
                .eq("active", value: true)
                .order("display_order", ascending: true)
                .order("created_at", ascending: true)
                .execute()
                .value
            let ids = rows.map { $0.spotify_id }.filter { !$0.isEmpty }
            return ids
        } catch {
            return []
        }
    }
    private struct UserRecommendationRow: Decodable {
        let song_id: String
    }
    
    private struct ReelEventInsert: Encodable {
        let user_id: String
        let song_id: String
        let event_type: String
        let started_at: Date?
        let ended_at: Date?
        let dwell_seconds: Double?
        let pct_watched: Double?
        let session_id: String?
        let position_in_session: Int?
        let context: [String: AnyEncodable]
        let rating: String?
        let added_to_library: Bool
    }
    
    /// Fetch ranked song recommendations for the current user from user_recommendations, preserving order by score.
    func fetchUserRecommendations(limit: Int = 20) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        // 1) If feature flag is on, try RPC for similar-taste recs (server-computed SQL on demand)
        if PerformanceFeatures.enableSimilarTasteRecommendations {
            do {
                // Prefer artist-neighbor recs for denser signal
                let artistNeighbor = try await fetchArtistNeighborRecommendations(limit: limit)
                if !artistNeighbor.isEmpty { return artistNeighbor }
                let recs = try await fetchSimilarTasteRecommendations(limit: limit)
                if !recs.isEmpty { return recs }
            } catch {
                // fall back below
            }
        }

        // 2) Fallback: read from materialized table user_recommendations (if populated)
        let rows: [UserRecommendationRow] = try await client.database
            .from("user_recommendations")
            .select("song_id")
            .eq("user_id", value: userId)
            .order("score", ascending: false)
            .limit(limit)
            .execute()
            .value
        let ids: [UUID] = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }

    /// Call Supabase RPC that implements similar-taste recommendations (cosine-like overlap), excluding songs already listened to by the current user.
    /// Expected RPC: `get_similar_taste_recs(uid uuid, lookback_days int, rec_limit int)` returning rows with `song_id` ordered by score/recency.
    func fetchSimilarTasteRecommendations(limit: Int = 20, lookbackDays: Int = 60) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_similar_taste_recs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization"
        )
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let body: [String: Any] = [
            "uid": userId,
            "lookback_days": lookbackDays,
            "rec_limit": limit
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        struct Row: Decodable { let song_id: String }
        let (data, _) = try await URLSession.shared.data(for: request)
        let rows = try JSONDecoder().decode([Row].self, from: data)
        let ids = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }

    /// Prefer artist-level neighbor recs for stronger signal.
    func fetchArtistNeighborRecommendations(limit: Int = 20, lookbackDays: Int = 90, k: Int = 30, artistCap: Int = 3) async throws -> [Song] {
        guard let userId = authService.session?.user.id.uuidString else { return [] }
        let url = URL(string: "\(supabaseUrl)/rest/v1/rpc/get_artist_neighbor_recs")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        request.addValue(supabaseKey, forHTTPHeaderField: "apikey")
        let body: [String: Any] = [
            "uid": userId,
            "lookback_days": lookbackDays,
            "k_neighbors": k,
            "rec_limit": limit,
            "artist_cap": artistCap
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        struct Row: Decodable { let song_id: String }
        let (data, _) = try await URLSession.shared.data(for: request)
        let rows = try JSONDecoder().decode([Row].self, from: data)
        let ids = rows.compactMap { UUID(uuidString: $0.song_id) }
        if ids.isEmpty { return [] }
        return try await fetchSongsByIdsOrdered(ids)
    }
    
    /// Log the start of a reels impression for a song.
    func logReelImpressionStart(songId: UUID,
                                sessionId: UUID,
                                positionInSession: Int,
                                context extra: [String: Encodable] = [:]) async {
        guard let userId = authService.session?.user.id.uuidString else { return }
        let payload = ReelEventInsert(
            user_id: userId,
            song_id: songId.uuidString,
            event_type: "impression_start",
            started_at: Date(),
            ended_at: nil,
            dwell_seconds: nil,
            pct_watched: nil,
            session_id: sessionId.uuidString,
            position_in_session: positionInSession,
            context: extra.mapValues(AnyEncodable.init),
            rating: nil,
            added_to_library: false
        )
        do {
            try await client.database
                .from("reel_events")
                .insert(payload)
                .execute()
        } catch {
            #if DEBUG
            print("[SupabaseService] logReelImpressionStart insert failed: \(error)")
            #endif
        }
    }
    
    /// Log the end of a reels impression with dwell time and preview completion ratio.
    func logReelImpressionEnd(songId: UUID,
                              sessionId: UUID,
                              positionInSession: Int,
                              startedAt: Date,
                              endedAt: Date = Date(),
                              dwellSeconds: Double?,
                              pctWatched: Double?,
                              rating: String?,
                              addedToLibrary: Bool,
                              context extra: [String: Encodable] = [:]) async {
        guard let userId = authService.session?.user.id.uuidString else { return }
        let payload = ReelEventInsert(
            user_id: userId,
            song_id: songId.uuidString,
            event_type: "impression_end",
            started_at: startedAt,
            ended_at: endedAt,
            dwell_seconds: dwellSeconds,
            pct_watched: pctWatched,
            session_id: sessionId.uuidString,
            position_in_session: positionInSession,
            context: extra.mapValues(AnyEncodable.init),
            rating: rating,
            added_to_library: addedToLibrary
        )
        do {
            try await client.database
                .from("reel_events")
                .insert(payload)
                .execute()
        } catch {
            #if DEBUG
            print("[SupabaseService] logReelImpressionEnd insert failed: \(error)")
            #endif
        }
    }
    
    /// Deprecated: We now record add-to-library as a thumbs_up rating with added_to_library=true
    func logReelAddedToLibrary(songId: UUID,
                               sessionId: UUID,
                               positionInSession: Int,
                               context extra: [String: Encodable] = [:]) async throws {
        // Intentionally no-op to avoid duplicate rows
    }
}
