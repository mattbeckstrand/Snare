import SwiftUI

struct ArtistSearchSheet: View {
    @Binding var selectedArtist: Artist?
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var isSearching: Bool = false
    @State private var results: [Artist] = []
    private let musicServiceManager = MusicServiceManager.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                Divider()
                content
            }
            .navigationTitle("Select Artist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.gray)
            TextField("Search artists…", text: $searchText)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .onChange(of: searchText) { newValue in
                    Task { await performSearch(query: newValue) }
                }
            if !searchText.isEmpty {
                Button(action: { searchText = ""; results = [] }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding()
    }

    @ViewBuilder private var content: some View {
        if isSearching {
            VStack { Spacer(); ProgressView("Searching…"); Spacer() }
        } else if results.isEmpty && !searchText.isEmpty {
            VStack(spacing: 8) {
                Text("No artists found").foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(results, id: \.id) { artist in
                Button(action: {
                    selectedArtist = artist
                    dismiss()
                }) {
                    HStack(spacing: 12) {
                        AsyncImage(url: URL(string: artist.artworkURL ?? "")) { image in
                            image.resizable().aspectRatio(contentMode: .fill)
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(.systemGray5))
                                .overlay(Image(systemName: "person.crop.square").foregroundColor(.gray).font(.caption))
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(artist.name)
                                .font(.body)
                                .fontWeight(.medium)
                                .lineLimit(1)
                            if let genres = artist.genres, !genres.isEmpty {
                                Text(genres.prefix(2).joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text("ARTIST")
                            .font(.caption2.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange))
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.vertical, 4)
            }
            .listStyle(PlainListStyle())
        }
    }

    private func performSearch(query: String) async {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            await MainActor.run { self.results = []; self.isSearching = false }
            return
        }
        await MainActor.run { self.isSearching = true }
        do {
            let artists = try await musicServiceManager.searchArtists(query: query)
            await MainActor.run {
                self.results = artists
                self.isSearching = false
            }
        } catch {
            await MainActor.run {
                self.results = []
                self.isSearching = false
            }
        }
    }
}

#Preview {
    ArtistSearchSheet(selectedArtist: .constant(nil))
}


