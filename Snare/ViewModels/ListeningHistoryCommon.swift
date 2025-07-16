import Foundation

enum ListeningHistoryTimePeriod: String, CaseIterable, Identifiable {
    var id: String { self.rawValue }
    case sevenDays = "7 Days"
    case thirtyDays = "30 Days"
    case ninetyDays = "90 Days"
    case lastYear = "Last Year"
    case allTime = "All Time"
}

enum ListeningHistoryContentType: String, CaseIterable, Identifiable {
    var id: String { self.rawValue }
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
}

protocol ListeningHistoryViewModelProtocol: ObservableObject {
    var songDisplayItems: [SongDisplayItem] { get }
    var albumDisplayItems: [AlbumDisplayItem] { get }
    var artistDisplayItems: [ArtistDisplayItem] { get }
    var selectedTimePeriod: ListeningHistoryTimePeriod { get set }
    var selectedContentType: ListeningHistoryContentType { get set }
    var totalListeningHistoryCount: Int { get }
    var listeningHistory: [ListeningHistory] { get }
    var isLoading: Bool { get }
    var error: String? { get }

    func updateDisplayItems()
    func fetchListeningHistory() async
    func updateSelectedFilters(timePeriod: ListeningHistoryTimePeriod?, contentType: ListeningHistoryContentType?)
} 