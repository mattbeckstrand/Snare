import SwiftUI

// GlassCard modifier for frosted glass effect
struct GlassCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                BlurView(style: .systemUltraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1.5)
            )
            .shadow(color: Color(hex: "#8DA9C4").opacity(0.13), radius: 18, x: 0, y: 8)
            .shadow(color: Color.black.opacity(0.04), radius: 32, x: 0, y: 16)
    }
}

// UIKit blur for glass effect
struct BlurView: UIViewRepresentable {
    let style: UIBlurEffect.Style
    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }
    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

struct ListensWrappedView: View {
    @ObservedObject var viewModel: ProfileViewModel
    
    // MARK: - Time Period Selection
    enum WrappedTimePeriod: String, CaseIterable {
        case twoWeeks = "Last 2 Weeks"
        case thisMonth = "This Month"
        case lastMonth = "Last Month"
        case twoMonthsAgo = "2 Months Ago"
        case threeMonthsAgo = "3 Months Ago"
        case fourMonthsAgo = "4 Months Ago"
        case fiveMonthsAgo = "5 Months Ago"
        case sixMonthsAgo = "6 Months Ago"
        
        var dateRange: (Date, Date) {
            let calendar = Calendar.current
            let now = Date()
            switch self {
            case .twoWeeks:
                let start = calendar.date(byAdding: .day, value: -14, to: now) ?? now
                return (start, now)
            case .thisMonth:
                let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
                return (start, now)
            case .lastMonth:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -1, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .day, value: -1, to: startOfThisMonth) ?? now
                return (start, end)
            case .twoMonthsAgo:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -2, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .month, value: -1, to: startOfThisMonth)?.addingTimeInterval(-1) ?? now
                return (start, end)
            case .threeMonthsAgo:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -3, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .month, value: -2, to: startOfThisMonth)?.addingTimeInterval(-1) ?? now
                return (start, end)
            case .fourMonthsAgo:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -4, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .month, value: -3, to: startOfThisMonth)?.addingTimeInterval(-1) ?? now
                return (start, end)
            case .fiveMonthsAgo:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -5, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .month, value: -4, to: startOfThisMonth)?.addingTimeInterval(-1) ?? now
                return (start, end)
            case .sixMonthsAgo:
                let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
                let start = calendar.date(byAdding: .month, value: -6, to: startOfThisMonth) ?? now
                let end = calendar.date(byAdding: .month, value: -5, to: startOfThisMonth)?.addingTimeInterval(-1) ?? now
                return (start, end)
            }
        }
        
        var shortLabel: String {
            switch self {
            case .twoWeeks: return "2W"
            case .thisMonth: return "Now"
            case .lastMonth: return "-1M"
            case .twoMonthsAgo: return "-2M"
            case .threeMonthsAgo: return "-3M"
            case .fourMonthsAgo: return "-4M"
            case .fiveMonthsAgo: return "-5M"
            case .sixMonthsAgo: return "-6M"
            }
        }
    }
    
    @State private var selectedPeriod: WrappedTimePeriod = .twoWeeks
    @State private var showDetailSheet: Bool = false
    @State private var detailType: ContentType? = nil
    
    // Update filteredHistory to filter for the last month
    private var filteredHistory: [ListeningHistory] {
        let calendar = Calendar.current
        let now = Date()
        let oneMonthAgo = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        return viewModel.listeningHistory.filter { $0.timestamp >= oneMonthAgo && $0.timestamp <= now }
    }

    // Helper copied from ProfileViewModel
    private func filterHistoryByTimePeriod(_ history: [ListeningHistory], period: TimePeriod) -> [ListeningHistory] {
        let now = Date()
        let calendar = Calendar.current
        let startDate: Date
        switch period {
        case .allTime:
            return history
        case .thisYear:
            startDate = calendar.dateInterval(of: .year, for: now)?.start ?? now
        case .thisMonth:
            startDate = calendar.dateInterval(of: .month, for: now)?.start ?? now
        }
        return history.filter { $0.timestamp >= startDate }
    }

    // Top song by play count, tie broken by most recent play
    private var topSong: (title: String, artist: String, playCount: Int, lastPlayed: Date, image: String?)? {
        var songData: [UUID: (song: Song, playCount: Int, lastPlayed: Date)] = [:]
        for entry in filteredHistory {
            guard let song = entry.song else { continue }
            let songId = song.id
            if let existing = songData[songId] {
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                songData[songId] = (song: song, playCount: newPlayCount, lastPlayed: newLastPlayed)
            } else {
                songData[songId] = (song: song, playCount: 1, lastPlayed: entry.timestamp)
            }
        }
        let sorted = songData.values.sorted {
            if $0.playCount != $1.playCount {
                return $0.playCount > $1.playCount
            }
            return $0.lastPlayed > $1.lastPlayed
        }
        if let top = sorted.first {
            return (top.song.title, top.song.artist, top.playCount, top.lastPlayed, top.song.albumArtUrl)
        }
        return nil
    }

    // Top album by play count, tie broken by most recent play
    private var topAlbum: (albumName: String, artistName: String, playCount: Int, lastPlayed: Date, albumArtUrl: String)? {
        var albumData: [String: (albumName: String, artistName: String, playCount: Int, lastPlayed: Date, albumArtUrl: String)] = [:]
        for entry in filteredHistory {
            guard let song = entry.song else { continue }
            let albumKey = "\(song.album)-\(song.artist)".lowercased()
            if let existing = albumData[albumKey] {
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                albumData[albumKey] = (albumName: existing.albumName, artistName: existing.artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, albumArtUrl: existing.albumArtUrl)
            } else {
                albumData[albumKey] = (albumName: song.album, artistName: song.artist, playCount: 1, lastPlayed: entry.timestamp, albumArtUrl: song.albumArtUrl)
            }
        }
        let sorted = albumData.values.sorted {
            if $0.playCount != $1.playCount {
                return $0.playCount > $1.playCount
            }
            return $0.lastPlayed > $1.lastPlayed
        }
        return sorted.first
    }

    // Top artist by play count, tie broken by most recent play
    private var topArtist: (artistName: String, playCount: Int, lastPlayed: Date, topSong: String)? {
        var artistData: [String: (artistName: String, playCount: Int, lastPlayed: Date, songCounts: [String: Int]) ] = [:]
        for entry in filteredHistory {
            guard let song = entry.song else { continue }
            let artistKey = song.artist.lowercased()
            if let existing = artistData[artistKey] {
                let newPlayCount = existing.playCount + 1
                let newLastPlayed = entry.timestamp > existing.lastPlayed ? entry.timestamp : existing.lastPlayed
                var songCounts = existing.songCounts
                songCounts[song.title] = (songCounts[song.title] ?? 0) + 1
                artistData[artistKey] = (artistName: existing.artistName, playCount: newPlayCount, lastPlayed: newLastPlayed, songCounts: songCounts)
            } else {
                var songCounts: [String: Int] = [:]
                songCounts[song.title] = 1
                artistData[artistKey] = (artistName: song.artist, playCount: 1, lastPlayed: entry.timestamp, songCounts: songCounts)
            }
        }
        let sorted = artistData.values.sorted {
            if $0.playCount != $1.playCount {
                return $0.playCount > $1.playCount
            }
            return $0.lastPlayed > $1.lastPlayed
        }
        if let top = sorted.first {
            let topSong = top.songCounts.max(by: { $0.value < $1.value })?.key ?? "Unknown"
            return (top.artistName, top.playCount, top.lastPlayed, topSong)
        }
        return nil
    }

    private var dateRangeString: String {
        let (start, end) = selectedPeriod.dateRange
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "from \(formatter.string(from: start)) to \(formatter.string(from: end))"
    }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 36) {
                Spacer()
                // Top Artist Card
                if let topArtist = topArtist {
                    Button(action: {
                        detailType = .artists
                        showDetailSheet = true
                    }) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Top Artist")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(Color(hex: "#13315C"))
                                .padding(.bottom, 12)
                            HStack(spacing: 18) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(topArtist.artistName)
                                        .font(.system(size: 28, weight: .bold))
                                        .foregroundColor(Color(hex: "#134074"))
                                        .lineLimit(2)
                                    Text("\(topArtist.playCount) minutes")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(Color(hex: "#8DA9C4"))
                                }
                                Spacer()
                                ArtistArtworkView(artistName: topArtist.artistName)
                                    .frame(width: 110, height: 110)
                                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            }
                        }
                        .padding(24)
                        .background(Color(hex: "#FAFAFA"))
                        .cornerRadius(24)
                        .shadow(color: Color(hex: "#8DA9C4").opacity(0.13), radius: 18, x: 0, y: 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                // Top Song & Top Album Cards
                HStack(alignment: .top, spacing: 18) {
                    // Top Song Card
                    if let topSong = topSong {
                        Button(action: {
                            detailType = .songs
                            showDetailSheet = true
                        }) {
                            VStack(alignment: .center, spacing: 0) {
                                Text("Top Song")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(Color(hex: "#13315C"))
                                    .padding(.bottom, 12)
                                HStack { Spacer() }
                                MusicArtworkView(song: Song(
                                    id: UUID(),
                                    title: topSong.title,
                                    artist: topSong.artist,
                                    album: "",
                                    albumArtUrl: topSong.image ?? "",
                                    duration: 0,
                                    genre: nil,
                                    releaseDate: nil,
                                    createdAt: Date(),
                                    spotifyId: nil,
                                    appleMusicId: nil,
                                    previewUrl: nil,
                                    externalUrls: nil,
                                    playedAt: nil,
                                    isrc: nil
                                ))
                                .frame(width: 130, height: 130)
                                .cornerRadius(18)
                                .clipped()
                                .padding(.bottom, 10)
                                .frame(maxWidth: .infinity)
                                VStack(alignment: .center, spacing: 4) {
                                    Text(topSong.title)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "#134074"))
                                        .lineLimit(2)
                                    Text(topSong.artist)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text("\(topSong.playCount) plays")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(Color(hex: "#8DA9C4"))
                                }
                                .padding(.top, 8)
                                .frame(maxWidth: .infinity)
                            }
                            .padding(18)
                            .background(Color(hex: "#FAFAFA"))
                            .cornerRadius(18)
                            .shadow(color: Color(hex: "#8DA9C4").opacity(0.13), radius: 12, x: 0, y: 6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    // Top Album Card
                    if let topAlbum = topAlbum {
                        Button(action: {
                            detailType = .albums
                            showDetailSheet = true
                        }) {
                            VStack(alignment: .center, spacing: 0) {
                                Text("Top Album")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(Color(hex: "#13315C"))
                                    .padding(.bottom, 12)
                                HStack { Spacer() }
                                MusicArtworkView(song: Song(
                                    id: UUID(),
                                    title: topAlbum.albumName,
                                    artist: topAlbum.artistName,
                                    album: topAlbum.albumName,
                                    albumArtUrl: topAlbum.albumArtUrl,
                                    duration: 0,
                                    genre: nil,
                                    releaseDate: nil,
                                    createdAt: Date(),
                                    spotifyId: nil,
                                    appleMusicId: nil,
                                    previewUrl: nil,
                                    externalUrls: nil,
                                    playedAt: nil,
                                    isrc: nil
                                ))
                                .frame(width: 130, height: 130)
                                .cornerRadius(18)
                                .clipped()
                                .padding(.bottom, 10)
                                .frame(maxWidth: .infinity)
                                VStack(alignment: .center, spacing: 4) {
                                    Text(topAlbum.albumName)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "#134074"))
                                        .lineLimit(2)
                                    Text(topAlbum.artistName)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text("\(topAlbum.playCount) minutes")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(Color(hex: "#8DA9C4"))
                                }
                                .padding(.top, 8)
                                .frame(maxWidth: .infinity)
                            }
                            .padding(18)
                            .background(Color(hex: "#FAFAFA"))
                            .cornerRadius(18)
                            .shadow(color: Color(hex: "#8DA9C4").opacity(0.13), radius: 12, x: 0, y: 6)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 32)
        }
        .onAppear {
            if viewModel.listeningHistory.isEmpty {
                Task {
                    await viewModel.fetchListeningHistory()
                }
            }
        }
        .sheet(isPresented: $showDetailSheet) {
            if let type = detailType {
                NavigationView {
                    ModernListeningHistoryView(
                        viewModel: viewModel
                    )
                    .onAppear {
                        viewModel.selectedTimePeriod = .allTime
                        viewModel.selectedContentType = type
                        viewModel.updateDisplayItems()
                    }
                }
            }
        }
    }

    // MARK: - Subviews
    private var monthSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(WrappedTimePeriod.allCases, id: \.self) { period in
                    MonthSelectorButton(
                        period: period,
                        isSelected: selectedPeriod == period,
                        onTap: { selectedPeriod = period }
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
        }
    }

    private struct MonthSelectorButton: View {
        let period: WrappedTimePeriod
        let isSelected: Bool
        let onTap: () -> Void
        var body: some View {
            Button(action: onTap) {
                Text(period.rawValue)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(isSelected ? Color(hex: "#FAFAFA") : Color(hex: "#134074"))
                    .padding(.vertical, 8)
                    .padding(.horizontal, 18)
                    .background(
                        Capsule().fill(isSelected ? Color(hex: "#134074") : Color(hex: "#8DA9C4").opacity(0.18))
                    )
            }
        }
    }

    private var statHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("You listened for")
                .font(.system(size: 28, weight: .semibold))
                .foregroundColor(Color(hex: "#134074"))
            let totalMinutes = filteredHistory.reduce(0) { $0 + ($1.durationSeconds ?? Int($1.song?.duration ?? 0)) } / 60
            Text("\(totalMinutes) minutes \(dateRangeString).")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(Color(hex: "#134074"))
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .foregroundColor(Color(hex: "#8DA9C4"))
            Text("No listening data in the last month.")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color(hex: "#134074"))
            Text("Start listening to music to see your top artist, song, and album here!")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    // Update card styles for a more professional look
    private var topArtistCard: some View {
        Group {
            if let topArtist = topArtist {
                Button(action: {
                    detailType = .artists
                    showDetailSheet = true
                }) {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Top Artist")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(Color(hex: "#13315C"))
                            Text(topArtist.artistName)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color(hex: "#134074"))
                                .lineLimit(2)
                            Text("\(topArtist.playCount) minutes")
                                .font(.system(size: 16, weight: .regular))
                                .foregroundColor(Color(hex: "#8DA9C4"))
                            Text("Top song: \(topArtist.topSong)")
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "#8DA9C4"))
                        }
                        .padding(.vertical, 32)
                        .padding(.leading, 28)
                        .padding(.trailing, 8)
                        Spacer()
                        // Square artist image
                        ArtistArtworkView(artistName: topArtist.artistName)
                            .frame(width: 120, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .padding(.trailing, 28)
                    }
                    .background(Color.white)
                    .cornerRadius(28)
                    .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 7)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                    .frame(maxWidth: .infinity, minHeight: 170)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    private var topSongCard: some View {
        Group {
            if let topSong = topSong {
                Button(action: {
                    detailType = .songs
                    showDetailSheet = true
                }) {
                    HStack(spacing: 16) {
                        MusicArtworkView(song: Song(
                            id: UUID(),
                            title: topSong.title,
                            artist: topSong.artist,
                            album: "",
                            albumArtUrl: topSong.image ?? "",
                            duration: 0,
                            genre: nil,
                            releaseDate: nil,
                            createdAt: Date(),
                            spotifyId: nil,
                            appleMusicId: nil,
                            previewUrl: nil,
                            externalUrls: nil,
                            playedAt: nil,
                            isrc: nil
                        ))
                        .frame(width: 80, height: 80)
                        .cornerRadius(12)
                        .clipped()
                        
                        VStack(alignment: .leading, spacing: 6) {
                            Text(topSong.title)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "#134074"))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(topSong.artist)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Text("\(topSong.playCount) plays")
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "#8DA9C4"))
                        }
                        
                        Spacer()
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(16)
                    .shadow(color: Color.black.opacity(0.09), radius: 14, x: 0, y: 7)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                    .frame(maxWidth: .infinity, minHeight: 112)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    private var topAlbumCard: some View {
        Group {
            if let topAlbum = topAlbum {
                Button(action: {
                    detailType = .albums
                    showDetailSheet = true
                }) {
                    HStack(spacing: 16) {
                        MusicArtworkView(song: Song(
                            id: UUID(),
                            title: topAlbum.albumName,
                            artist: topAlbum.artistName,
                            album: topAlbum.albumName,
                            albumArtUrl: topAlbum.albumArtUrl,
                            duration: 0,
                            genre: nil,
                            releaseDate: nil,
                            createdAt: Date(),
                            spotifyId: nil,
                            appleMusicId: nil,
                            previewUrl: nil,
                            externalUrls: nil,
                            playedAt: nil,
                            isrc: nil
                        ))
                        .frame(width: 80, height: 80)
                        .cornerRadius(12)
                        .clipped()
                        
                        VStack(alignment: .leading, spacing: 6) {
                            Text(topAlbum.albumName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "#134074"))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(topAlbum.artistName)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Text("\(topAlbum.playCount) plays")
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "#8DA9C4"))
                        }
                        
                        Spacer()
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(16)
                    .shadow(color: Color.black.opacity(0.09), radius: 14, x: 0, y: 7)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(.systemGray5), lineWidth: 1)
                    )
                    .frame(maxWidth: .infinity, minHeight: 112)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
} 
