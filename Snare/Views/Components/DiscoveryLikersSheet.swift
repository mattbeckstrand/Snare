import SwiftUI

struct DiscoveryLikersSheet: View {
    let discoveryId: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var profiles: [Profile] = []
    @State private var isLoading = true

    // Extract the conditional content into a separate @ViewBuilder property to avoid
    // generic type inference issues inside the Group container.
    @ViewBuilder
    private var content: some View {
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

    var body: some View {
        NavigationStack {
            content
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
            let likes = try await DiscoveryService.shared.getLikers(for: discoveryId.uuidString)
            await MainActor.run {
                self.profiles = likes
                self.isLoading = false
            }
        } catch {
            print("Error loading likers: \(error)")
            await MainActor.run { self.isLoading = false }
        }
    }
}

#Preview {
    DiscoveryLikersSheet(discoveryId: UUID())
} 