import SwiftUI

// MARK: - Profile Context Buttons (extracted from ProfileView)

extension ProfileView {

    var contextButtons: some View {
        Group {
            if selectedProfileTab == .reviews {
                reviewsContextButtons
            } else if selectedProfileTab == .listens {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

                if hasAccess {
                    listensContextButtons
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .playlists {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

                if hasAccess {
                    playlistsContextButtons
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .replies {
                repliesContextButtons
            }
        }
    }

    var reviewsContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { showReviewCreation.toggle() }) {
                HStack(spacing: 6) {
                    Image(systemName: showReviewCreation ? "minus" : "plus")
                        .appTextStyle(.secondary)
                    Text(showReviewCreation ? "Cancel" : "Add Review")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    var listensContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { activeSheet = .recentlyPlayed }) {
                HStack(spacing: 6) {
                    Text("Recently Listened")
                    .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    var playlistsContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: {
                Task {
                    await viewModel.fetchPlaylists()
                }
                showPlaylistSelector = true
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .appTextStyle(.secondary)
                    Text("Add Playlists")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    var repliesContextButtons: some View {
        HStack {
            followersFollowingCounts
            connectedPlatforms
            Spacer()
            Button(action: { showRepliesSearch.toggle() }) {
                HStack(spacing: 6) {
                    Image(systemName: showRepliesSearch ? "xmark" : "magnifyingglass")
                        .appTextStyle(.secondary)
                    Text(showRepliesSearch ? "Cancel" : "Search")
                        .appTextStyle(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(hex: "#007AFF"))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    var followersFollowingCounts: some View {
        HStack(spacing: 16) {
            Button(action: { showFollowers = true }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followerCount)")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                    Text("followers")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())

            Button(action: { showFollowing = true }) {
                HStack(spacing: 4) {
                    Text("\(viewModel.followingCount)")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                    Text("following")
                        .appTextStyle(.caption)
                        .foregroundColor(.gray)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    var connectedPlatforms: some View {
        Group {
            let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

            if hasAccess && !getConnectedPlatforms().isEmpty {
                HStack(spacing: 8) {
                    ForEach(getConnectedPlatforms(), id: \.self) { platform in
                        platformLogo(for: platform)
                    }
                }
                .padding(.leading, 12)
            }
        }
    }
}
