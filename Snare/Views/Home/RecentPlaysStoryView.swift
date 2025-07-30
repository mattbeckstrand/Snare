import SwiftUI

/// A full-screen pager that lets you swipe horizontally between the RecentPlaysSheet for each followed user.
/// It reuses the existing RecentPlaysSheet view so we don't duplicate UI code.
struct RecentPlaysStoryView: View {
    // The profile that was originally tapped so we can start on that page
    let initialProfile: Profile
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    // Index of the currently visible page in the TabView
    @State private var selectedIndex: Int = 0
    @State private var showOptionsSheet = false
    @State private var followingUsers: [Profile] = []

    init(initialProfile: Profile) {
        self.initialProfile = initialProfile
        // Set the starting index based on the tapped avatar
        // We'll load the following users and set the index in onAppear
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
                // When user swipes to a new profile, mark it as viewed
                if newIndex < followingUsers.count {
                    let newProfile = followingUsers[newIndex]
                    NewMusicIndicatorService.shared.markProfileAsViewed(for: newProfile.id)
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
            // ULTRA-FAST: Load following users and set initial index
            Task {
                await loadFollowingUsers()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dismissRecentPlays)) { _ in
            dismiss()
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
    
    /// Load following users and set the initial index
    private func loadFollowingUsers() async {
        do {
            // ULTRA-FAST: Use cached data from HomeView for instant display
            // Get the already-sorted following users from the cache manager
            let cachedFollowingUsers = await HomeViewCacheManager.shared.getFollowingUsers()
            let currentProfile = await SharedDataManager.shared.getCurrentUserProfile()
            
            // Combine all users (current user + following users)
            var allUsers: [Profile] = []
            
            // Add current profile if it exists
            if let currentProfile = currentProfile {
                allUsers.append(currentProfile)
            }
            
            // Add following users (already sorted from cache)
            allUsers.append(contentsOf: cachedFollowingUsers)
            
            await MainActor.run {
                self.followingUsers = allUsers
                
                // Set the starting index based on the tapped avatar
                if let idx = allUsers.firstIndex(where: { $0.id == initialProfile.id }) {
                    self.selectedIndex = idx
                }
            }
            
            // ULTRA-FAST: Preload listening history for adjacent users in background
            Task.detached {
                await self.preloadAdjacentUserHistory(allUsers: allUsers, currentIndex: self.selectedIndex)
            }
            
        } catch {
            print("❌ [RecentPlaysStoryView] Error loading following users: \(error)")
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
    
    /// Sort users by their recent listening activity
    private func sortUsersByActivity(_ users: [Profile]) async -> [Profile] {
        do {
            // Get recent listening activity for all users
            let userIds = users.compactMap { UUID(uuidString: $0.id) }
            let recentActivity = try await ListeningHistoryService.shared.getRecentActivityForUsers(userIds: userIds)
            
            // Group activity by user and count recent plays (last 7 days)
            let sevenDaysAgo = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            var userActivityCounts: [String: Int] = [:]
            
            for activity in recentActivity {
                if activity.timestamp > sevenDaysAgo {
                    let userId = activity.userId.uuidString
                    userActivityCounts[userId, default: 0] += 1
                }
            }
            
            // Sort users by priority: current user first, then new music indicators, then activity count
            let sortedUsers = users.sorted { user1, user2 in
                // First priority: current user always comes first
                let isCurrentUser1 = user1.id.lowercased() == AuthService.shared.session?.user.id.uuidString.lowercased()
                let isCurrentUser2 = user2.id.lowercased() == AuthService.shared.session?.user.id.uuidString.lowercased()
                
                if isCurrentUser1 && !isCurrentUser2 { return true }
                if !isCurrentUser1 && isCurrentUser2 { return false }
                
                // Second priority: new music indicators
                let hasNewMusic1 = NewMusicIndicatorService.shared.hasNewMusic(for: user1.id)
                let hasNewMusic2 = NewMusicIndicatorService.shared.hasNewMusic(for: user2.id)
                
                if hasNewMusic1 && !hasNewMusic2 { return true }
                if !hasNewMusic1 && hasNewMusic2 { return false }
                
                // Third priority: activity count
                let activity1 = userActivityCounts[user1.id, default: 0]
                let activity2 = userActivityCounts[user2.id, default: 0]
                
                return activity1 > activity2
            }
            
            return sortedUsers
        } catch {
            print("❌ [RecentPlaysStoryView] Error sorting users by activity: \(error)")
            return users
        }
    }
}