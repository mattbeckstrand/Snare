import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var friendsActivity: [ListeningHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func fetchFriendsActivity() {
        isLoading = true
        error = nil
        
        // In a real app, we would use Combine cancellables
        Task {
            do {
                let activity = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchFriendsListeningActivity()
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            }
                        }, receiveValue: { value in
                            continuation.resume(returning: value)
                        })
                        .store(in: &self.cancellables)
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.friendsActivity = activity
                    self?.isLoading = false
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
}

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @State private var selectedTab = 0
    
    // Add a helper for creating system background colors
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Use a subtle background color
                Color(hex: "F8F8F8")
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Main content - removed Stories section
                    ZStack {
                        if viewModel.isLoading {
                            ProgressView()
                        } else if let error = viewModel.error {
                            ErrorView(error: error) {
                                viewModel.fetchFriendsActivity()
                            }
                        } else if viewModel.friendsActivity.isEmpty {
                            EmptyStateView()
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 16) {
                                    ForEach(viewModel.friendsActivity) { activity in
                                        FriendActivityCard(activity: activity)
                                    }
                                }
                                .padding(.horizontal)
                                .padding(.bottom, 16)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Listening Now")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Text("Snare")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.purple)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        viewModel.fetchFriendsActivity()
                    }) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.purple)
                    }
                }
            }
        }
        .onAppear {
            viewModel.fetchFriendsActivity()
        }
    }
}

// Empty state view with Airbnb-style illustrations
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "music.note.list")
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .foregroundColor(.purple.opacity(0.8))
                .padding()
                .background(
                    Circle()
                        .fill(Color.purple.opacity(0.1))
                        .frame(width: 160, height: 160)
                )
            
            Text("No Friend Activity Yet")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("Find friends to see what they're listening to in real-time")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(.gray)
                .padding(.horizontal, 40)
            
            Button(action: {
                // TODO: Navigate to friend finder
            }) {
                Text("Find Friends")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 36)
                    .background(
                        LinearGradient(
                            colors: [.purple, Color(hex: "8A2BE2")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .shadow(color: .purple.opacity(0.3), radius: 15, x: 0, y: 8)
            .padding(.top, 10)
        }
        .padding()
    }
}

// Error view with Airbnb-style design
struct ErrorView: View {
    let error: String
    let retryAction: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .resizable()
                .scaledToFit()
                .frame(width: 50, height: 50)
                .foregroundColor(.orange)
                .padding(.bottom, 10)
            
            Text("Something went wrong")
                .font(.title3)
                .fontWeight(.semibold)
            
            Text(error)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button(action: retryAction) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise")
                    Text("Try Again")
                }
                .font(.headline)
                .fontWeight(.semibold)
                .padding(.vertical, 14)
                .padding(.horizontal, 30)
                .background(Color.purple)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .shadow(color: .purple.opacity(0.2), radius: 10, x: 0, y: 5)
        }
        .padding()
    }
}

struct FriendActivityCard: View {
    let activity: ListeningHistoryEntry
    @State private var isLiked = false
    @State private var showingMessageView = false
    
    private func timeAgo(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with user info
            HStack(spacing: 12) {
                // User avatar with navigation to profile
                NavigationLink(destination: FriendProfileView(userID: activity.userID)) {
                    if let avatarUrl = activity.user?.avatarUrl, let url = URL(string: avatarUrl) {
                        AsyncImage(url: url) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Color.gray
                        }
                        .frame(width: 38, height: 38)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .frame(width: 38, height: 38)
                            .foregroundColor(.gray)
                    }
                }
                
                // Username and timestamp with navigation to profile
                NavigationLink(destination: FriendProfileView(userID: activity.userID)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activity.user?.username ?? "Unknown User")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text(timeAgo(from: activity.timestamp))
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                }
                
                Spacer()
                
                // Message button to start conversation
                Button(action: {
                    showingMessageView = true
                }) {
                    Image(systemName: "message")
                        .font(.system(size: 16))
                        .foregroundColor(.purple)
                }
                .padding(.horizontal, 8)
                .sheet(isPresented: $showingMessageView) {
                    if let user = activity.user {
                        DirectMessageView(otherUser: user)
                    }
                }
                
                // More options button
                Button(action: {
                    // Show options
                }) {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.gray)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            
            // Song card (styled like Instagram post)
            if let song = activity.song {
                VStack(spacing: 0) {
                    // Album art (full width like Instagram)
                    AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                    }
                    .frame(height: 300)
                    .clipped()
                    
                    // Action buttons
                    HStack(spacing: 16) {
                        Button(action: { isLiked.toggle() }) {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 20))
                                .foregroundColor(isLiked ? .red : .primary)
                        }
                        
                        Button(action: {
                            showingMessageView = true
                        }) {
                            Image(systemName: "message")
                                .font(.system(size: 20))
                        }
                        
                        Button(action: {}) {
                            Image(systemName: "paperplane")
                                .font(.system(size: 20))
                        }
                        
                        Spacer()
                        
                        Button(action: {}) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.purple)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    
                    // Song details
                    VStack(alignment: .leading, spacing: 6) {
                        Text(song.title)
                            .font(.system(size: 16, weight: .semibold))
                        
                        Text("\(song.artist) • \(song.album)")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                        
                        HStack {
                            Image(systemName: "music.note")
                                .font(.caption)
                                .foregroundColor(.purple)
                            
                            Text(song.genre)
                                .font(.caption)
                                .foregroundColor(.purple)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.purple.opacity(0.1))
                                .cornerRadius(4)
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
                }
                .background(Color.white)
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
            }
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthViewModel())
} 