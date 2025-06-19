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
        guard let path = Bundle.main.path(forResource: "Info", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: path) else {
            fatalError("Could not load Info.plist")
        }
        
        // Load Supabase configuration
        supabaseUrl = plist["SUPABASE_URL"] as? String ?? ""
        supabaseAnonKey = plist["SUPABASE_ANON_KEY"] as? String ?? ""
        
        // Load Spotify configuration
        spotifyClientId = plist["SPOTIFY_CLIENT_ID"] as? String ?? ""
        spotifyClientSecret = plist["SPOTIFY_CLIENT_SECRET"] as? String ?? ""
        spotifyRedirectUri = plist["SPOTIFY_REDIRECT_URI"] as? String ?? ""
        
        // Load Apple Music configuration
        appleTeamId = plist["APPLE_TEAM_ID"] as? String ?? ""
        appleMusicDeveloperToken = plist["APPLE_MUSIC_DEVELOPER_TOKEN"] as? String ?? ""
        
        // Validate required configuration
        guard !supabaseUrl.isEmpty && !supabaseAnonKey.isEmpty else {
            fatalError("Supabase configuration is missing")
        }
    }
} 