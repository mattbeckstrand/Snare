import SwiftUI

/// A full-screen pager that lets you swipe horizontally between the RecentPlaysSheet for each followed user.
/// It reuses the existing RecentPlaysSheet view so we don’t duplicate UI code.
struct RecentPlaysStoryView: View {
    // Shared view model that already contains the following list & history loader
    @ObservedObject var followingMusicVM: FollowingMusicViewModel
    // The profile that was originally tapped so we can start on that page
    let initialProfile: Profile
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    // Index of the currently visible page in the TabView
    @State private var selectedIndex: Int = 0

    init(followingMusicVM: FollowingMusicViewModel, initialProfile: Profile) {
        self.followingMusicVM = followingMusicVM
        self.initialProfile = initialProfile
        // Set the starting index based on the tapped avatar
        if let idx = followingMusicVM.following.firstIndex(where: { $0.id == initialProfile.id }) {
            _selectedIndex = State(initialValue: idx)
        }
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
                            // Refresh ordering because viewing may change indicator priority
                            Task {
                                await followingMusicVM.loadFollowing()
                            }
                            // Load this user’s history without resetting the cover
                            Task {
                                await followingMusicVM.loadHistory(for: profile)
                            }
                        }
                }
            }
            // Hide the default page dots – we don’t want any visual indicator
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))

            // Close (X) button
            Button(action: { dismiss() }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(Color(.systemGray3))
                    .padding()
            }
        }
    }
}