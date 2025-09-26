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
            ZStack {
                Color(UIColor.systemBackground).ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Search field section
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                            TextField("To: Search", text: $query)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .onChange(of: query) { handleQueryChange($0) }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(UIColor.secondarySystemBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
                        )
                        .padding(.horizontal, 16)

                        // Quick actions removed per design

                        // Suggested header
                        Text("Suggested")
                            .font(.title3).bold()
                            .padding(.top, 10)
                            .padding(.horizontal, 16)

                        // Results list (recently messaged when query empty)
                        LazyVStack(spacing: 0) {
                            if results.isEmpty && isSearching {
                                ForEach(0..<6, id: \.self) { _ in
                                    suggestedRowSkeleton()
                                }
                            } else {
                                ForEach(results, id: \.id) { profile in
                                    Button {
                                        onSelect(profile)
                                        dismiss()
                                    } label: {
                                        suggestedRow(profile: profile)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .scrollIndicators(.hidden)

                if isSearching { ProgressView() }
            }
            .navigationTitle("New message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                    }
                }
            }
        }
        .onSubmit(of: .search) { performSearch() }
        .task {
            await loadSuggestionsIfNeeded()
        }
    }

    // MARK: - Rows
    private func quickActionRow(icon: String, title: String, badge: String?) -> some View {
        HStack {
            ZStack {
                Circle().fill(Color(UIColor.secondarySystemBackground))
                Image(systemName: icon).foregroundColor(.primary)
            }
            .frame(width: 44, height: 44)

            Text(title)
                .font(.body)
                .foregroundColor(.primary)

            Spacer()

            if let badge = badge {
                Text(badge)
                    .font(.caption2).fontWeight(.bold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.blue))
            }

            Image(systemName: "chevron.right").foregroundColor(Color(UIColor.tertiaryLabel))
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.systemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
    }

    private func suggestedRow(profile: Profile) -> some View {
        HStack(spacing: 12) {
            ProfileAvatar.small(avatarUrl: profile.avatar_url, userId: profile.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName ?? profile.username ?? "User")
                    .foregroundColor(.primary)
                    .fontWeight(.semibold)
                if let username = profile.username {
                    Text(username)
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundColor(Color(UIColor.tertiaryLabel))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func suggestedRowSkeleton() -> some View {
        HStack(spacing: 12) {
            Circle().fill(Color.gray.opacity(0.25)).frame(width: 40, height: 40).shimmer()
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.3)).frame(height: 14).shimmer()
                RoundedRectangle(cornerRadius: 4).fill(Color.gray.opacity(0.2)).frame(width: 120, height: 12).shimmer()
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func performSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        Task {
            do {
                // Search by username OR display_name
                let resp: [Profile] = try await SupabaseService.shared.client.database
                    .from("profiles")
                    .select()
                    .or("username.ilike.%\(q)%,display_name.ilike.%\(q)%")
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
            // Show recent suggestions when cleared
            Task { await loadSuggestionsIfNeeded() }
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

    private func loadSuggestionsIfNeeded() async {
        do {
            let recent = try await SupabaseService.shared.fetchRecentlyMessaged(limit: 20)
            await MainActor.run { self.results = recent }
        } catch {
            // Silent fail; keep results empty
        }
    }
}

#Preview {
    UserSearchView { _ in }
}


