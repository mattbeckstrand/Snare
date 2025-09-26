import SwiftUI
import Combine

struct DMReviewComposerSheet: View {
    let recipient: Profile
    let review: UserFavorite
    let onSent: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""
    @State private var isSending: Bool = false
    @State private var errorMessage: String? = nil
    @State private var cancellables: Set<AnyCancellable> = []
    @FocusState private var isEditingMessage: Bool

    init(recipient: Profile, review: UserFavorite, onSent: @escaping (String) -> Void) {
        self.recipient = recipient
        self.review = review
        self.onSent = onSent
        _draft = State(initialValue: "")
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    attachmentPreview
                    inputArea
                    if let error = errorMessage {
                        Text(error).font(.footnote).foregroundColor(.red).padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .background(Color(UIColor.systemBackground).ignoresSafeArea())
            .navigationTitle("New Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ProfileAvatar.small(avatarUrl: recipient.avatar_url, userId: recipient.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(recipient.displayName ?? recipient.username ?? "User")
                    .font(.headline)
                    .foregroundColor(.primary)
                Text("Direct Message").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private var attachmentPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                // Artwork
                if let artworkUrl = (review.toSong()?.albumArtUrl).flatMap(URL.init(string:)) ?? review.toAlbum().flatMap({ URL(string: $0.artworkUrl) }) {
                    AsyncImage(url: artworkUrl) { image in
                        image.resizable().aspectRatio(1, contentMode: .fill)
                    } placeholder: { Color.gray.opacity(0.2) }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.gray.opacity(0.15))
                        .frame(width: 56, height: 56)
                        .overlay(Image(systemName: "music.note").foregroundColor(.secondary))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(review.title ?? "Unknown").font(.subheadline).fontWeight(.semibold).lineLimit(1)
                    if let artist = review.artist, !artist.isEmpty { Text(artist).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                    if let rating = review.rating, rating > 0 {
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { idx in
                                let v = Double(idx) + 1
                                Image(systemName: rating >= v ? "star.fill" : (rating >= v - 0.5 ? "star.leadinghalf.filled" : "star"))
                                    .font(.system(size: 10)).foregroundColor(.yellow)
                            }
                        }
                    }
                }
                Spacer()
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .padding(.horizontal, 16)
    }

    private var inputArea: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft)
                    .focused($isEditingMessage)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.clear)
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Write a message…")
                        .foregroundColor(.secondary)
                        .padding(.top, 12)
                        .padding(.leading, 16)
                }
            }
            .padding(.bottom, 6)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.systemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.03), radius: 2, x: 0, y: 1)
        .padding(.horizontal, 16)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .keyboard) {
            HStack { Spacer(); Button("Done") { isEditingMessage = false } }
        }
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
            Button(action: send) { if isSending { ProgressView().scaleEffect(0.8) } else { Text("Send") } }
                .disabled(isSending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSending = true
        errorMessage = nil

        print("[DMReviewComposer] Creating/Getting conversation for recipient=\(recipient.id)")
        SupabaseService.shared.createOrGetConversation(withUserID: recipient.id)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completion in
                if case .failure(let error) = completion {
                    isSending = false
                    errorMessage = "Failed to open conversation: \(error.localizedDescription)"
                }
            }, receiveValue: { conversation in
                Task {
                    do {
                        print("[DMReviewComposer] Sending review message to convo=\(conversation.id)")
                        let attached = MessageAttachment(
                            song: nil,
                            review: AttachedReview(
                                id: review.id.uuidString,
                                itemType: review.itemType,
                                title: review.title,
                                artist: review.artist,
                                album: review.album,
                                artworkUrl: {
                                    if let s = review.toSong()?.albumArtUrl { return s }
                                    if let a = review.toAlbum()?.artworkUrl { return a }
                                    return nil
                                }(),
                                rating: review.rating,
                                snippet: {
                                    let text = (review.review ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                    if text.count <= 200 { return text }
                                    return String(text.prefix(197)) + "…"
                                }()
                            ),
                            album: nil,
                            artist: nil
                        )
                        _ = try await SupabaseService.shared.sendDirectMessageAsync(
                            conversationId: conversation.id,
                            content: text,
                            messageType: "review",
                            attachment: attached
                        )
                        await MainActor.run {
                            isSending = false
                            onSent(conversation.id)
                            dismiss()
                        }
                    } catch {
                        await MainActor.run {
                            isSending = false
                            errorMessage = "Failed to send: \(error.localizedDescription)"
                        }
                    }
                }
            })
            .store(in: &cancellables)
    }
}


