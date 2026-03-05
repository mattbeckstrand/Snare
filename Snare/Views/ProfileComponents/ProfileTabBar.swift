import SwiftUI

// MARK: - Profile Tab Bar (extracted from ProfileView)

extension ProfileView {

    var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(availableTabs, id: \.self) { tab in
                tabButton(for: tab)
            }
        }
        .padding(.top, 6)
    }

    func tabButton(for tab: ProfileTab) -> some View {
        Button(action: {
            selectedProfileTab = tab
            // Refresh reply count when replies tab is selected
            if tab == .replies {
                Task {
                    await viewModel.forceRefreshReplyCount()
                    clearTabNumberCache()
                }
            }
            // Sync playlists to database when playlists tab is selected
            if tab == .playlists {
                Task {
                    await viewModel.syncPlaylistsToDatabase()
                    clearTabNumberCache()
                }
            }
        }) {
            VStack(spacing: 1) {
                let tabNumberText = tabNumber(for: tab)
                let isLoading = tabNumberText == "..."

                Text(tabNumberText)
                    .appTextStyle(.body)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)
                    .animation(.snareStateChange, value: tabNumberText)
                    .transition(.snareHintOverlay)
                    .modifier(LoadingIndicatorModifier(isLoading: isLoading))

                Text(tab.rawValue)
                    .appTextStyle(.footnote)
                    .foregroundColor(selectedProfileTab == tab ? .primary : .secondary)

                if selectedProfileTab == tab {
                    Rectangle()
                        .fill(Color.blue)
                        .frame(height: 2)
                        .padding(.top, 2)
                        .transition(.snareTabContent)
                } else {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 2)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    var repliesSearchBar: some View {
        Group {
            if selectedProfileTab == .replies && showRepliesSearch {
                HStack {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .appTextStyle(.body)
                            .foregroundColor(.secondary)

                        TextField("Search replies...", text: $repliesSearchText)
                            .appTextStyle(.body)
                            .textFieldStyle(PlainTextFieldStyle())

                        if !repliesSearchText.isEmpty {
                            Button(action: { repliesSearchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .appTextStyle(.body)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
    }

    var mainContent: some View {
        Group {
            if selectedProfileTab == .listens {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

                if hasAccess {
                    ListensWrappedView(viewModel: viewModel)
                        .padding(.top, 12)
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .reviews {
                UnifiedReviewsView(
                    viewModel: viewModel,
                    showReviewCreation: $showReviewCreation
                )
            } else if selectedProfileTab == .playlists {
                let hasAccess = viewModel.platformConnections.contains { $0.platform?.name.lowercased() == "apple music" }

                if hasAccess {
                    PlaylistsView(viewModel: viewModel)
                        .padding(.top, 0)
                } else {
                    EmptyView()
                }
            } else if selectedProfileTab == .replies {
                RepliesView(
                    viewModel: viewModel,
                    searchText: repliesSearchText,
                    navigationState: $repliesNavigationState,
                    selectedReviewForDetail: $selectedReviewForDetail,
                    activeDiscoveryForDetail: $activeDiscoveryForDetail
                )
                .padding(.top, 0)
            }
        }
    }

    func navigateToNextTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }

        let nextIndex = (currentIndex + 1) % allTabs.count
        selectedProfileTab = allTabs[nextIndex]

        if selectedProfileTab == .replies {
            Task {
                await viewModel.forceRefreshReplyCount()
                clearTabNumberCache()
            }
        }
        if selectedProfileTab == .playlists {
            Task {
                await viewModel.syncPlaylistsToDatabase()
                clearTabNumberCache()
            }
        }
    }

    func navigateToPreviousTab() {
        let allTabs = availableTabs
        guard let currentIndex = allTabs.firstIndex(of: selectedProfileTab) else { return }

        let previousIndex = currentIndex == 0 ? allTabs.count - 1 : currentIndex - 1
        selectedProfileTab = allTabs[previousIndex]

        if selectedProfileTab == .replies {
            Task {
                await viewModel.forceRefreshReplyCount()
                clearTabNumberCache()
            }
        }
        if selectedProfileTab == .playlists {
            Task {
                await viewModel.syncPlaylistsToDatabase()
                clearTabNumberCache()
            }
        }
    }
}
