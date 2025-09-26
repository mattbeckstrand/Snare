import Foundation

@MainActor
class OnboardingTools: ObservableObject {
    static let shared = OnboardingTools()
    
    private let profileService = ProfileService.shared
    private let platformConnectionService = PlatformConnectionService.shared
    private let reviewService = UnifiedReviewService.shared
    private let authService = AuthService.shared
    
    private init() {}
    
    // MARK: - Tool Definitions
    
    static let availableTools: [AITool] = [
        AITool(function: AIFunction(
            name: "updateDisplayName",
            description: "Update the user's display name",
            parameters: AIParameters(
                properties: [
                    "displayName": AIProperty(type: "string", description: "The user's preferred display name")
                ],
                required: ["displayName"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "skipMusicConnection",
            description: "Skip connecting a music account for now and continue onboarding",
            parameters: AIParameters(
                properties: [:],
                required: []
            )
        )),
        
        AITool(function: AIFunction(
            name: "updateBio",
            description: "Update the user's bio/about section",
            parameters: AIParameters(
                properties: [
                    "bio": AIProperty(type: "string", description: "The user's bio text")
                ],
                required: ["bio"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "updateWebsiteLink",
            description: "Update the user's website link",
            parameters: AIParameters(
                properties: [
                    "link": AIProperty(type: "string", description: "The user's website URL")
                ],
                required: ["link"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "uploadProfilePicture",
            description: "Guide user to upload a profile picture",
            parameters: AIParameters(
                properties: [
                    "instruction": AIProperty(type: "string", description: "Instruction to user about uploading profile picture")
                ],
                required: ["instruction"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "connectMusicAccount",
            description: "Guide user to connect their music streaming account",
            parameters: AIParameters(
                properties: [
                    "platform": AIProperty(type: "string", description: "Music platform to connect", enumValues: ["apple_music", "spotify"])
                ],
                required: ["platform"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "createFirstReview",
            description: "Help user create their first music review",
            parameters: AIParameters(
                properties: [
                    "itemType": AIProperty(type: "string", description: "Type of item to review", enumValues: ["song", "album", "artist"]),
                    "itemName": AIProperty(type: "string", description: "Name of the song, album, or artist"),
                    "artistName": AIProperty(type: "string", description: "Artist name (for songs and albums)"),
                    "reviewText": AIProperty(type: "string", description: "The review text content"),
                    "rating": AIProperty(type: "number", description: "Rating from 0.5 to 5.0 in 0.5 increments")
                ],
                required: ["itemType", "itemName", "reviewText", "rating"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "setMusicTaste",
            description: "Set user's music taste preferences for personalized recommendations",
            parameters: AIParameters(
                properties: [
                    "favoriteGenres": AIProperty(type: "string", description: "Comma-separated list of favorite genres"),
                    "favoriteArtists": AIProperty(type: "string", description: "Comma-separated list of favorite artists"),
                    "description": AIProperty(type: "string", description: "Brief description of their music taste")
                ],
                required: ["description"]
            )
        )),
        
        AITool(function: AIFunction(
            name: "completeOnboarding",
            description: "Mark onboarding as complete and navigate to main app",
            parameters: AIParameters(
                properties: [:],
                required: []
            )
        ))
    ]
    
    // MARK: - Tool Execution
    
    func executeTool(name: String, arguments: [String: Any]) async throws -> String {
        print("[OnboardingTools] Executing tool: \(name) with arguments: \(arguments)")
        
        do {
            let result: String
            switch name {
            case "updateDisplayName":
                result = try await updateDisplayName(arguments: arguments)
            case "updateBio":
                result = try await updateBio(arguments: arguments)
            case "updateWebsiteLink":
                result = try await updateWebsiteLink(arguments: arguments)
            case "uploadProfilePicture":
                result = try await uploadProfilePicture(arguments: arguments)
            case "connectMusicAccount":
                result = try await connectMusicAccount(arguments: arguments)
            case "createFirstReview":
                result = try await createFirstReview(arguments: arguments)
            case "setMusicTaste":
                result = try await setMusicTaste(arguments: arguments)
            case "completeOnboarding":
                result = try await completeOnboarding()
            case "skipMusicConnection":
                result = try await skipMusicConnection()
            default:
                throw OnboardingToolError.unknownTool(name)
            }
            
            print("[OnboardingTools] Tool \(name) completed successfully: \(result)")
            return result
            
        } catch let error as OnboardingToolError {
            print("[OnboardingTools] Tool \(name) failed with OnboardingToolError: \(error)")
            throw error
        } catch {
            print("[OnboardingTools] Tool \(name) failed with unexpected error: \(error)")
            throw OnboardingToolError.executionFailed("Unexpected error: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Tool Implementations
    
    private func updateDisplayName(arguments: [String: Any]) async throws -> String {
        guard let displayName = arguments["displayName"] as? String, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnboardingToolError.missingArgument("displayName")
        }
        
        let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        print("[OnboardingTools] Updating display name to: '\(trimmedDisplayName)'")
        
        do {
            let currentUser = try await profileService.fetchCurrentUserProfileAsync()
            
            var updatedProfile = currentUser
            updatedProfile.display_name = trimmedDisplayName
            
            _ = try await profileService.updateProfile(updatedProfile)
            
            return "✅ Display name updated to '\(trimmedDisplayName)'"
        } catch {
            print("[OnboardingTools] Failed to update display name: \(error)")
            throw OnboardingToolError.executionFailed("Failed to update display name: \(error.localizedDescription)")
        }
    }
    
    private func updateBio(arguments: [String: Any]) async throws -> String {
        guard let bio = arguments["bio"] as? String, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnboardingToolError.missingArgument("bio")
        }
        
        let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        print("[OnboardingTools] Updating bio to: '\(trimmedBio)'")
        
        do {
            let currentUser = try await profileService.fetchCurrentUserProfileAsync()
            
            var updatedProfile = currentUser
            updatedProfile.bio = trimmedBio
            
            _ = try await profileService.updateProfile(updatedProfile)
            
            return "✅ Bio updated successfully"
        } catch {
            print("[OnboardingTools] Failed to update bio: \(error)")
            throw OnboardingToolError.executionFailed("Failed to update bio: \(error.localizedDescription)")
        }
    }
    
    private func updateWebsiteLink(arguments: [String: Any]) async throws -> String {
        guard let link = arguments["link"] as? String, !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OnboardingToolError.missingArgument("link")
        }
        
        let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
        print("[OnboardingTools] Updating website link to: '\(trimmedLink)'")
        
        do {
            let currentUser = try await profileService.fetchCurrentUserProfileAsync()
            
            var updatedProfile = currentUser
            updatedProfile.website_links = [trimmedLink]
            
            _ = try await profileService.updateProfile(updatedProfile)
            
            return "✅ Website link added: \(trimmedLink)"
        } catch {
            print("[OnboardingTools] Failed to update website link: \(error)")
            throw OnboardingToolError.executionFailed("Failed to update website link: \(error.localizedDescription)")
        }
    }
    
    private func uploadProfilePicture(arguments: [String: Any]) async throws -> String {
        // For now, we'll provide instructions to the user about uploading a profile picture
        // TODO: Implement actual image upload functionality with camera/photo library picker
        
        let instruction = arguments["instruction"] as? String ?? "Upload a profile picture"
        print("[OnboardingTools] Providing profile picture upload instruction: '\(instruction)'")
        
        // In a full implementation, this would:
        // 1. Trigger a notification to show an image picker
        // 2. Handle the selected image upload to storage
        // 3. Update the user's avatar_url in their profile
        
        // For now, we'll post a notification that the UI can handle
        NotificationCenter.default.post(
            name: NSNotification.Name("ShowProfilePictureUpload"), 
            object: nil,
            userInfo: ["instruction": instruction]
        )
        
        return "📸 Great idea! Tap on your profile picture area above to upload a photo from your camera or photo library. A good profile pic helps people recognize you!"
    }
    
    private func connectMusicAccount(arguments: [String: Any]) async throws -> String {
        guard let platform = arguments["platform"] as? String else {
            throw OnboardingToolError.missingArgument("platform")
        }
        
        // Return instructions for the user to manually connect
        switch platform.lowercased() {
        case "apple_music":
            // Post notification to trigger Apple Music connection UI
            NotificationCenter.default.post(name: .connectAppleMusic, object: nil)
            return "🎵 Great choice! I'll open the Apple Music connection screen for you. This will allow us to sync your listening history and playlists."
        case "spotify":
            // Post notification to trigger Spotify connection UI
            NotificationCenter.default.post(name: .connectSpotify, object: nil)
            return "🎵 Perfect! I'll open the Spotify connection screen for you. This will let us access your listening history and playlists."
        default:
            throw OnboardingToolError.invalidArgument("platform", platform)
        }
    }
    
    private func createFirstReview(arguments: [String: Any]) async throws -> String {
        guard let itemType = arguments["itemType"] as? String,
              let itemName = arguments["itemName"] as? String,
              let reviewText = arguments["reviewText"] as? String,
              let rating = arguments["rating"] as? Double else {
            throw OnboardingToolError.missingArgument("itemType, itemName, reviewText, or rating")
        }
        
        // Create a basic item to review based on type
        switch itemType.lowercased() {
        case "song":
            let artistName = arguments["artistName"] as? String ?? "Unknown Artist"
            let song = Song(
                id: UUID(),
                title: itemName,
                artist: artistName,
                album: "",
                albumArtUrl: "",
                duration: 0,
                genre: nil,
                releaseDate: nil,
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: nil,
                externalUrls: nil,
                playedAt: nil,
                isrc: nil
            )
            
            try await reviewService.updateReview(for: song, review: reviewText, rating: rating)
            return "🎵 Awesome! Your first review for '\(itemName)' by \(artistName) has been posted with a \(String(format: "%.1f", rating))⭐ rating!"
            
        case "album":
            let artistName = arguments["artistName"] as? String ?? "Unknown Artist"
            let album = Album(
                id: UUID(),
                title: itemName,
                artist: artistName,
                artworkUrl: "",
                releaseDate: nil,
                totalTracks: nil,
                genres: nil,
                createdAt: Date(),
                appleMusicId: nil,
                spotifyId: nil,
                previewUrl: nil,
                externalUrls: nil
            )
            
            try await reviewService.updateReview(for: album, review: reviewText, rating: rating)
            return "💿 Fantastic! Your review of the album '\(itemName)' by \(artistName) is now live with a \(String(format: "%.1f", rating))⭐ rating!"
            
        case "artist":
            try await reviewService.updateReview(for: itemName, review: reviewText, rating: rating)
            return "👨‍🎤 Perfect! Your review of \(itemName) has been posted with a \(String(format: "%.1f", rating))⭐ rating!"
            
        default:
            throw OnboardingToolError.invalidArgument("itemType", itemType)
        }
    }
    
    private func setMusicTaste(arguments: [String: Any]) async throws -> String {
        guard let description = arguments["description"] as? String else {
            throw OnboardingToolError.missingArgument("description")
        }
        
        let favoriteGenres = arguments["favoriteGenres"] as? String
        let favoriteArtists = arguments["favoriteArtists"] as? String
        
        let currentUser = try await profileService.fetchCurrentUserProfileAsync()
        
        var updatedProfile = currentUser
        
        // Store the taste summary in bio if bio is empty (favoriteGenre/favoriteArtist are read-only)
        if updatedProfile.bio?.isEmpty != false {
            var tasteSummary = "Music taste: \(description)"
            if let genres = favoriteGenres?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces), !genres.isEmpty {
                tasteSummary += " | Favorite genre: \(genres)"
            }
            if let artists = favoriteArtists?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces), !artists.isEmpty {
                tasteSummary += " | Favorite artist: \(artists)"
            }
            updatedProfile.bio = tasteSummary
        }
        
        _ = try await profileService.updateProfile(updatedProfile)
        
        return "🎶 Perfect! I've saved your music taste preferences. This will help me give you better recommendations!"
    }
    
    private func skipMusicConnection() async throws -> String {
        // Mark a local flag so we can allow completion without connection
        UserDefaults.standard.set(true, forKey: "didSkipMusicConnection")
        OnboardingState.shared.completedSteps.insert(.musicConnection)
        print("[OnboardingTools] User chose to skip music connection")
        return "⏭️ No problem! You can connect Apple Music or Spotify later in Settings. Let's keep going."
    }
    
    private func completeOnboarding() async throws -> String {
        return try await completeOnboardingInternal(bypassGuards: false)
    }
    
    // Internal method that can bypass guards for manual skip
    func completeOnboardingForced() async throws -> String {
        return try await completeOnboardingInternal(bypassGuards: true)
    }
    
    private func completeOnboardingInternal(bypassGuards: Bool) async throws -> String {
        if !bypassGuards {
            // Guard: Ensure basic onboarding steps are completed before allowing finish
            let onboardingState = OnboardingState.shared
            var requiredSteps: Set<OnboardingState.OnboardingStep> = [.welcome, .profileSetup]
            // Only require musicConnection if not explicitly skipped
            let didSkip = UserDefaults.standard.bool(forKey: "didSkipMusicConnection")
            if !didSkip {
                requiredSteps.insert(.musicConnection)
            }
            let missingSteps = requiredSteps.subtracting(onboardingState.completedSteps)
            
            if !missingSteps.isEmpty {
                let missingStepNames = missingSteps.map { $0.rawValue }.joined(separator: ", ")
                print("[OnboardingTools] Cannot complete onboarding - missing required steps: \(missingStepNames)")
                throw OnboardingToolError.executionFailed("Please complete the required setup steps first: \(missingStepNames)")
            }
        }
        
        // Write to Supabase first as source of truth
        do {
            try await ProfileService.shared.markOnboardingCompleted()
            print("[OnboardingTools] Successfully marked onboarding completed in Supabase")
        } catch {
            print("[OnboardingTools] Failed to mark onboarding completed in Supabase: \(error)")
            throw OnboardingToolError.executionFailed("Could not save completion to server: \(error.localizedDescription)")
        }
        
        // Only update local cache after successful server write
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        print("[OnboardingTools] Updated local onboarding completion cache")
        NotificationCenter.default.post(name: .onboardingCompleted, object: nil)
        return "🎉 All set. Have fun!"
    }
}

// MARK: - Errors

enum OnboardingToolError: LocalizedError {
    case unknownTool(String)
    case missingArgument(String)
    case invalidArgument(String, String)
    case userNotFound
    case executionFailed(String)
    
    var errorDescription: String? {
        switch self {
        case .unknownTool(let name):
            return "Unknown tool: \(name)"
        case .missingArgument(let arg):
            return "Missing required argument: \(arg)"
        case .invalidArgument(let arg, let value):
            return "Invalid value '\(value)' for argument: \(arg)"
        case .userNotFound:
            return "Current user not found"
        case .executionFailed(let reason):
            return "Tool execution failed: \(reason)"
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let connectAppleMusic = Notification.Name("connectAppleMusic")
    static let connectSpotify = Notification.Name("connectSpotify")
    static let onboardingCompleted = Notification.Name("onboardingCompleted")
}
