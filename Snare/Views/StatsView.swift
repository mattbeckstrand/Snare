import SwiftUI

struct StatsView: View {
    @State private var selectedRange: RangeType = .allTime
    @State private var topSongs: [SongWithPlays] = []
    @State private var topAlbums: [AlbumWithPlays] = []
    @State private var topArtists: [ArtistWithPlays] = []
    @State private var isLoading = false
    @State private var error: String? = nil
    @State private var isSyncing = false
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showSongsSheet = false
    @State private var showAlbumsSheet = false
    @State private var showArtistsSheet = false
    
    enum RangeType: String, CaseIterable, Identifiable {
        case allTime = "All Time"
        case year = "This Year"
        case month = "This Month"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Picker("Range", selection: $selectedRange) {
                    ForEach(RangeType.allCases) { range in
                        Text(range.rawValue).tag(range)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding()
                Button(action: syncNow) {
                    if isSyncing {
                        ProgressView().padding(.trailing, 4)
                        Text("Syncing...")
                    } else {
                        Image(systemName: "arrow.clockwise")
                        Text("Sync Now")
                    }
                }
                .disabled(isSyncing)
                .padding(.bottom, 8)
                if isLoading {
                    ProgressView("Loading stats...")
                        .padding()
                } else if let error = error {
                    Text(error).foregroundColor(.red).padding()
                } else {
                    VStack(spacing: 20) {
                        Button(action: { showSongsSheet = true }) {
                            HStack {
                                Image(systemName: "music.note.list").foregroundColor(.purple)
                                Text("Top Songs").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.gray)
                            }
                            .padding()
                            .background(Color(white: 0.97))
                            .cornerRadius(12)
                        }
                        .sheet(isPresented: $showSongsSheet) {
                            StatsListSheet(title: "Top Songs", items: topSongs.map { .song($0) })
                        }
                        Button(action: { showAlbumsSheet = true }) {
                            HStack {
                                Image(systemName: "opticaldisc").foregroundColor(.blue)
                                Text("Top Albums").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.gray)
                            }
                            .padding()
                            .background(Color(white: 0.97))
                            .cornerRadius(12)
                        }
                        .sheet(isPresented: $showAlbumsSheet) {
                            StatsListSheet(title: "Top Albums", items: topAlbums.map { .album($0) })
                        }
                        Button(action: { showArtistsSheet = true }) {
                            HStack {
                                Image(systemName: "person.2.fill").foregroundColor(.green)
                                Text("Top Artists").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.gray)
                            }
                            .padding()
                            .background(Color(white: 0.97))
                            .cornerRadius(12)
                        }
                        .sheet(isPresented: $showArtistsSheet) {
                            StatsListSheet(title: "Top Artists", items: topArtists.map { .artist($0) })
                        }
                    }
                    .padding(.horizontal)
                }
                Spacer()
            }
            .navigationTitle("My Music Stats")
        }
        .onAppear { loadStats() }
        .onChange(of: selectedRange) { _ in loadStats() }
    }
    
    private func loadStats() {
        guard let userId = authViewModel.user?.id else {
            print("[StatsView] No user ID found! Stats will not load.")
            return
        }
        print("[StatsView] Loading stats for userId: \(userId)")
        isLoading = true
        error = nil
        Task {
            do {
                let (since, limit) = rangeParams(for: selectedRange)
                async let songs = SupabaseService.shared.getTopSongs(userId: userId, since: since, limit: limit)
                async let albums = SupabaseService.shared.getTopAlbums(userId: userId, since: since, limit: limit)
                async let artistsRaw = SupabaseService.shared.getTopArtists(userId: userId, since: since, limit: limit)
                let (s, a, ar) = try await (songs, albums, artistsRaw)
                print("[StatsView] Top Songs: \(s)")
                print("[StatsView] Top Albums: \(a)")
                print("[StatsView] Top Artists: \(ar)")
                let artistsWithPlays: [ArtistWithPlays] = ar.compactMap { artist in
                    if let dict = artist as? [String: Any], let name = dict["artist"] as? String, let playCount = dict["play_count"] as? Int {
                        return ArtistWithPlays(name: name, playCount: playCount)
                    } else if let row = artist as? (artist: String, play_count: Int) {
                        return ArtistWithPlays(name: row.artist, playCount: row.play_count)
                    } else if let artist = artist as? String {
                        return ArtistWithPlays(name: artist, playCount: 0)
                    } else {
                        return nil
                    }
                }
                await MainActor.run {
                    topSongs = s
                    topAlbums = a
                    topArtists = artistsWithPlays
                    isLoading = false
                }
            } catch {
                print("[StatsView] Error loading stats: \(error.localizedDescription)")
                await MainActor.run {
                    self.error = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
    
    private func rangeParams(for range: RangeType) -> (Date?, Int) {
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        switch range {
        case .allTime:
            return (nil, 10)
        case .year:
            let startOfYear = calendar.date(from: calendar.dateComponents([.year], from: now))!
            return (startOfYear, 10)
        case .month:
            let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
            return (startOfMonth, 10)
        }
    }
    
    private func syncNow() {
        isSyncing = true
        Task {
            do {
                try? await ListeningHistoryService.shared.syncAllPlatforms()
                await MainActor.run {
                    isSyncing = false
                    loadStats()
                }
            } catch let caughtError {
                let errorMessage = (caughtError as? LocalizedError)?.errorDescription ?? caughtError.localizedDescription
                await MainActor.run {
                    isSyncing = false
                    error = errorMessage
                }
            }
        }
    }
} 