import SwiftUI
import Supabase

/// Sheet displaying profiles who liked a review.
struct ReviewLikersSheet: View {
    let reviewId: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var profiles: [Profile] = []
    @State private var isLoading = true
    
    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .padding()
                } else if profiles.isEmpty {
                    Text("No likes yet")
                        .foregroundColor(.secondary)
                        .padding()
                } else {
                    List(profiles) { profile in
                        HStack(spacing: 12) {
                            ProfileAvatar(avatarUrl: profile.avatarURL, size: 40)
                            VStack(alignment: .leading) {
                                Text(profile.displayName ?? profile.username ?? "Unknown")
                                    .font(.body)
                                    .fontWeight(.medium)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Liked by")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { Task { await loadLikers() } }
    }
    
    private func loadLikers() async {
        do {
            let client = SupabaseService.shared.client
            // Fetch likes
            let likes: [ReviewLike] = try await client.database
                .from("review_likes")
                .select()
                .eq("review_id", value: reviewId.uuidString)
                .execute()
                .value
            let userIds = likes.map { $0.userId.uuidString }
            guard !userIds.isEmpty else {
                await MainActor.run { self.isLoading = false }
                return
            }
            // Fetch profiles
            let profiles: [Profile] = try await client.database
                .from("profiles")
                .select()
                .in("id", values: userIds)
                .execute()
                .value
            await MainActor.run {
                self.profiles = profiles
                self.isLoading = false
            }
        } catch {
            print("Error loading review likers: \(error)")
            await MainActor.run { self.isLoading = false }
        }
    }
}

#if DEBUG
struct ReviewLikersSheet_Previews: PreviewProvider {
    static var previews: some View {
        ReviewLikersSheet(reviewId: UUID())
    }
}
#endif 