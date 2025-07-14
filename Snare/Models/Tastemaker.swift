import Foundation

struct Tastemaker: Identifiable {
    var id: String { profile.id }
    let profile: Profile
    let lastListenedSong: Song?
    let latestDiscovery: Discovery?
} 