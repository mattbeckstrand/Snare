import Foundation

struct Tastemaker: Identifiable, Codable, Hashable {
    var id: String { profile.id }
    let profile: Profile
    let lastListenedSong: Song?
    let latestDiscovery: Discovery?
    
    init(profile: Profile, lastListenedSong: Song?, latestDiscovery: Discovery?) {
        self.profile = profile
        self.lastListenedSong = lastListenedSong
        self.latestDiscovery = latestDiscovery
    }
} 