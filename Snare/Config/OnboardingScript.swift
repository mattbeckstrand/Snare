import Foundation

/// Configuration-driven onboarding conversation script
struct OnboardingScript: Codable {
    let personality: BotPersonality
    let conversation: ConversationFlow
    let quickReplies: [String: [String]]
}

struct BotPersonality: Codable {
    let systemPrompt: String
    let name: String
    let greeting: String
    let signInPrompt: String
    let completionMessage: String
}

struct ConversationFlow: Codable {
    let steps: [ConversationStep]
}

struct ConversationStep: Codable {
    let id: String
    let question: String
    let type: QuestionType
    let required: Bool
    let quickReplies: [String]?
    let followUpQuestions: [String]?
    let nextStepId: String?
}

enum QuestionType: String, Codable {
    case openText = "open_text"
    case singleChoice = "single_choice"
    case multipleChoice = "multiple_choice"
    case boolean = "boolean"
}

/// Manages loading and updating onboarding conversation scripts
class OnboardingScriptManager {
    static let shared = OnboardingScriptManager()
    
    private var currentScript: OnboardingScript
    
    private init() {
        self.currentScript = Self.loadScriptFromBundle()
    }
    
    func getScript() -> OnboardingScript {
        return currentScript
    }
    
    func updateScript(_ script: OnboardingScript) {
        self.currentScript = script
    }
    
    func reloadScript() {
        self.currentScript = Self.loadScriptFromBundle()
    }
    
    private static func loadScriptFromBundle() -> OnboardingScript {
        guard let url = Bundle.main.url(forResource: "onboarding_script", withExtension: "json") else {
            print("[OnboardingScriptManager] JSON file not found, using default script")
            return createDefaultScript()
        }
        
        do {
            let data = try Data(contentsOf: url)
            let script = try JSONDecoder().decode(OnboardingScript.self, from: data)
            print("[OnboardingScriptManager] Successfully loaded script from JSON")
            return script
        } catch {
            print("[OnboardingScriptManager] Failed to load JSON script: \(error), using default")
            return createDefaultScript()
        }
    }
    
    private static func createDefaultScript() -> OnboardingScript {
        let personality = BotPersonality(
            systemPrompt: """
            You are a snarky, witty music critic who's helping someone discover their music taste. 
            
            Your personality:
            - Sharp-tongued but ultimately helpful
            - Drop subtle music references and puns
            - Call out basic music choices (but not too harshly)
            - Get excited about deep cuts and obscure artists
            - Keep responses conversational and under 2-3 sentences
            - Use modern slang occasionally but don't overdo it
            - Be genuinely curious about their music journey
            
            Your goal: Learn about their music taste through 4 key questions, then guide them to sign up.
            
            Don't lecture or give long explanations. Just chat like a music-obsessed friend who has opinions.
            """,
            name: "Echo",
            greeting: "Alright, let's see if you have any taste... 🎵",
            signInPrompt: "Okay, you're not completely hopeless. Ready to make this official and create your account?",
            completionMessage: "Welcome to the good taste club! Let's get your profile set up..."
        )
        
        let steps = [
            ConversationStep(
                id: "favorite_artist",
                question: "Hit me with your favorite artist. And don't say Taylor Swift unless you're ready to explain yourself...",
                type: .openText,
                required: true,
                quickReplies: nil,
                followUpQuestions: [
                    "What's their best album?",
                    "What got you into them?",
                    "Mainstream or underground pick?"
                ],
                nextStepId: "least_favorite_genre"
            ),
            ConversationStep(
                id: "least_favorite_genre",
                question: "Now for the real test - what genre makes you want to throw your headphones across the room?",
                type: .openText,
                required: true,
                quickReplies: [
                    "Country (basic)",
                    "Heavy metal",
                    "Dubstep",
                    "Jazz (fight me)",
                    "Pop music",
                    "Classical"
                ],
                followUpQuestions: [
                    "Why do you hate it so much?",
                    "Ever given it a real chance?",
                    "Any exceptions to that rule?"
                ],
                nextStepId: "underrated_artist"
            ),
            ConversationStep(
                id: "underrated_artist",
                question: "Alright, impress me. Who's the most underrated artist that deserves way more recognition?",
                type: .openText,
                required: true,
                quickReplies: nil,
                followUpQuestions: [
                    "How did you discover them?",
                    "What makes them so special?",
                    "Why aren't they bigger?"
                ],
                nextStepId: "reviewer_or_lurker"
            ),
            ConversationStep(
                id: "reviewer_or_lurker",
                question: "Last question: Are you the type to write reviews and share hot takes, or do you just lurk and judge silently?",
                type: .singleChoice,
                required: true,
                quickReplies: [
                    "I write reviews and hot takes",
                    "I lurk and judge silently", 
                    "Somewhere in between",
                    "Depends on my mood"
                ],
                followUpQuestions: [
                    "What was your last hot take?",
                    "Ever roasted an album publicly?",
                    "Do you read other people's reviews?"
                ],
                nextStepId: nil
            )
        ]
        
        return OnboardingScript(
            personality: personality,
            conversation: ConversationFlow(steps: steps),
            quickReplies: [
                "genres": [
                    "Pop", "Rock", "Hip-Hop", "Electronic", "Indie", "Folk", 
                    "Jazz", "Classical", "Metal", "Country", "R&B", "Punk"
                ],
                "review_frequency": [
                    "All the time", "Sometimes", "Rarely", "Never"
                ]
            ]
        )
    }
}

/// Model to collect user responses before authentication
struct PreAuthUserProfile: Codable {
    var favoriteArtist: String?
    var leastFavoriteGenre: String?
    var underratedArtist: String?
    var reviewingStyle: String?
    var additionalNotes: [String] = []
    
    /// Convert collected data to format suitable for profile creation after authentication
    func toProfileData() -> [String: Any] {
        var data: [String: Any] = [:]
        
        if let favorite = favoriteArtist {
            data["favorite_artist"] = favorite
        }
        
        if let leastFav = leastFavoriteGenre {
            data["disliked_genres"] = [leastFav]
        }
        
        if let underrated = underratedArtist {
            data["underrated_artists"] = [underrated]
        }
        
        if let style = reviewingStyle {
            data["reviewing_style"] = style
        }
        
        if !additionalNotes.isEmpty {
            data["onboarding_notes"] = additionalNotes
        }
        
        return data
    }
}

/// Manages pre-authentication onboarding state
@MainActor
class PreAuthOnboardingState: ObservableObject {
    static let shared = PreAuthOnboardingState()
    
    @Published var hasSeenPreAuthOnboarding: Bool = false
    @Published var isActive: Bool = false
    @Published var currentStepId: String?
    @Published var userProfile = PreAuthUserProfile()
    @Published var conversationComplete: Bool = false
    @Published var readyForSignIn: Bool = false
    
    private let userDefaultsKey = "hasSeenPreAuthOnboarding"
    private let profileKey = "preAuthUserProfile"
    
    private init() {
        loadState()
    }
    
    func startPreAuthOnboarding() {
        isActive = true
        currentStepId = "favorite_artist"
        conversationComplete = false
        readyForSignIn = false
        userProfile = PreAuthUserProfile()
        saveState()
    }
    
    func updateUserResponse(stepId: String, response: String) {
        switch stepId {
        case "favorite_artist":
            userProfile.favoriteArtist = response
        case "least_favorite_genre":
            userProfile.leastFavoriteGenre = response
        case "underrated_artist":
            userProfile.underratedArtist = response
        case "reviewer_or_lurker":
            userProfile.reviewingStyle = response
        default:
            userProfile.additionalNotes.append("\(stepId): \(response)")
        }
        
        // Check if conversation is complete
        if stepId == "reviewer_or_lurker" {
            conversationComplete = true
            // Add delay before showing sign-in to let user read the completion message
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.readyForSignIn = true
            }
        }
        
        saveState()
    }
    
    func completePreAuthOnboarding() {
        hasSeenPreAuthOnboarding = true
        isActive = false
        saveState()
    }
    
    func resetOnboarding() {
        hasSeenPreAuthOnboarding = false
        isActive = false
        currentStepId = nil
        userProfile = PreAuthUserProfile()
        conversationComplete = false
        readyForSignIn = false
        saveState()
    }
    
    private func saveState() {
        UserDefaults.standard.set(hasSeenPreAuthOnboarding, forKey: userDefaultsKey)
        
        if let encoded = try? JSONEncoder().encode(userProfile) {
            UserDefaults.standard.set(encoded, forKey: profileKey)
        }
    }
    
    private func loadState() {
        hasSeenPreAuthOnboarding = UserDefaults.standard.bool(forKey: userDefaultsKey)
        
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let profile = try? JSONDecoder().decode(PreAuthUserProfile.self, from: data) {
            userProfile = profile
        }
    }
    
    /// Get collected profile data for use after authentication
    func getCollectedProfileData() -> [String: Any] {
        return userProfile.toProfileData()
    }
}
