import SwiftUI

struct AlbumDetailView: View {
    let album: Album
    let isOwner: Bool
    var onDelete: () -> Void
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var rating: Int = 0
    @State private var review: String = ""
    @State private var comments: [Comment] = [
        Comment(id: UUID(), user: UserStub(name: "Alice", avatarUrl: nil), text: "Classic!"),
        Comment(id: UUID(), user: UserStub(name: "Bob", avatarUrl: nil), text: "One of my favorites.")
    ]
    @State private var newComment: String = ""
    @StateObject private var profileViewModel = ProfileViewModel()
    @State private var isLoadingReview = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 16) {
            if let url = URL(string: album.artworkUrl), !album.artworkUrl.isEmpty {
                AsyncImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    Color(.systemGray5)
                }
                .frame(width: 180, height: 180)
                .cornerRadius(16)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .frame(width: 180, height: 180)
                    .overlay(
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                    )
            }
            Text(album.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(album.artist)
                .font(.headline).foregroundColor(.secondary)
            // --- 5-star rating ---
            HStack(spacing: 4) {
                ForEach(1...5, id: \ .self) { star in
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .foregroundColor(.yellow)
                        .onTapGesture { rating = star }
                }
            }
            // --- Expanding review field ---
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Review")
                    .font(.headline)
                if isLoadingReview {
                    ProgressView()
                        .frame(minHeight: 40, maxHeight: 160)
                } else {
                    ZStack(alignment: .topLeading) {
                        if review.isEmpty {
                            Text("Leave a review")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $review)
                            .frame(minHeight: 40, maxHeight: 160)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: review) { newValue in
                                // Cancel previous save task
                                saveTask?.cancel()
                                
                                // Create new debounced save task
                                saveTask = Task {
                                    try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
                                    if !Task.isCancelled {
                                        await profileViewModel.updateAlbumReview(album, review: newValue)
                                    }
                                }
                            }
                    }
                }
            }.padding(.horizontal)
            Divider()
            // --- Comments section ---
            VStack(alignment: .leading, spacing: 8) {
                Text("Comments")
                    .font(.headline)
                ForEach(comments, id: \ .id) { comment in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if let avatarUrl = comment.user.avatarUrl, let url = URL(string: avatarUrl) {
                                AsyncImage(url: url) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color.gray
                                }
                                .frame(width: 24, height: 24)
                                .clipShape(Circle())
                            } else {
                                Image(systemName: "person.circle.fill")
                                    .foregroundColor(.gray)
                                    .frame(width: 24, height: 24)
                            }
                            Text(comment.user.name)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        Text(comment.text)
                            .padding(8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                HStack {
                    TextField("Add a comment...", text: $newComment)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Send") {
                        if !newComment.trimmingCharacters(in: .whitespaces).isEmpty {
                            comments.append(Comment(id: UUID(), user: UserStub(name: "You", avatarUrl: nil), text: newComment))
                            newComment = ""
                        }
                    }
                }
            }.padding(.horizontal)
            Spacer()
        }
        .padding(.top)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isOwner {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            showDeleteAlert = true
                        } label: {
                            Label("Delete Favorite", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title2)
                    }
                }
            }
        }
        .alert(isPresented: $showDeleteAlert) {
            Alert(
                title: Text("Delete Favorite"),
                message: Text("Are you sure you want to remove this album from your favorites?"),
                primaryButton: .destructive(Text("Delete"), action: onDelete),
                secondaryButton: .cancel()
            )
        }
        .onAppear {
            loadReview()
        }
        .onDisappear {
            // Save immediately when view disappears
            saveTask?.cancel()
            Task {
                await profileViewModel.updateAlbumReview(album, review: review)
            }
        }
    }
    
    private func loadReview() {
        isLoadingReview = true
        Task {
            if let savedReview = await profileViewModel.getAlbumReview(album) {
                await MainActor.run {
                    review = savedReview
                    isLoadingReview = false
                }
            } else {
                await MainActor.run {
                    review = ""
                    isLoadingReview = false
                }
            }
        }
    }
} 