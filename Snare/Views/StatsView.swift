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
            VStack(alignment: .leading, spacing: 0) {
                // Large, bold header
                Text("Listening History")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal)
                Picker("Range", selection: $selectedRange) {
                    ForEach(RangeType.allCases) { range in
                        Text(range.rawValue).tag(range)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal)

                .padding(.top, 6)
                
                if isLoading {
                    ProgressView("Loading stats...")
                        .padding(.top, 8)
                } else if let error = error {
                    Text(error).foregroundColor(.red).padding(.top, 8)
                } else {
                    VStack(spacing: 12) {
                        Spacer().frame(height: 24)
                .padding(.top, 4)
                if isSyncing {
                    HStack {
                        ProgressView().padding(.trailing, 4)
                        Text("Syncing...")
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
                if isLoading {
                    ProgressView("Loading stats...")
                        .padding(.horizontal)
                        .padding(.top, 8)
                } else if let error = error {
                    Text(error).foregroundColor(.red)
                        .padding(.horizontal)
                        .padding(.top, 8)
                } else {
                    VStack(spacing: 12) {

                        Button(action: { showSongsSheet = true }) {
                            HStack {
                                Image(systemName: "music.note.list").foregroundColor(.black)
                                Text("Top Songs").font(.headline).foregroundColor(.black)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.black)
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                        }
                        .sheet(isPresented: $showSongsSheet) {
                            StatsListSheet(title: "Top Songs", items: topSongs.map { .song($0) })
                        }
                        Button(action: { showAlbumsSheet = true }) {
                            HStack {
                                Image(systemName: "opticaldisc").foregroundColor(.black)
                                Text("Top Albums").font(.headline).foregroundColor(.black)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.black)
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                        }
                        .sheet(isPresented: $showAlbumsSheet) {
                            StatsListSheet(title: "Top Albums", items: topAlbums.map { .album($0) })
                        }
                        Button(action: { showArtistsSheet = true }) {
                            HStack {
                                Image(systemName: "person.2.fill").foregroundColor(.black)
                                Text("Top Artists").font(.headline).foregroundColor(.black)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.black)
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black, lineWidth: 1))
                        }
                        .sheet(isPresented: $showArtistsSheet) {
                            StatsListSheet(title: "Top Artists", items: topArtists.map { .artist($0) })
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
                }
                Spacer()
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.white)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { 
            loadStats()
            // Trigger sync when modal opens
            Task {
                await ListeningHistoryService.shared.syncAllPlatforms()
                await MainActor.run {
                    loadStats() // Reload stats after sync
                }
            }
        }
        .onChange(of: selectedRange) { _ in loadStats() }
    }
    
    private func loadStats() {
        guard let userId = authViewModel.user?.id else {
            return
        }
        let (since, limit) = rangeParams(for: selectedRange)
        isLoading = true
        Task {
            do {
                let topSongs = try await SupabaseService.shared.getTopSongs(userId: userId, since: since, limit: limit)
                let topAlbums = try await SupabaseService.shared.getTopAlbums(userId: userId, since: since, limit: limit)
                let topArtists = try await SupabaseService.shared.getTopArtists(userId: userId, since: since, limit: limit)
                await MainActor.run {
                    self.topSongs = topSongs
                    self.topAlbums = topAlbums
                    self.topArtists = topArtists
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.error = error.localizedDescription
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