import Foundation
import SwiftUI

final class AppConfig: ObservableObject {
    static let shared = AppConfig()
    
    let supabaseUrl: String
    let supabaseAnonKey: String
    
    // Spotify configuration
    let spotifyClientId: String
    let spotifyClientSecret: String
    let spotifyRedirectUri: String
    
    // Apple Music configuration
    let appleTeamId: String
    let appleMusicDeveloperToken: String
    
    private init() {
        // Load configuration from Info.plist
        guard let infoPlist = Bundle.main.infoDictionary else {
            fatalError("Info.plist not found")
        }
        
        print("Loading Apple Music configuration from Info.plist")
        
        // Supabase
        guard let supabaseUrl = infoPlist["SUPABASE_URL"] as? String,
              let supabaseAnonKey = infoPlist["SUPABASE_ANON_KEY"] as? String else {
            fatalError("Supabase configuration missing in Info.plist")
        }
        self.supabaseUrl = supabaseUrl
        self.supabaseAnonKey = supabaseAnonKey
        
        // Spotify
        guard let spotifyClientId = infoPlist["SPOTIFY_CLIENT_ID"] as? String,
              let spotifyClientSecret = infoPlist["SPOTIFY_CLIENT_SECRET"] as? String,
              let spotifyRedirectUri = infoPlist["SPOTIFY_REDIRECT_URI"] as? String else {
            fatalError("Spotify configuration missing in Info.plist")
        }
        self.spotifyClientId = spotifyClientId
        self.spotifyClientSecret = spotifyClientSecret
        self.spotifyRedirectUri = spotifyRedirectUri
        
        // Apple Music
        guard let appleTeamId = infoPlist["APPLE_TEAM_ID"] as? String else {
            fatalError("Apple Music configuration missing in Info.plist")
        }
        self.appleTeamId = appleTeamId
        print("Apple Team ID loaded: \(appleTeamId)")
        
        guard let appleMusicDeveloperToken = infoPlist["APPLE_MUSIC_DEVELOPER_TOKEN"] as? String else {
            fatalError("Apple Music developer token missing in Info.plist")
        }
        self.appleMusicDeveloperToken = appleMusicDeveloperToken
        print("Apple Music Developer Token loaded: \(appleMusicDeveloperToken.prefix(20))...")
    }
} 