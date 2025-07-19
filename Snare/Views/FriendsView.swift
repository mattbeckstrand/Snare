import SwiftUI

struct FriendsView: View {
    @ObservedObject private var viewModel = FriendsViewModel.shared
    
    var body: some View {
        NavigationView {
            List {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .center)
                } else if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                // Popular Users Section (Carousel)
                if !viewModel.popularTastemakers.isEmpty {
                    Section(header: Text("Popular People")) {
                        TabView {
                            ForEach(Array(viewModel.popularTastemakers.prefix(5))) { tastemaker in
                                NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: tastemaker.profile.id) ?? UUID())) {
                                    TastemakerCardView(tastemaker: tastemaker)
                                        .padding(.horizontal, 24)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                        .frame(height: 320)
                        .tabViewStyle(.page(indexDisplayMode: .automatic))
                    }
                }

                // Contacts Section
                if !viewModel.contactProfiles.isEmpty {
                    Section(header: Text("Your Contacts on Snare")) {
                        ForEach(viewModel.contactProfiles) { profile in
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                UserRowView(user: profile)
                            }
                        }
                    }
                }

                // Suggested Section
                if !viewModel.suggestedProfiles.isEmpty {
                    Section(header: Text("Suggested For You")) {
                        ForEach(viewModel.suggestedProfiles) { profile in
                            NavigationLink(destination: ProfileNavigationHelper.profileView(for: UUID(uuidString: profile.id) ?? UUID())) {
                                UserRowView(user: profile)
                            }
                        }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Friends")
            .refreshable {
                await viewModel.refreshAll()
            }
            .onAppear {
                Task {
                    await viewModel.loadInitialData()
                }
            }
        }
    }
}

#Preview {
    FriendsView()
        .environmentObject(AuthViewModel())
} 