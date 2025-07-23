import Foundation
import Combine

class FriendsViewModel: ObservableObject {
    static let shared = FriendsViewModel()
    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleFriendsDataChanged), name: .friendsDataChanged, object: nil)
    }

    // Published properties for UI binding
    @Published var popularProfiles: [Profile] = []
    @Published var popularTastemakers: [Tastemaker] = []
    @Published var contactProfiles: [Profile] = []
    @Published var suggestedProfiles: [Profile] = []

    // Loading / state flags
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    // Reference to service layer
    private let friendsService = FriendsService.shared

    // MARK: - Data Loading
    @MainActor
    func loadInitialData() async {
        guard popularProfiles.isEmpty && contactProfiles.isEmpty && suggestedProfiles.isEmpty else { return }
        await refreshAll()
    }

    @MainActor
    func refreshAll() async {
        isLoading = true
        errorMessage = nil // Clear previous error
        defer { isLoading = false }

        do {
            // First, ensure we have a valid user ID using the AuthService session.
            guard let currentUserId = AuthService.shared.session?.user.id else {
                self.errorMessage = "Could not verify user. Please try again."
                self.popularTastemakers = []
                self.contactProfiles = []
                self.suggestedProfiles = []
                return
            }
            let currentUserIdString = currentUserId.uuidString.lowercased()

            // Now that we have a user, fetch the lists.
            async let popular = friendsService.fetchPopularUsers()
            async let contacts = friendsService.fetchContactsOnSnare()
            async let suggested = friendsService.fetchSuggestedUsers()

            let (popularUsers, contactUsers, suggestedUsers) = try await (popular, contacts, suggested)

            // The services should have already filtered, but we do it here again for absolute safety.
            popularProfiles = popularUsers.filter { $0.id.lowercased() != currentUserIdString }

            // Build tastemaker-style objects
            let tastemakers = await withTaskGroup(of: Tastemaker.self, returning: [Tastemaker].self) { group in
                for profile in popularProfiles {
                    group.addTask {
                        async let lastSong = ListeningHistoryService.shared.fetchLastListenedSong(for: profile.id)
                        async let latestDisc = DiscoveryService.shared.fetchLatestDiscovery(for: profile.id)
                        let (song, discovery) = await (lastSong, latestDisc)
                        return Tastemaker(profile: profile, lastListenedSong: song, latestDiscovery: discovery)
                    }
                }

                var results: [Tastemaker] = []
                for await res in group {
                    results.append(res)
                }
                return results.sorted { ($0.profile.followerCount ?? 0) > ($1.profile.followerCount ?? 0) }
            }

            popularTastemakers = tastemakers
            contactProfiles = contactUsers.filter { $0.id.lowercased() != currentUserIdString }
            suggestedProfiles = suggestedUsers.filter { $0.id.lowercased() != currentUserIdString }

        } catch {
            // Ignore benign cancellation or networking cancelled errors
            if error is CancellationError {
                return
            }
            let lowerDesc = error.localizedDescription.lowercased()
            if lowerDesc.contains("cancelled") || lowerDesc.contains("canceled") {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Notification Handling
    @objc private func handleFriendsDataChanged() {
        Task {
            await self.refreshAll()
        }
    }

    // MARK: - Local Helpers
    /// Remove a profile from `suggestedProfiles` after the current user starts following them so the UI updates immediately.
    @MainActor
    func removeSuggestedProfile(withId id: String) {
        suggestedProfiles.removeAll { $0.id == id }
    }
} 
