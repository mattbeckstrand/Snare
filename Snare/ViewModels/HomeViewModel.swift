import SwiftUI
import Combine

#if canImport(UIKit)
import UIKit
#endif

@MainActor
class HomeViewModel: ObservableObject, @unchecked Sendable {
    @Published var recentlyPlayed: [Song] = []
    @Published var followingActivity: [ListeningHistory] = []
    @Published var isLoading = false
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var appleMusicAuthStatus: AppleMusicAuthStatus = .notDetermined
    @Published var isSyncing = false
    @Published var currentUserID: UUID?
    
    private let supabaseService = SupabaseService.shared
    private let appleMusicService = AppleMusicService.shared
    private let listeningHistoryService = ListeningHistoryService.shared
    private let authService = AuthService.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        self.currentUserID = authService.session?.user.id
        
        Task {
            await loadAllData()
        }
    }
    
    func loadAllData() async {
        self.isLoading = true
        self.error = nil
        
        async let recentlyPlayedTask = fetchRecentlyPlayed()
        async let followingActivityTask = fetchFollowingActivity()
        
        await recentlyPlayedTask
        await followingActivityTask
        
        self.isLoading = false
    }
    
    private func fetchRecentlyPlayed() async {
        do {
            guard let currentUserID = self.currentUserID else {
                // Can't fetch history if we don't know who the user is
                await MainActor.run { self.recentlyPlayed = [] }
                return
            }
            let history = try await supabaseService.fetchListeningHistory(userId: currentUserID)
            await MainActor.run {
                self.recentlyPlayed = history.compactMap { $0.song }.removingDuplicates()
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to load your listening history."
            }
        }
    }
    
    private func fetchFollowingActivity() async {
        do {
            let activity = try await supabaseService.fetchFollowingListeningActivity()
            await MainActor.run {
                self.followingActivity = activity
            }
        } catch {
            // It's okay if this fails, we can just show an empty list.
            await MainActor.run {
                self.followingActivity = []
            }
        }
    }
    
    func checkAppleMusicAuthStatus() async {
        appleMusicAuthStatus = await appleMusicService.authService.getCurrentAuthStatus()
    }
    
    func fetchRecentlyPlayedAppleMusic() async {
        isLoading = true
        error = nil
        do {
            let songs = try await appleMusicService.getRecentlyPlayed(limit: 20)
            await MainActor.run {
                self.recentlyPlayed = songs
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to fetch recently played music from Apple Music. \(error.localizedDescription)"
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
            group.addTask { await self.fetchFollowingActivity() }
            group.addTask { await self.fetchRecentlyPlayed() }
        }
        isSyncing = false
    }
}

fileprivate extension Array where Element == Song {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
} 
