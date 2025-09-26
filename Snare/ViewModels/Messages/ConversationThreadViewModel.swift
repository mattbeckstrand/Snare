import Foundation
import Combine

@MainActor
final class ConversationThreadViewModel: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var messages: [DirectMessage] = []
    @Published var draft: String = ""
    @Published var attachedSong: Song? = nil
    @Published var attachedAlbum: Album? = nil
    @Published var attachedArtist: Artist? = nil
    @Published var isLoadingMore: Bool = false
    @Published var hasMore: Bool = true
    @Published var otherParticipant: Profile? = nil

    let conversationId: String
    private let supabase = SupabaseService.shared
    private var cancellables: Set<AnyCancellable> = []
    private let pageSize: Int = 30
    private var oldestMessageDate: Date? = nil
    private var didStartRealtime: Bool = false

    init(conversationId: String) {
        self.conversationId = conversationId
    }

    func load() {
        isLoading = true
        errorMessage = nil
        Task { await loadOtherParticipantIfNeeded() }
        supabase.fetchDirectMessages(conversationID: conversationId, limit: pageSize, before: nil)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard let self = self else { return }
                self.isLoading = false
                if case .failure = completion { self.errorMessage = "Failed to load messages." }
            } receiveValue: { [weak self] msgs in
                guard let self = self else { return }
                self.messages = msgs
                self.oldestMessageDate = msgs.first?.timestamp
                self.hasMore = msgs.count >= self.pageSize
                Task { try? await self.markRead() }
                // Defer realtime to allow first paint
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.startRealtimeIfNeeded() }
            }
            .store(in: &cancellables)
    }

    func loadMore() {
        guard !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        let cursor = oldestMessageDate
        supabase.fetchDirectMessages(conversationID: conversationId, limit: pageSize, before: cursor)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard let self = self else { return }
                self.isLoadingMore = false
                if case .failure = completion { self.errorMessage = "Failed to load older messages." }
            } receiveValue: { [weak self] older in
                guard let self = self else { return }
                if older.isEmpty { self.hasMore = false; return }
                self.messages.insert(contentsOf: older, at: 0)
                self.oldestMessageDate = older.first?.timestamp
                self.hasMore = older.count >= self.pageSize
            }
            .store(in: &cancellables)
    }

    private func startRealtimeIfNeeded() {
        guard !didStartRealtime else { return }
        didStartRealtime = true
        Task { [conversationId] in
            await supabase.subscribeToMessages(conversationId: conversationId) { [weak self] newMessage in
                guard let self = self else { return }
                self.messages.append(newMessage)
            }
        }
    }

    func stopRealtime() {
        supabase.unsubscribeFromMessages(conversationId: conversationId)
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty && attachedSong == nil && attachedAlbum == nil && attachedArtist == nil { return }
        let pending = text
        let pendingSong = attachedSong
        let pendingAlbum = attachedAlbum
        let pendingArtist = attachedArtist
        draft = ""
        attachedSong = nil
        attachedAlbum = nil
        attachedArtist = nil
        Task {
            do {
                var sent: DirectMessage
                if let song = pendingSong {
                    let attached = MessageAttachment(song: AttachedSong(
                        id: song.id.uuidString,
                        title: song.title,
                        artist: song.artist,
                        album: song.album,
                        albumArtUrl: song.albumArtUrl
                    ), review: nil, album: nil, artist: nil)
                    sent = try await supabase.sendDirectMessageAsync(
                        conversationId: conversationId,
                        content: pending.isEmpty ? "" : pending,
                        messageType: "song",
                        attachment: attached
                    )
                } else if let album = pendingAlbum {
                    let attached = MessageAttachment(
                        song: nil,
                        review: nil,
                        album: AttachedAlbum(
                            id: album.id.uuidString,
                            title: album.title,
                            artist: album.artist,
                            artworkUrl: album.artworkUrl,
                            appleMusicId: album.appleMusicId,
                            spotifyId: album.spotifyId
                        ),
                        artist: nil
                    )
                    sent = try await supabase.sendDirectMessageAsync(
                        conversationId: conversationId,
                        content: pending.isEmpty ? "" : pending,
                        messageType: "album",
                        attachment: attached
                    )
                } else if let artist = pendingArtist {
                    let attached = MessageAttachment(
                        song: nil,
                        review: nil,
                        album: nil,
                        artist: AttachedArtist(
                            id: artist.id,
                            name: artist.name,
                            artworkURL: artist.artworkURL
                        )
                    )
                    sent = try await supabase.sendDirectMessageAsync(
                        conversationId: conversationId,
                        content: pending.isEmpty ? "" : pending,
                        messageType: "artist",
                        attachment: attached
                    )
                } else {
                    sent = try await supabase.sendDirectMessageAsync(conversationId: conversationId, content: pending)
                }
                messages.append(sent)
                
                // Analytics: DM sent
                await MainActor.run {
                    Analytics.shared.capture(.dmSent, properties: [
                        "message_length": pending.count,
                        "conversation_id": conversationId
                    ])
                }
            } catch {
                errorMessage = "Failed to send message."
            }
        }
    }

    func markRead() async throws {
        try await supabase.markMessagesRead(conversationId: conversationId)
    }

    private func loadOtherParticipantIfNeeded() async {
        // Already loaded
        if otherParticipant != nil { return }
        do {
            let convos: [Conversation] = try await supabase.client.database
                .from("conversations")
                .select("id, participantIds:participant_ids, updatedAt:updated_at")
                .eq("id", value: conversationId)
                .limit(1)
                .execute()
                .value
            guard let convo = convos.first else { return }
            if let myId = AuthService.shared.session?.user.id.uuidString.lowercased() {
                if let otherId = convo.participantIds.first(where: { $0.lowercased() != myId }) {
                    if let profile = try? await supabase.fetchUserProfileAsync(userId: otherId) {
                        await MainActor.run { self.otherParticipant = profile }
                    }
                }
            }
        } catch {
            // Silent fail, leave title generic
        }
    }
}


