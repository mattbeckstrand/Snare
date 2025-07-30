import SwiftUI

/// A full-screen pager that lets you swipe horizontally between the RecentPlaysSheet for each followed user.
/// It reuses the existing RecentPlaysSheet view so we don't duplicate UI code.
struct RecentPlaysStoryView: View {
    // Shared view model that already contains the following list & history loader
    @ObservedObject var followingMusicVM: FollowingMusicViewModel
    // The profile that was originally tapped so we can start on that page
    let initialProfile: Profile
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    // Index of the currently visible page in the TabView
    @State private var selectedIndex: Int = 0
    @State private var showOptionsSheet = false

    init(followingMusicVM: FollowingMusicViewModel, initialProfile: Profile) {
        self.followingMusicVM = followingMusicVM
        self.initialProfile = initialProfile
        // Set the starting index based on the tapped avatar
        if let idx = followingMusicVM.following.firstIndex(where: { $0.id == initialProfile.id }) {
            _selectedIndex = State(initialValue: idx)
        }
    }
    
    // Get the currently visible profile
    private var currentProfile: Profile? {
        guard selectedIndex < followingMusicVM.following.count else { return nil }
        return followingMusicVM.following[selectedIndex]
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
                ForEach(followingMusicVM.following.indices, id: \.self) { index in
                    let profile = followingMusicVM.following[index]
                    // Re-use the existing sheet layout for each page
                    RecentPlaysSheet(profile: profile, followingMusicVM: followingMusicVM)
                        .environmentObject(authViewModel)
                        .tag(index)
                        .onAppear {
                            // Mark this profile as viewed so its new-music ring disappears
                            NewMusicIndicatorService.shared.markProfileAsViewed(for: profile.id)
                            // Load this user's history only if it's not already loaded
                            Task {
                                // Only load if we don't have history for this user or if selectedUser is different
                                if followingMusicVM.selectedUser?.id != profile.id || followingMusicVM.userHistory.isEmpty {
                                    await followingMusicVM.loadHistory(for: profile)
                                }
                            }
                        }
                }
            }
            // Hide the default page dots – we don't want any visual indicator
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))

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
        .onReceive(NotificationCenter.default.publisher(for: .dismissRecentPlays)) { _ in
            dismiss()
        }
        .sheet(isPresented: $showOptionsSheet) {
            ListeningHistoryOptionsSheet(
                profile: currentProfile,
                followingMusicVM: followingMusicVM,
                onDismiss: { showOptionsSheet = false }
            )
            .environmentObject(authViewModel)
        }
    }
}