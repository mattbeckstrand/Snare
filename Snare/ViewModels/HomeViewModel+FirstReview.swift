import Foundation
import Supabase

extension HomeViewModel {
    /// Call when user explicitly dismisses the first-review prompt.
    func advanceTutorial() {
        let oldPhase = tutorialPhase
        switch tutorialPhase {
        case .feedIntro:
            tutorialPhase = .carouselIntro
        case .carouselIntro:
            tutorialPhase = .plusIntro
        case .plusIntro:
            tutorialPhase = .songIntro
        default:
            break
        }
        print("🎯 [HomeViewModel] advanceTutorial: \(oldPhase) -> \(tutorialPhase)")
        print("  - showFirstReviewPrompt: \(showFirstReviewPrompt)")
    }
    
    func dismissFirstReviewPrompt() {
        print("🎯 [HomeViewModel] dismissFirstReviewPrompt called")
        print("  - OLD showFirstReviewPrompt: \(showFirstReviewPrompt)")
        print("  - OLD tutorialPhase: \(tutorialPhase)")
        
        self.showFirstReviewPrompt = false
        self.tutorialPhase = .none
        
        print("  - NEW showFirstReviewPrompt: \(showFirstReviewPrompt)")
        print("  - NEW tutorialPhase: \(tutorialPhase)")
        
        if let uid = AuthService.shared.session?.user.id {
            UserDefaults.standard.set(true, forKey: "first_review_completed_\(uid.uuidString)")
            print("  - Set first_review_completed = true for user \(uid)")
            // Persist to DB silently (ignore errors)
            Task.detached(priority: .background) {
                try? await SupabaseService.shared.client
                    .from("profiles")
                    .update(["first_review_completed": true])
                    .eq("id", value: uid.uuidString)
                    .execute()
            }
        }
    }
}