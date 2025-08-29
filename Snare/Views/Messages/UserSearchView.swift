import SwiftUI

struct UserSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""
    @State private var results: [Profile] = []
    @State private var isSearching: Bool = false
    @State private var debounceTask: Task<Void, Never>? = nil
    let onSelect: (Profile) -> Void

    var body: some View {
        NavigationView {
            List(results, id: \.id) { profile in
                Button {
                    print("[UserSearch] Selected user id=\(profile.id) username=\(profile.username ?? "")")
                    onSelect(profile)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle")
                            .font(.title3)
                            .foregroundColor(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.displayName ?? profile.username ?? "User")
                                .foregroundColor(.primary)
                            if let username = profile.username { Text("@\(username)").foregroundColor(.secondary).font(.caption) }
                        }
                    }
                }
            }
            .overlay {
                if isSearching { ProgressView() }
            }
            .navigationTitle("New Message")
            .searchable(text: $query, placement: .navigationBarDrawer, prompt: "Search users")
            .onChange(of: query) { newValue in
                handleQueryChange(newValue)
            }
            .onSubmit(of: .search) { performSearch() }
            .scrollContentBackground(.hidden)
            .background(
                LinearGradient(
                    colors: [
                        Color(UIColor.systemBackground),
                        Color(UIColor.secondarySystemBackground)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
        }
    }

    private func performSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        Task {
            do {
                // Simple search by username
                let resp: [Profile] = try await SupabaseService.shared.client.database
                    .from("profiles")
                    .select()
                    .ilike("username", value: "%\(q)%")
                    .limit(30)
                    .execute()
                    .value
                await MainActor.run {
                    results = resp
                    isSearching = false
                }
            } catch {
                await MainActor.run { isSearching = false }
            }
        }
    }

    private func handleQueryChange(_ value: String) {
        let q = value.trimmingCharacters(in: .whitespacesAndNewlines)
        // Clear previous debounce
        debounceTask?.cancel()
        // If empty, clear results immediately and stop
        guard !q.isEmpty else {
            results = []
            isSearching = false
            return
        }
        // Debounce ~250ms
        debounceTask = Task { @MainActor in
            isSearching = true
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            performSearch()
        }
    }
}

#Preview {
    UserSearchView { _ in }
}


