import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var friendsActivity: [ListeningHistory] = []
    @Published var recentlyPlayed: [Song] = []
    @Published var isLoading = false
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    @Published var currentUserID: UUID?
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        Task {
            await checkAppleMusicAuthStatus()
            await loadCurrentUser()
            await refreshAll()
        }
    }
    
    func loadCurrentUser() async {
        do {
            let userId = try await ProfileService.shared.getCurrentUserId()
            await MainActor.run {
                self.currentUserID = userId
            }
        } catch {
            await MainActor.run {
                self.currentUserID = nil
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
    }
    
    func fetchRecentlyPlayed() async {
        isLoading = true
        error = nil
        
        // First, sync Apple Music history to get the latest plays
        if appleMusicAuthStatus == .authorized {
            await listeningHistoryService.syncAppleMusicHistory()
        }
        
        do {
            let songs = try await listeningHistoryService.getRecentHistory(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music. \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    func fetchFriendsActivity() async {
        isLoading = true
        error = nil
        do {
            let activities = try await listeningHistoryService.fetchCombinedActivityFeed()
            await MainActor.run {
                self.friendsActivity = activities
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                self.isLoading = false
            }
        }
    }
    

    
    func requestAppleMusicAuth() async {
        appleMusicAuthStatus = .authorizing
        let status = await appleMusicService.authService.requestAuthorization()
        if status == .authorized {
            appleMusicAuthStatus = .authorized
        } else {
            self.error = "Apple Music authorization was not granted."
            appleMusicAuthStatus = .notAuthorized
        }
    }
    

    
    func refreshAll() async {
        isSyncing = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchFriendsActivity() }
            group.addTask { await self.fetchRecentlyPlayed() }
        }
        isSyncing = false
    }
} 