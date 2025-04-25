import Foundation

/// Environment configuration for the app
enum Environment {
    /// Current environment (development, staging, production)
    static let current: EnvironmentType = {
        #if DEBUG
        return .development
        #else
        return .production
        #endif
    }()
    
    /// Environment types
    enum EnvironmentType {
        case development
        case staging
        case production
    }
    
    /// Supabase configuration
    struct SupabaseConfig {
        static let url: String = {
            guard let url = Bundle.main.infoDictionary?["SUPABASE_URL"] as? String else {
                fatalError("SUPABASE_URL not found in Info.plist")
            }
            return url
        }()
        
        static let anonKey: String = {
            guard let key = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String else {
                fatalError("SUPABASE_ANON_KEY not found in Info.plist")
            }
            return key
        }()
    }
    
    /// Spotify configuration
    struct SpotifyConfig {
        static let clientId: String = {
            guard let id = Bundle.main.infoDictionary?["SPOTIFY_CLIENT_ID"] as? String else {
                fatalError("SPOTIFY_CLIENT_ID not found in Info.plist")
            }
            return id
        }()
        
        static let clientSecret: String = {
            guard let secret = Bundle.main.infoDictionary?["SPOTIFY_CLIENT_SECRET"] as? String else {
                fatalError("SPOTIFY_CLIENT_SECRET not found in Info.plist")
            }
            return secret
        }()
        
        static let redirectUri: String = {
            guard let uri = Bundle.main.infoDictionary?["SPOTIFY_REDIRECT_URI"] as? String else {
                fatalError("SPOTIFY_REDIRECT_URI not found in Info.plist")
            }
            return uri
        }()
    }
    
    /// Apple Music configuration
    struct AppleMusicConfig {
        static let teamId: String = {
            guard let id = Bundle.main.infoDictionary?["APPLE_TEAM_ID"] as? String else {
                fatalError("APPLE_TEAM_ID not found in Info.plist")
            }
            return id
        }()
        
        static let keyId: String = {
            guard let id = Bundle.main.infoDictionary?["APPLE_MUSIC_KEY_ID"] as? String else {
                fatalError("APPLE_MUSIC_KEY_ID not found in Info.plist")
            }
            return id
        }()
    }
} 