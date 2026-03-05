import SwiftUI

struct AlbumPickerView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var albums: [Album] = []
    @State private var isLoading = true
    @State private var error: String? = nil
    @State private var isPresentingReview = false
    @State private var selectedAlbum: Album? = nil
    @State private var query: String = ""
    @State private var searchResults: [Album] = []
    @State private var isSearching: Bool = false
    @State private var debounceTask: Task<Void, Never>? = nil

    var body: some View {
        ZStack {
            MonochromeBackground()
            VStack(spacing: 16) {
                BrandLogoView(size: 72)
                Text("Pick an album to review")
                    .font(.title2).fontWeight(.semibold)
                // Inline search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.body)
                        .foregroundColor(.secondary)
                    TextField("Search albums or artists", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .onChange(of: query) { newValue in
                            handleQueryChange(newValue)
                        }
                    if !query.isEmpty {
                        Button(action: { query = ""; searchResults = []; isSearching = false; debounceTask?.cancel() }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
                content
            }
            .padding(.horizontal, 16)
        }
        .onAppear { load() }
        .sheet(item: $selectedAlbum, onDismiss: { selectedAlbum = nil; isPresentingReview = false }) { album in
            UnifiedReviewView.create(
                for: album,
                isPresented: Binding(
                    get: { selectedAlbum != nil },
                    set: { newVal in if newVal == false { selectedAlbum = nil; isPresentingReview = false } }
                ),
                onSuccess: { }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .reviewCreated)) { _ in
            Task {
                do { try await ProfileService.shared.markOnboardingCompleted() } catch { print("[AlbumPickerView] Failed to mark onboarding completed: \(error)") }
                await authViewModel.refreshUser()
                await MainActor.run { authViewModel.authState = .complete }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading { ProgressView().padding(.top, 20) }
        else if let error = error { Text(error).foregroundColor(.red) }
        else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !query.isEmpty {
                        if isSearching { ProgressView().padding(.horizontal, 12) }
                        if !searchResults.isEmpty {
                            Text("Search results")
                                .font(.headline)
                                .padding(.horizontal, 12)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                                ForEach(searchResults, id: \.id) { album in
                                    AlbumPickCard(album: album) { openReview(for: album) }
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                    }
                    Text("Suggestions")
                        .font(.headline)
                        .padding(.horizontal, 12)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach(albums, id: \.id) { album in
                            AlbumPickCard(album: album) { openReview(for: album) }
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
    }

    private func load() {
        isLoading = true
        error = nil
        Task {
            var results: [Album] = []
            // -2) Curated all-time classics list from Supabase (display_order), fallback to pinned/search
            let curated = await resolveCuratedTopAlbums(limit: 50)
            if !curated.isEmpty {
                results = curated
            }
            // -1) Prefer cached new releases from Supabase (DiscoveryService)
            if let cached = try? await DiscoveryService.shared.fetchNewReleases(limit: 30, offset: 0), !cached.isEmpty {
                if results.isEmpty { results = cached }
            }
            // 0) Try genre-seeded recommendations from onboarding choices (no Spotify login required)
            let userGenres = (try? await GenrePreferenceService.shared.fetchGenres()) ?? []
            if !userGenres.isEmpty {
                if let recs = try? await SpotifyService.shared.fetchRecommendedAlbumsForGenres(genres: userGenres, limit: 30), !recs.isEmpty {
                    if results.isEmpty { results = recs }
                }
            }
            // 1) Popular
            if results.isEmpty, let a = try? await SpotifyService.shared.fetchPopularAlbums(limit: 30), !a.isEmpty {
                results = a
            }
            // 2) New Releases
            if results.isEmpty, let a = try? await SpotifyService.shared.fetchNewReleases(limit: 30), !a.isEmpty {
                results = a
            }
            // 3) New Music Friday editorial
            if results.isEmpty, let a = try? await SpotifyService.shared.fetchNewMusicFridayAlbums(limit: 30), !a.isEmpty {
                results = a
            }
            await MainActor.run {
                self.albums = results
                self.isLoading = false
                if results.isEmpty { self.error = "No albums available right now. Please try again in a moment." }
            }
        }
    }

    private func openReview(for album: Album) {
        selectedAlbum = album
        isPresentingReview = true
    }

    // MARK: - Search
    private func performAlbumSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        Task {
            let results = (try? await MusicServiceManager.shared.searchAlbums(query: q)) ?? []
            await MainActor.run {
                self.searchResults = results
                self.isSearching = false
            }
        }
    }

    private func handleQueryChange(_ value: String) {
        let q = value.trimmingCharacters(in: .whitespacesAndNewlines)
        debounceTask?.cancel()
        guard !q.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }
        debounceTask = Task { @MainActor in
            isSearching = true
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            performAlbumSearch()
        }
    }
}

private struct AlbumPickCard: View {
    let album: Album
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                AsyncImage(url: URL(string: album.artworkUrl)) { img in
                    img.resizable().scaledToFill()
                } placeholder: { Rectangle().fill(Color.gray.opacity(0.1)) }
                .aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.1), lineWidth: 0.5)
                )
                Text(album.title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(album.artist)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}


// MARK: - Review Sheet Builder
extension AlbumPickerView {
    @ViewBuilder
    fileprivate func reviewSheet() -> some View {
        if let album = selectedAlbum {
            UnifiedReviewView.create(
                for: album,
                isPresented: $isPresentingReview,
                onSuccess: { }
            )
        } else {
            EmptyView()
        }
    }
}

// MARK: - Curated Classics Resolver
extension AlbumPickerView {
    /// Resolve a curated list of classic albums. Prefer Supabase-configured IDs, then pinned IDs, then search.
    fileprivate func resolveCuratedTopAlbums(limit: Int) async -> [Album] {
        // 1) Remote-configured IDs from Supabase
        let remoteIds = await SupabaseService.shared.fetchCuratedOnboardingSpotifyIds()
        if !remoteIds.isEmpty {
            if let albums = try? await SpotifyService.shared.fetchAlbumsBySpotifyIdsPublic(Array(remoteIds.prefix(limit))) {
                return albums
            }
        }
        // Optional pinned Spotify IDs for deterministic loading speed; leave empty to use search
        let pinnedSpotifyIds: [String] = [
            "0ETFjACtuP2ADo6LFhL6HN", // Beatles – Abbey Road
            "2ANVost0y2y52ema1E9xAZ", // Michael Jackson – Thriller
            "0BwWUstDMUbgq2NYONRqlu", // Fleetwood Mac – Rumours (Super Deluxe)
            "4LH4d3cOWNNsVw41Gqt2kv", // Pink Floyd – The Dark Side of the Moon
            "2guirTSEqLizK7j9i1MTTZ", // Nirvana – Nevermind (Remastered)
            "2umoqwMrmjBBPeaqgYu6J9", // Prince – Purple Rain
            "0pzMLxck8bTkOSNrCYzOBx", // Adele – 21
            "64LU4c1nfjz1t4VnGhagcg", // Taylor Swift – 1989 (Taylor’s Version)
            "3DGQ1iZ9XKUQxAUWjfC34w", // Kendrick Lamar – good kid, m.A.A.d city (Deluxe)
            "6X1x82kppWZmDzlXXK3y3q", // Drake – Take Care (Deluxe)
            "7dK54iZuOxXFarGhXwEXfF", // Beyoncé – Lemonade
            "20r762YmB5HeofjMCiPMLv", // Kanye West – MBDTF
            "4yP0hdKOZPNshxUOjY0cZj", // The Weeknd – After Hours
            "5r36AJ6VOJtp00oxSkBZ5h", // Harry Styles – Harry’s House
            "0S0KGZnfBGSIssfF54WSJh", // Billie Eilish – WWAFA, WDWG?
            "6s84u2TUpR3wdUv4NgKA2j", // Olivia Rodrigo – SOUR
            "3T4tUhGYeRNVUGevb0wThu", // Ed Sheeran – ÷ (Deluxe)
            "4g1ZRSobMefqF6nelkgibi", // Post Malone – Hollywood’s Bleeding
            "7fJJK56U9fHixgO0HQkhtI", // Dua Lipa – Future Nostalgia
            "3mH6qwIy9crq0I9YQbOuDf", // Frank Ocean – Blonde
            "5U4dnRZsfW8NmwBBkELFPh", // Rolling Stones – Exile on Main St. (2010 Remaster)
            "6YabPKtZAjxwyWbuO9p4ZD", // Bob Dylan – Highway 61 Revisited
            "44Ig8dzqOkvkGDzaUof9lK", // Led Zeppelin – IV (Deluxe)
            "48D1hRORqJq52qsnUYZX56", // David Bowie – Ziggy Stardust (2012 Remaster)
            "5y6wlw1LnqFnQFruMeiwGU", // U2 – The Joshua Tree (Super Deluxe)
            "6dVIqQ8qmQ5GBnJ9shOYGE", // Radiohead – OK Computer
            "0RHX9XECH8IVI3LNgWDpmQ", // Coldplay – A Rush of Blood to the Head
            "6t7956yu5zYf5A829XRiHC", // Eminem – The Marshall Mathers LP
            "1UsmQ3bpJTyK6ygoOOjG1r", // Outkast – Speakerboxxx/The Love Below
            "2CUT0104gySOIvqwtXeFsX", // JAY-Z – The Blueprint 3 (closest match per search)
            "7ycBtnsMtyVbbwTfJwRjSP", // Kendrick Lamar – To Pimp a Butterfly
            "2UJwKSBUz6rtW4QLK74kQu", // Beyoncé – Beyoncé (Platinum Edition)
            "2fenSS68JI1h4Fo296JfGr", // Taylor Swift – folklore
            "07w0rG5TETcyihsEIZR3qG", // SZA – SOS
            "41GuZcammIkupMPKH2OJ6I", // Travis Scott – Astroworld
            "1nAQbHeOWTfQzbOoFrvndW", // Doja Cat – Planet Her
            "4PgleR09JVnm3zY1fW3XBA", // Bruno Mars – 24K Magic
            "6Fr2rQkZ383FcMqFyT7yPr", // Justin Bieber – Purpose (Deluxe)
            "2fYhqwDWXjbpjaIJPEfKFw", // Ariana Grande – thank u, next
            "3wBabo4pmzsYjALMSKY7Iq", // Shawn Mendes – Illuminate (Deluxe)
            "55fq75UfkYbGMq4CncCtOH", // Metallica – Metallica (Remastered)
            "6mUdeDZCsExyJLMdAfDuwh", // AC/DC – Back in Black
            "6X9k3hSsvQck2OfKYdBbXr", // Queen – A Night at the Opera (Deluxe Remaster)
            "2widuo17g5CEC66IbzveRu", // Eagles – Hotel California (2013 Remaster)
            "43YIoHKSrEw2GJsWmhZIpu", // Bruce Springsteen – Born to Run
            "5Vdzprr5cOqXQo44eHeV7t", // Whitney Houston – Whitney
            "1ibYM4abQtSVQFQWvDSo4J", // Mariah Carey – Daydream
            "48AGkmM7iO4jrELRnNZGPV", // Madonna – Like a Prayer
            "4DyMK9x2gnmRkRa16zHaEV", // Shakira – Laundry Service
            "1jpUMnKpRlng1OJN7LJauV"  // Lady Gaga – The Fame
        ]
        if !pinnedSpotifyIds.isEmpty {
            if let albums = try? await SpotifyService.shared.fetchAlbumsBySpotifyIdsPublic(Array(pinnedSpotifyIds.prefix(limit))) {
                return albums
            }
        }
        let classics: [(String, String)] = [
            ("Abbey Road", "The Beatles"),
            ("Thriller", "Michael Jackson"),
            ("Rumours", "Fleetwood Mac"),
            ("The Dark Side of the Moon", "Pink Floyd"),
            ("Nevermind", "Nirvana"),
            ("Purple Rain", "Prince"),
            ("21", "Adele"),
            ("1989 (Taylor’s Version)", "Taylor Swift"),
            ("good kid, m.A.A.d city", "Kendrick Lamar"),
            ("Take Care", "Drake"),
            ("Lemonade", "Beyoncé"),
            ("My Beautiful Dark Twisted Fantasy", "Kanye West"),
            ("After Hours", "The Weeknd"),
            ("Harry’s House", "Harry Styles"),
            ("When We All Fall Asleep, Where Do We Go?", "Billie Eilish"),
            ("SOUR", "Olivia Rodrigo"),
            ("÷", "Ed Sheeran"),
            ("Hollywood’s Bleeding", "Post Malone"),
            ("Future Nostalgia", "Dua Lipa"),
            ("Blonde", "Frank Ocean"),
            ("Exile on Main St.", "The Rolling Stones"),
            ("Highway 61 Revisited", "Bob Dylan"),
            ("Led Zeppelin IV", "Led Zeppelin"),
            ("The Rise and Fall of Ziggy Stardust", "David Bowie"),
            ("The Joshua Tree", "U2"),
            ("OK Computer", "Radiohead"),
            ("A Rush of Blood to the Head", "Coldplay"),
            ("The Marshall Mathers LP", "Eminem"),
            ("Speakerboxxx/The Love Below", "Outkast"),
            ("The Blueprint", "Jay-Z"),
            ("To Pimp a Butterfly", "Kendrick Lamar"),
            ("Beyoncé", "Beyoncé"),
            ("folklore", "Taylor Swift"),
            ("SOS", "SZA"),
            ("Astroworld", "Travis Scott"),
            ("Planet Her", "Doja Cat"),
            ("24K Magic", "Bruno Mars"),
            ("Purpose", "Justin Bieber"),
            ("Thank U, Next", "Ariana Grande"),
            ("Illuminate", "Shawn Mendes"),
            ("Metallica", "Metallica"),
            ("Back in Black", "AC/DC"),
            ("A Night at the Opera", "Queen"),
            ("Hotel California", "Eagles"),
            ("Born to Run", "Bruce Springsteen"),
            ("Whitney Houston", "Whitney Houston"),
            ("Daydream", "Mariah Carey"),
            ("Like a Prayer", "Madonna"),
            ("Laundry Service", "Shakira"),
            ("The Fame", "Lady Gaga")
        ]
        var resolved: [Album] = []
        for (title, artist) in classics {
            if resolved.count >= limit { break }
            let query = "\(title) \(artist)"
            if let first = try? await SpotifyService.shared.searchAlbums(query: query, limit: 1).first {
                resolved.append(first)
            }
        }
        return resolved
    }
}

