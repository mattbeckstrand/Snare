import Foundation

class AppConfig: ObservableObject {
    static let shared = AppConfig()
    
    // Supabase configuration
    let supabaseUrl: String
    let supabaseAnonKey: String
    
    // Spotify configuration
    let spotifyClientId: String
    let spotifyClientSecret: String
    let spotifyRedirectUri: String
    
    // Apple Music configuration
    let appleTeamId: String
    let appleMusicKeyId: String
    
    private init() {
        // Load configuration from Info.plist
        guard let infoPlist = Bundle.main.infoDictionary else {
            fatalError("Info.plist not found")
        }
        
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
        guard let appleTeamId = infoPlist["APPLE_TEAM_ID"] as? String,
              let appleMusicKeyId = infoPlist["APPLE_MUSIC_KEY_ID"] as? String else {
            fatalError("Apple Music configuration missing in Info.plist")
        }
        self.appleTeamId = appleTeamId
        self.appleMusicKeyId = appleMusicKeyId
    }
} 