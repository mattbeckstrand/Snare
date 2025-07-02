//
//  ModernListeningHistoryView.swift
//  Snare
//
//  Created by Matt Beck on 11/14/23.
//

import SwiftUI

// MARK: - Modern Listening History View
struct ModernListeningHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ProfileViewModel
    @StateObject private var loadingStateManager = LoadingStateManager.shared
    @StateObject private var musicServiceManager = MusicServiceManager.shared
    @State private var showDebugView = false
    
    init(viewModel: ProfileViewModel) {
        self.viewModel = viewModel
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Modern Header with Stats
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Listening History")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.primary)
                            Text(getStatsText())
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        
                        HStack(spacing: 12) {
                            Button(action: {
                                showDebugView = true
                            }) {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .frame(width: 36, height: 36)
                                    .background(Color(.systemGray6))
                                    .clipShape(Circle())
                            }
                            
                            Button(action: {
                                dismiss()
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .frame(width: 36, height: 36)
                                    .background(Color(.systemGray6))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    
                    // Modern Filter Pills
                    VStack(spacing: 16) {
                        // Time Period Pills
                        HStack(spacing: 8) {
                            ForEach(TimePeriod.allCases, id: \.self) { period in
                                Button(action: {
                                    viewModel.selectedTimePeriod = period
                                }) {
                                    Text(period.rawValue)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(viewModel.selectedTimePeriod == period ? .white : .primary)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(viewModel.selectedTimePeriod == period ? Color.black : Color(.systemGray6))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .stroke(Color(.systemGray4), lineWidth: viewModel.selectedTimePeriod == period ? 0 : 0.5)
                                        )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                        
                        // Content Type Pills
                        HStack(spacing: 8) {
                            ForEach(ContentType.allCases, id: \.self) { type in
                                Button(action: {
                                    viewModel.selectedContentType = type
                                }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: getContentTypeIcon(type))
                                            .font(.system(size: 12, weight: .medium))
                                        Text(type.rawValue)
                                            .font(.system(size: 14, weight: .medium))
                                    }
                                    .foregroundColor(viewModel.selectedContentType == type ? .white : .primary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(viewModel.selectedContentType == type ? Color.black : Color(.systemGray6))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color(.systemGray4), lineWidth: viewModel.selectedContentType == type ? 0 : 0.5)
                                    )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(
                    LinearGradient(
                        gradient: Gradient(colors: [Color.white, Color(.systemGray6).opacity(0.3)]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(.systemGray5)),
                    alignment: .bottom
                )
                
                // Content
                if loadingStateManager.isLoading {
                    VStack(spacing: 24) {
                        ZStack {
                            Circle()
                                .stroke(Color(.systemGray5), lineWidth: 3)
                                .frame(width: 60, height: 60)
                            
                            ProgressView()
                                .scaleEffect(1.5)
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        }
                        
                        VStack(spacing: 8) {
                            Text(loadingStateManager.loadingMessage.isEmpty ? "Loading your music history" : loadingStateManager.loadingMessage)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.primary)
                            if loadingStateManager.loadingMessage.isEmpty {
                                Text("Analyzing your listening patterns...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                } else if let errorMessage = loadingStateManager.error {
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 32, weight: .medium))
                                .foregroundColor(.primary)
                        }
                        
                        VStack(spacing: 12) {
                            Text("Unable to Load History")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(errorMessage)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                        
                        Button("Try Again") {
                            Task {
                                await loadListeningHistory()
                            }
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else if getDisplayItemsCount() == 0 {
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color(.systemGray6))
                                .frame(width: 80, height: 80)
                            
                            Image(systemName: getEmptyStateIcon())
                                .font(.system(size: 32, weight: .light))
                                .foregroundColor(.secondary)
                        }
                        
                        VStack(spacing: 12) {
                            Text("No \(viewModel.selectedContentType.rawValue.lowercased()) found")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("Your music activity will appear here once you connect your music platforms and start listening")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGray6).opacity(0.3))
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            switch viewModel.selectedContentType {
                            case .songs:
                                ForEach(viewModel.songDisplayItems, id: \.id) { item in
                                    createModernSongCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .albums:
                                ForEach(viewModel.albumDisplayItems, id: \.id) { item in
                                    createModernAlbumCard(item)
                                        .padding(.horizontal, 20)
                                }
                            case .artists:
                                ForEach(viewModel.artistDisplayItems, id: \.id) { item in
                                    createModernArtistCard(item)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                        .padding(.vertical, 16)
                    }
                    .background(Color(.systemGray6).opacity(0.3))
                    .refreshable {
                        await loadListeningHistory()
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await loadListeningHistory()
            }
        }
        .onChange(of: viewModel.selectedTimePeriod) { newValue in
            viewModel.updateSelectedFilters(timePeriod: newValue)
        }
        .onChange(of: viewModel.selectedContentType) { newValue in
            viewModel.updateSelectedFilters(contentType: newValue)
        }
        .sheet(isPresented: $showDebugView) {
            MusicHistoryDebugView()
        }
    }
    
    private func getContentTypeIcon(_ type: ContentType) -> String {
        switch type {
        case .songs:
            return "music.note"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.circle"
        }
    }
    
    @ViewBuilder
    private func createModernSongCard(_ item: SongDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Album Art
                Group {
                    if let url = URL(string: item.song.albumArtUrl), !item.song.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.song.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 20, weight: .light))
                                        .foregroundColor(.secondary)
                                )
                        }
                    } else {
                        // Placeholder when there's no URL
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.secondary)
                            )
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.song.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.song.artist)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createModernAlbumCard(_ item: AlbumDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Album Art
                Group {
                    if let url = URL(string: item.albumArtUrl), !item.albumArtUrl.isEmpty {
                        CachedAsyncImage(urlString: item.albumArtUrl) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Image(systemName: "opticaldisc")
                                        .font(.system(size: 20, weight: .light))
                                        .foregroundColor(.secondary)
                                )
                        }
                    } else {
                        // Placeholder when there's no URL
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                Image(systemName: "opticaldisc")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.secondary)
                            )
                    }
                }
                .frame(width: 64, height: 64)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.albumName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(item.artistName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func createModernArtistCard(_ item: ArtistDisplayItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Modern Artist Avatar
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color(.systemGray5), Color(.systemGray4)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 60, height: 60)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 24, weight: .light))
                            .foregroundColor(.secondary)
                    )
                
                // Content
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.artistName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Top song: \(item.topSong)")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondary)
                            Text(formatDate(item.lastPlayed))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if !item.sources.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(getSourcesDisplayText(item.sources))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        // Modern play count badge
                        HStack(spacing: 4) {
                            Text("\(item.playCount)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Image(systemName: "person.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [Color.black, Color(.systemGray)]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        )
    }
    
    private func loadListeningHistory() async {
        loadingStateManager.startHistoryLoading()
        
        do {
            print("[DEBUG] ModernListeningHistoryView: Starting loadListeningHistory")
            print("[DEBUG] ModernListeningHistoryView: Current data - Raw: \(viewModel.listeningHistory.count), Processed: \(viewModel.listeningHistoryDisplay.count)")
            
            // Only sync if we don't have much data already
            if viewModel.listeningHistory.count < 50 {
                print("[DEBUG] ModernListeningHistoryView: Quick syncing platforms (low data count)")
                await musicServiceManager.quickSync()
            } else {
                print("[DEBUG] ModernListeningHistoryView: Skipping sync (sufficient data already exists)")
            }
            
            // Always fetch to ensure we have the latest data
            await viewModel.fetchListeningHistory()
            
            print("[DEBUG] ModernListeningHistoryView: After fetch - Raw: \(viewModel.listeningHistory.count), Processed: \(viewModel.listeningHistoryDisplay.count)")
            
            loadingStateManager.stopHistoryLoading()
        } catch {
            print("[DEBUG] ModernListeningHistoryView: Error loading - \(error)")
            loadingStateManager.setError("Failed to load listening history: \(error.localizedDescription)", for: "history")
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let displayFormatter = DateFormatter()
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)
        
        if timeInterval < 60 { // Less than 1 minute
            return "Just now"
        } else if timeInterval < 3600 { // Less than 1 hour
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 { // Less than 1 day
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else if timeInterval < 604800 { // Less than 1 week
            let days = Int(timeInterval / 86400)
            return "\(days)d ago"
        } else {
            displayFormatter.dateStyle = .short
            displayFormatter.timeStyle = .none
            return displayFormatter.string(from: date)
        }
    }
    
    private func getSourceDisplayName(_ source: String) -> String? {
        switch source.lowercased() {
        case "apple_music":
            return "AM"
        case "spotify":
            return "SP"
        default:
            return nil
        }
    }
    
    private func getSourcesDisplayText(_ sources: Set<String>) -> String {
        let sourceEmojis = sources.compactMap { getSourceDisplayName($0) }
        return sourceEmojis.joined(separator: " ")
    }
    
    private func getStatsText() -> String {
        let filteredCount = getDisplayItemsCount()
        let timePeriodText = viewModel.selectedTimePeriod.rawValue.lowercased()
        let contentTypeText = viewModel.selectedContentType.rawValue.lowercased()
        
        return "\(filteredCount) \(contentTypeText) • \(timePeriodText)"
    }
    
    private func getDisplayItemsCount() -> Int {
        switch viewModel.selectedContentType {
        case .songs:
            return viewModel.songDisplayItems.count
        case .albums:
            return viewModel.albumDisplayItems.count
        case .artists:
            return viewModel.artistDisplayItems.count
        }
    }
    
    private func getEmptyStateIcon() -> String {
        switch viewModel.selectedContentType {
        case .songs:
            return "music.note.list"
        case .albums:
            return "opticaldisc"
        case .artists:
            return "person.2"
        }
    }
    
    @ViewBuilder
    private func createSongRowView(_ item: SongDisplayItem) -> some View {
        HStack {
            // Album art or placeholder
            Group {
                if let url = URL(string: item.song.albumArtUrl), !item.song.albumArtUrl.isEmpty {
                    CachedAsyncImage(urlString: item.song.albumArtUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color(.systemGray5)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.8)
                            )
                    }
                } else {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.song.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(item.song.artist)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "play.circle")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private func createAlbumRowView(_ item: AlbumDisplayItem) -> some View {
        HStack {
            // Album art or placeholder
            Group {
                if let url = URL(string: item.albumArtUrl), !item.albumArtUrl.isEmpty {
                    CachedAsyncImage(urlString: item.albumArtUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color(.systemGray5)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.8)
                            )
                    }
                } else {
                    Color(.systemGray5)
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: 50, height: 50)
            .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.albumName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(item.artistName)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "opticaldisc")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
    
    @ViewBuilder
    private func createArtistRowView(_ item: ArtistDisplayItem) -> some View {
        HStack {
            // Artist placeholder
            Circle()
                .fill(Color(.systemGray5))
                .frame(width: 50, height: 50)
                .overlay(
                    Image(systemName: "person.fill")
                        .foregroundColor(.gray)
                        .font(.title2)
                )
            
            VStack(alignment: .leading, spacing: 6) {
                Text(item.artistName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text("Top song: \(item.topSong)")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                HStack {
                    Text("Last played \(formatDate(item.lastPlayed))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.secondary)
                    Spacer()
                    // Play count badge - elegant black and white
                    HStack(spacing: 4) {
                        Image(systemName: "person.circle")
                            .foregroundColor(.primary)
                            .font(.system(size: 12, weight: .medium))
                        Text("\(item.playCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemGray6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(.systemGray4), lineWidth: 0.5)
                    )
                    .cornerRadius(12)
                    
                    if !item.sources.isEmpty {
                        Text(getSourcesDisplayText(item.sources))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray5))
                            .cornerRadius(6)
                    }
                }
            }
            
            Spacer()
        }
    }
} 