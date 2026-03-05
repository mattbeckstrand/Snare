import Foundation
import Combine

// MARK: - Search

extension ProfileViewModel {

    func setupSearchDebouncing() {
        $songSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performSongSearch(query: text)
            }.store(in: &cancellables)
        $albumSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performAlbumSearch(query: text)
            }.store(in: &cancellables)
        $artistSearchText
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                self?.performArtistSearch(query: text)
            }.store(in: &cancellables)
    }

    func searchArtists(query: String) async throws -> [String] {
        // Always use SpotifyService for global search
        let results = try await SpotifyService.shared.searchArtists(query: query)
        return results.map { $0.name }
    }

    func searchSongs(query: String) async throws -> [Song] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchSongs(query: query)
    }

    func searchAlbums(query: String) async throws -> [Album] {
        // Always use SpotifyService for global search
        return try await SpotifyService.shared.searchAlbums(query: query)
    }

    func performSongSearch(query: String) {
        songSearchTask?.cancel()
        guard !query.isEmpty else { debouncedSongResults = []; searchError = nil; return }
        isSearchingSongs = true
        searchError = nil
        songSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchSongs(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedSongResults = results
                        self?.isSearchingSongs = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedSongResults = []
                    self?.isSearchingSongs = false
                    self?.searchError = errorMessage
                }
            }
        }
    }

    func performAlbumSearch(query: String) {
        albumSearchTask?.cancel()
        guard !query.isEmpty else { debouncedAlbumResults = []; searchError = nil; return }
        isSearchingAlbums = true
        searchError = nil
        albumSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchAlbums(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedAlbumResults = results
                        self?.isSearchingAlbums = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedAlbumResults = []
                    self?.isSearchingAlbums = false
                    self?.searchError = errorMessage
                }
            }
        }
    }

    func performArtistSearch(query: String) {
        artistSearchTask?.cancel()
        guard !query.isEmpty else { debouncedArtistResults = []; searchError = nil; return }
        isSearchingArtists = true
        searchError = nil
        artistSearchTask = Task { [weak self] in
            do {
                let results = try await self?.searchArtists(query: query) ?? []
                if !Task.isCancelled {
                    await MainActor.run {
                        self?.debouncedArtistResults = results
                        self?.isSearchingArtists = false
                        self?.searchError = nil
                    }
                }
            } catch {
                let errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self?.debouncedArtistResults = []
                    self?.isSearchingArtists = false
                    self?.searchError = errorMessage
                }
            }
        }
    }
}
