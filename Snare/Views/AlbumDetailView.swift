import SwiftUI

struct AlbumDetailView: View {
    let album: Album
    let isOwner: Bool
    var onDelete: () -> Void
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var rating: Int = 0
    @State private var review: String = "Why I love this album..."
    @State private var comments: [Comment] = [
        Comment(id: UUID(), user: UserStub(name: "Alice", avatarUrl: nil), text: "Classic!"),
        Comment(id: UUID(), user: UserStub(name: "Bob", avatarUrl: nil), text: "One of my favorites.")
    ]
    @State private var newComment: String = ""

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
                ExpandingTextEditor(text: $review, placeholder: "Why I love this album...")
            }.padding(.horizontal)
            Divider()
            // --- Comments section ---
            VStack(alignment: .leading, spacing: 8) {
                Text("Comments")
                    .font(.headline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(comments) { comment in
                            HStack(alignment: .top, spacing: 8) {
                                if let avatarUrl = comment.user.avatarUrl, let url = URL(string: avatarUrl) {
                                    AsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Color(.systemGray5)
                                    }
                                    .frame(width: 32, height: 32)
                                    .clipShape(Circle())
                                } else {
                                    Circle().fill(Color(.systemGray5)).frame(width: 32, height: 32)
                                        .overlay(Image(systemName: "person.fill").foregroundColor(.gray))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(comment.user.name).font(.subheadline).bold()
                                    Text(comment.text).font(.body)
                                }
                                Spacer()
                            }
                        }
                    }
                }.frame(maxHeight: 120)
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
    }
} 