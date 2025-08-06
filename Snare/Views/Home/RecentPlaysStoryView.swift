import SwiftUI

/// A full-screen pager that lets you swipe horizontally between the RecentPlaysSheet for each followed user.
/// It reuses the existing RecentPlaysSheet view so we don't duplicate UI code.
struct RecentPlaysStoryView: View {
    // The profile that was originally tapped so we can start on that page
    let initialProfile: Profile
    // The exact same following users list that the HomeView is using
    let followingUsers: [Profile]
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    // Index of the currently visible page in the TabView
    @State private var selectedIndex: Int = 0
    @State private var showOptionsSheet = false
    @State private var viewedProfiles: Set<String> = []

    init(initialProfile: Profile, followingUsers: [Profile]) {
        self.initialProfile = initialProfile
        self.followingUsers = followingUsers
        print("🎭 RecentPlaysStoryView initialized with \(followingUsers.count) users")
        print("🎯 Initial profile: \(initialProfile.display_name ?? initialProfile.username ?? "Unknown")")
        // Set the starting index based on the tapped avatar
        // We'll set the index in onAppear
    }
    
    // Get the currently visible profile
    private var currentProfile: Profile? {
        guard selectedIndex < followingUsers.count else { return nil }
        return followingUsers[selectedIndex]
    }
    
    // Check if current profile is the authenticated user
    private var isCurrentUser: Bool {
        guard let currentProfileId = currentProfile?.id,
              let currentUserId = authViewModel.user?.id else { return false }
        return currentProfileId == currentUserId
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            TabView(selection: $selectedIndex) {
                ForEach(followingUsers.indices, id: \.self) { index in
                    let profile = followingUsers[index]
                    // Re-use the existing sheet layout for each page
                    RecentPlaysSheet(profile: profile)
                        .environmentObject(authViewModel)
                        .tag(index)
                }
            }
            // Hide the default page dots – we don't want any visual indicator
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            .onChange(of: selectedIndex) { newIndex in
                // When user swipes to a new profile, track it as viewed
                if newIndex < followingUsers.count {
                    let newProfile = followingUsers[newIndex]
                    viewedProfiles.insert(newProfile.id)
                    
                    // Preload adjacent users for a smoother swiping experience
                    Task.detached {
                        await self.preloadAdjacentUserHistory(allUsers: followingUsers, currentIndex: newIndex)
                    }
                }
            }

            // Header buttons
            HStack {
                // Close (X) button - always on the left
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(Color(.systemGray3))
                }
                
                Spacer()
                
                // Three dots menu - only for current user
                if isCurrentUser {
                    Button(action: { showOptionsSheet = true }) {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(Color(.systemGray3))
                    }
                }
            }
            .padding()
        }
        .onAppear {
            print("🎬 RecentPlaysStoryView appeared")
            // Set the starting index based on the tapped avatar
            if let idx = followingUsers.firstIndex(where: { $0.id == initialProfile.id }) {
                selectedIndex = idx
                print("🎯 Set selectedIndex to \(idx)")
            } else {
                print("⚠️ Could not find initial profile in following users list")
            }
            
            // Mark the initial profile as viewed
            viewedProfiles.insert(initialProfile.id)
            
            // ULTRA-FAST: Preload listening history for adjacent users in background
            Task.detached {
                await self.preloadAdjacentUserHistory(allUsers: followingUsers, currentIndex: selectedIndex)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dismissRecentPlays)) { _ in
            dismiss()
        }
        .onDisappear {
            // Mark all viewed profiles as viewed and refresh the carousel order
            Task {
                // Mark all profiles that were viewed during this session
                for profileId in viewedProfiles {
                    NewMusicIndicatorService.shared.markProfileAsViewed(for: profileId)
                }
                
                // Refresh the carousel order in background
                await HomeViewCacheManager.shared.loadAndSortFollowingUsers(forceRefresh: true)
            }
        }
        .sheet(isPresented: $showOptionsSheet) {
            if let currentProfile = currentProfile {
                ListeningHistoryOptionsSheet(
                    profile: currentProfile,
                    onDismiss: { showOptionsSheet = false }
                )
                .environmentObject(authViewModel)
            }
        }
    }
    

    
    /// Preload listening history for adjacent users to enable smooth swiping
    private func preloadAdjacentUserHistory(allUsers: [Profile], currentIndex: Int) async {
        let adjacentIndices = [currentIndex - 1, currentIndex + 1].filter { $0 >= 0 && $0 < allUsers.count }
        
        for index in adjacentIndices {
            let user = allUsers[index]
            if let userId = UUID(uuidString: user.id) {
                Task.detached {
                    try? await SupabaseService.shared.fetchListeningHistory(userId: userId, limit: 25)
                }
            }
        }
    }
    
    /// Sort users using centralized sorting logic for consistency
    private func sortUsersByActivity(_ users: [Profile]) async -> [Profile] {
        return HomeViewCacheManager.sortProfilesByPriority(users)
    }
}
