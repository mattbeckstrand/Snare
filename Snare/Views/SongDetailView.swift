import SwiftUI

struct SongDetailView: View {
    let song: Song
    let isOwner: Bool
    var onDelete: () -> Void
    @State private var showMenu = false
    @State private var showDeleteAlert = false
    @State private var userNote: String = ""
    @State private var comments: [String] = ["Great pick!", "This song is a classic."]
    @State private var newComment: String = ""
    @StateObject private var profileViewModel = ProfileViewModel()
    @State private var isLoadingReview = false
    @State private var saveTask: Task<Void, Never>?
    
    var body: some View {
        VStack(spacing: 16) {
            if let url = URL(string: song.albumArtUrl), !song.albumArtUrl.isEmpty {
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
                        Image(systemName: "music.note")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                    )
            }
            Text(song.title)
                .font(.title2).fontWeight(.bold)
                .multilineTextAlignment(.center)
            Text(song.artist)
                .font(.headline).foregroundColor(.secondary)
            Text(song.album)
                .font(.subheadline).foregroundColor(.gray)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Note")
                    .font(.headline)
                if isLoadingReview {
                    ProgressView()
                        .frame(height: 60)
                } else {
                    ZStack(alignment: .topLeading) {
                        if userNote.isEmpty {
                            Text("Leave a review")
                                .foregroundColor(.gray)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 8)
                        }
                        TextEditor(text: $userNote)
                            .frame(height: 60)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: userNote) { newValue in
                                // Cancel previous save task
                                saveTask?.cancel()
                                
                                // Create new debounced save task
                                saveTask = Task {
                                    try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second delay
                                    if !Task.isCancelled {
                                        await profileViewModel.updateSongReview(song, review: newValue)
                                    }
                                }
                            }
                    }
                }
            }.padding(.horizontal)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Comments")
                    .font(.headline)
                ForEach(comments, id: \.self) { comment in
                    Text(comment)
                        .padding(8)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    TextField("Add a comment...", text: $newComment)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Send") {
                        if !newComment.trimmingCharacters(in: .whitespaces).isEmpty {
                            comments.append(newComment)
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
                message: Text("Are you sure you want to remove this song from your favorites?"),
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
                await profileViewModel.updateSongReview(song, review: userNote)
            }
        }
    }
    
    private func loadReview() {
        isLoadingReview = true
        Task {
            if let review = await profileViewModel.getSongReview(song) {
                await MainActor.run {
                    userNote = review
                    isLoadingReview = false
                }
            } else {
                await MainActor.run {
                    userNote = ""
                    isLoadingReview = false
                }
            }
        }
    }
} 