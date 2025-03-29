import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

class ProfileViewModel: ObservableObject, @unchecked Sendable {
    @Published var user: User?
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func loadUserProfile() {
        isLoading = true
        error = nil
        
        // In a real app, we would use Combine cancellables properly
        Task {
            do {
                let user = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchCurrentUserProfile()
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
                    self?.user = user
                    self?.loadListeningHistory(userID: user.id)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    private func loadListeningHistory(userID: String) {
        Task {
            do {
                let history = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserListeningHistory(userID: userID)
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
                    self?.listeningHistory = history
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
    
    func signOut() {
        Task {
            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    supabaseService.signOut()
                        .sink(receiveCompletion: { completion in
                            if case .failure(let error) = completion {
                                continuation.resume(throwing: error)
                            } else {
                                continuation.resume(returning: ())
                            }
                        }, receiveValue: { _ in })
                        .store(in: &self.cancellables)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                }
            }
        }
    }
}

struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showingSettingsSheet = false
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background with subtle gradient
                LinearGradient(
                    gradient: Gradient(colors: [Color(hex: "F8F8F8"), Color(hex: "F4F4F8")]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                if viewModel.isLoading {
                    VStack {
                        ProgressView()
                            .padding()
                        Text("Loading profile...")
                            .foregroundColor(.secondary)
                    }
                } else if let error = viewModel.error {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 40))
                            .foregroundColor(.orange)
                        
                        Text("Unable to load profile")
                            .font(.headline)
                        
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        Button("Retry") {
                            viewModel.loadUserProfile()
                        }
                        .padding(.horizontal, 30)
                        .padding(.vertical, 12)
                        .background(Color.purple)
                        .foregroundColor(.white)
                        .cornerRadius(25)
                    }
                    .padding()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 24) {
                            // Minimal Profile Header
                            minimalProfileHeader
                                .padding(.top, 20)
                            
                            // Recent Listens Section
                            if !viewModel.listeningHistory.isEmpty {
                                recentListeningSection
                            }
                            
                            Spacer(minLength: 40)
                            
                            // Sign Out Button
                            Button(action: {
                                authViewModel.signOut()
                            }) {
                                HStack {
                                    Spacer()
                                    Text("Sign Out")
                                        .fontWeight(.medium)
                                    Spacer()
                                }
                                .padding()
                                .background(
                                    Capsule()
                                        .fill(Color.black.opacity(0.03))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(Color.black.opacity(0.1), lineWidth: 1)
                                )
                            }
                            .foregroundColor(.red)
                            .padding(.horizontal, 40)
                            .padding(.bottom, 30)
                        }
                        .padding(.horizontal)
                    }
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showingSettingsSheet = true
                    }) {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundColor(.primary)
                    }
                }
            }
            .sheet(isPresented: $showingSettingsSheet) {
                settingsView
            }
        }
        .onAppear {
            viewModel.loadUserProfile()
        }
    }
    
    // Minimal, futuristic profile header
    private var minimalProfileHeader: some View {
        VStack(spacing: 24) {
            // Profile image with glassy effect
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.8))
                    .frame(width: 120, height: 120)
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 5)
                
                if let user = viewModel.user, let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .frame(width: 110, height: 110)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill")
                        .resizable()
                        .scaledToFit()
                        .padding(30)
                        .foregroundColor(.gray)
                        .frame(width: 110, height: 110)
                }
            }
            
            // User info
            if let user = viewModel.user {
                VStack(spacing: 8) {
                    Text(user.displayName ?? user.username)
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                    
                    Text("@\(user.username)")
                        .font(.system(size: 16, design: .rounded))
                        .foregroundColor(.secondary)
                    
                    if let bio = user.bio {
                        Text(bio)
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                            .padding(.horizontal, 20)
                    }
                }
            }
            
            // Simple stats row with minimal design
            HStack(spacing: 40) {
                VStack {
                    Text("\(viewModel.listeningHistory.count)")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Listens")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
                
                Divider()
                    .frame(height: 30)
                
                VStack {
                    Text("27")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Friends")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white.opacity(0.7))
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
            )
        }
    }
    
    // Recent listening section with a clean, modern design
    private var recentListeningSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Recently Listened")
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .padding(.leading, 8)
            
            VStack(spacing: 16) {
                ForEach(viewModel.listeningHistory.prefix(5)) { entry in
                    if let song = entry.song {
                        HStack(spacing: 16) {
                            // Album art
                            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray.opacity(0.2)
                            }
                            .frame(width: 60, height: 60)
                            .cornerRadius(12)
                            .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                            
                            // Song details
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.title)
                                    .font(.system(size: 16, weight: .medium))
                                    .lineLimit(1)
                                
                                Text(song.artist)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                
                                Text(formatTimeAgo(entry.timestamp))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            // Play button
                            Button(action: {
                                // Play song action
                            }) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.purple)
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.7))
                                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
                        )
                    }
                }
            }
        }
    }
    
    // Settings view
    private var settingsView: some View {
        NavigationView {
            List {
                Section(header: Text("Account")) {
                    Button(action: {
                        // Edit profile action
                    }) {
                        Label("Edit Profile", systemImage: "person.crop.circle")
                    }
                    
                    Button(action: {
                        // Notifications settings
                    }) {
                        Label("Notifications", systemImage: "bell")
                    }
                    
                    Button(action: {
                        // Privacy settings
                    }) {
                        Label("Privacy", systemImage: "lock")
                    }
                }
                
                Section(header: Text("Support")) {
                    Button(action: {
                        // Help center
                    }) {
                        Label("Help Center", systemImage: "questionmark.circle")
                    }
                    
                    Button(action: {
                        // About
                    }) {
                        Label("About", systemImage: "info.circle")
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        showingSettingsSheet = false
                    }
                }
            }
        }
    }
    
    // Helper function for formatting dates
    private func formatTimeAgo(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// Simple Friend Profile View for compatibility with HomeView
class FriendProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var listeningHistory: [ListeningHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?
    
    private let supabaseService = SupabaseService.shared
    private var cancellables = Set<AnyCancellable>()
    
    func loadUserProfile(userID: String) {
        isLoading = true
        error = nil
        
        Task {
            do {
                let user = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserProfile(userID: userID)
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
                    self?.user = user
                    self?.loadListeningHistory(userID: user.id)
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = error.localizedDescription
                    self?.isLoading = false
                }
            }
        }
    }
    
    private func loadListeningHistory(userID: String) {
        Task {
            do {
                let history = try await withCheckedThrowingContinuation { continuation in
                    supabaseService.fetchUserListeningHistory(userID: userID)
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
                    self?.listeningHistory = history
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

// Simple Friend Profile View that mimics our new minimal design
struct FriendProfileView: View {
    let userID: String
    @StateObject private var viewModel = FriendProfileViewModel()
    @Environment(\.presentationMode) var presentationMode
    @State private var showingMessageView = false
    
    var body: some View {
        ZStack {
            // Background with subtle gradient
            LinearGradient(
                gradient: Gradient(colors: [Color(hex: "F8F8F8"), Color(hex: "F4F4F8")]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            if viewModel.isLoading {
                VStack {
                    ProgressView()
                        .padding()
                    Text("Loading profile...")
                        .foregroundColor(.secondary)
                }
            } else if let error = viewModel.error {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    
                    Text("Unable to load profile")
                        .font(.headline)
                    
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Retry") {
                        viewModel.loadUserProfile(userID: userID)
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 12)
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .cornerRadius(25)
                }
                .padding()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        // User profile header
                        friendProfileHeader
                            .padding(.top, 20)
                        
                        // Recent listens section
                        if !viewModel.listeningHistory.isEmpty {
                            friendRecentListeningSection
                        }
                        
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal)
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {
                    // Show options
                }) {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.primary)
                }
            }
        }
        .sheet(isPresented: $showingMessageView) {
            if let user = viewModel.user {
                DirectMessageView(otherUser: user)
            }
        }
        .onAppear {
            viewModel.loadUserProfile(userID: userID)
        }
    }
    
    // Friend profile header with follow/message buttons
    private var friendProfileHeader: some View {
        VStack(spacing: 24) {
            // Profile image
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.8))
                    .frame(width: 120, height: 120)
                    .shadow(color: Color.black.opacity(0.1), radius: 15, x: 0, y: 5)
                
                if let user = viewModel.user, let avatarUrl = user.avatarUrl, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .frame(width: 110, height: 110)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill")
                        .resizable()
                        .scaledToFit()
                        .padding(30)
                        .foregroundColor(.gray)
                        .frame(width: 110, height: 110)
                }
            }
            
            // User info
            if let user = viewModel.user {
                VStack(spacing: 8) {
                    Text(user.displayName ?? user.username)
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                    
                    Text("@\(user.username)")
                        .font(.system(size: 16, design: .rounded))
                        .foregroundColor(.secondary)
                    
                    if let bio = user.bio {
                        Text(bio)
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                            .padding(.horizontal, 20)
                    }
                }
            }
            
            // Action buttons
            HStack(spacing: 12) {
                Button(action: {
                    showingMessageView = true
                }) {
                    HStack {
                        Image(systemName: "message.fill")
                        Text("Message")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(Color.purple)
                    )
                    .foregroundColor(.white)
                }
                
                Button(action: {
                    // Add friend action
                }) {
                    HStack {
                        Image(systemName: "person.badge.plus")
                        Text("Follow")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .stroke(Color.purple, lineWidth: 1.5)
                    )
                    .foregroundColor(.purple)
                }
            }
            .padding(.horizontal, 16)
            
            // Simple stats row with minimal design
            HStack(spacing: 40) {
                VStack {
                    Text("\(viewModel.listeningHistory.count)")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Listens")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
                
                Divider()
                    .frame(height: 30)
                
                VStack {
                    Text("27")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text("Friends")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.white.opacity(0.7))
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
            )
        }
    }
    
    // Recent listening section with a clean, modern design
    private var friendRecentListeningSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Recently Listened")
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .padding(.leading, 8)
            
            VStack(spacing: 16) {
                ForEach(viewModel.listeningHistory.prefix(5)) { entry in
                    if let song = entry.song {
                        HStack(spacing: 16) {
                            // Album art
                            AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.gray.opacity(0.2)
                            }
                            .frame(width: 60, height: 60)
                            .cornerRadius(12)
                            .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                            
                            // Song details
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.title)
                                    .font(.system(size: 16, weight: .medium))
                                    .lineLimit(1)
                                
                                Text(song.artist)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                
                                Text(formatTimeAgo(entry.timestamp))
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            // Play button
                            Button(action: {
                                // Play song action
                            }) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.purple)
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.7))
                                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
                        )
                    }
                }
            }
        }
    }
    
    // Helper function for formatting dates
    private func formatTimeAgo(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview {
    ProfileView()
        .environmentObject(AuthViewModel())
} 