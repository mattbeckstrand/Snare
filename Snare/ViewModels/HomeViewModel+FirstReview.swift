import Foundation
import Supabase

extension HomeViewModel {
    /// Call when user explicitly dismisses the first-review prompt.
    func advanceTutorial() {
        let oldPhase = tutorialPhase
        print("🟢 HomeViewModel: advanceTutorial called - current phase: \(oldPhase)")
        switch tutorialPhase {
        case .feedIntro:
            tutorialPhase = .carouselIntro
            print("🟢 HomeViewModel: Advanced from feedIntro to carouselIntro")
        case .carouselIntro:
            tutorialPhase = .plusIntro
            print("🟢 HomeViewModel: Advanced from carouselIntro to plusIntro")
        case .plusIntro:
            tutorialPhase = .songIntro
            print("🟢 HomeViewModel: Advanced from plusIntro to songIntro")
        case .songIntro:
            // Final phase - dismiss the tutorial completely
            print("🟢 HomeViewModel: Final tutorial phase reached - calling dismissFirstReviewPrompt")
            dismissFirstReviewPrompt()
        default:
            print("🟢 HomeViewModel: advanceTutorial called with phase \(oldPhase) - no action taken")
            break
        }
    }
    
    func dismissFirstReviewPrompt() {
        print("🟢 HomeViewModel: dismissFirstReviewPrompt called - manually dismissing tutorial")
        self.showFirstReviewPrompt = false
        self.tutorialPhase = .none
        
        // Invalidate profile cache to ensure fresh tutorial state is fetched
        ProfileService.shared.invalidateCurrentUserProfileCache()
        SharedDataManager.shared.invalidateProfileCache()
        
        // Force cache refresh to remove tutorial content immediately
        Task {
            await HomeViewCacheManager.shared.forceRefreshAllData()
        }
        
        if let uid = AuthService.shared.session?.user.id {
            print("🟢 HomeViewModel: Setting UserDefaults first_review_completed_\(uid.uuidString) = true (manual dismiss)")
            UserDefaults.standard.set(true, forKey: "first_review_completed_\(uid.uuidString)")
            // Persist to DB silently (ignore errors)
            Task.detached(priority: .background) {
                print("🟢 HomeViewModel: Starting background database update for manual tutorial dismiss")
                do {
                    try await SupabaseService.shared.client
                        .from("profiles")
                        .update(["first_review_completed": true])
                        .eq("id", value: uid.uuidString)
                        .execute()
                    print("🟢 HomeViewModel: Successfully updated database first_review_completed = true (manual dismiss)")
                    // Clear any previous database failure flag since this update succeeded
                    UserDefaults.standard.removeObject(forKey: "db_update_failed_\(uid.uuidString)")
                } catch {
                    print("🔴 HomeViewModel: Failed to update database for manual dismiss: \(error)")
                    // Mark that database update failed so we don't override UserDefaults later
                    UserDefaults.standard.set(true, forKey: "db_update_failed_\(uid.uuidString)")
                }
            }
        }
    }
}