import SwiftUI

struct NewSongDetailView: View {
    let song: Song
    @State private var userRating: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 1. Hero Image
                MusicArtworkView(song: song)
                    .aspectRatio(contentMode: .fit)
                    .clipped()

                // 2. Header Info
                VStack(alignment: .leading, spacing: 8) {
                    Text(song.title)
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    HStack {
                        Text(song.artist)
                            .font(.headline)
                        Text("•")
                        Text(song.album)
                            .font(.headline)
                    }

                    if let releaseDate = song.releaseDate {
                        Text("Released: \(releaseDate, formatter: itemFormatter)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal)

                // 3. Action Buttons (Trailer/Preview)
                HStack(spacing: 16) {
                    if let previewUrl = song.previewUrl, let url = URL(string: previewUrl) {
                        Button(action: {
                            // Play preview
                        }) {
                            Label("Play Preview", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Text(formatDuration(song.duration))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal)

                // 4. Description
                VStack(alignment: .leading, spacing: 8) {
                    Text("About This Song")
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("This is a placeholder for the song description. More details about the song's background, production, and meaning would go here.")
                        .font(.body)
                }
                .padding(.horizontal)

                // 5. Ratings Section
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ratings")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    RatingsView() // Using hardcoded data for now
                    
                    Divider()
                    
                    VStack(spacing: 8) {
                        Text("Your Rating")
                            .font(.headline)
                        StarRatingView(
                            rating: $userRating,
                            onRatingChanged: { newRating in
                                print("New rating: \(newRating)")
                                // Add logic to save the rating
                            },
                            size: 32
                        )
                    }
                    .frame(maxWidth: .infinity)

                }
                .padding(.horizontal)
                
                // 6. Stats Boxes
                HStack(spacing: 16) {
                    StatBox(value: "374k", label: "Members")
                    StatBox(value: "160k", label: "Reviews")
                    StatBox(value: "74k", label: "Lists")
                }
                .padding(.horizontal)


                // 7. Related News
                VStack(alignment: .leading, spacing: 8) {
                    Text("Related News")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("Placeholder for related news articles.")
                        .font(.body)
                        .foregroundColor(.secondary)

                }
                .padding(.horizontal)
            }
        }
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .ignoresSafeArea(edges: .top)
    }
    
    private func formatDuration(_ duration: Double) -> String {
        let totalSeconds = Int(duration / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

struct RatingsView: View {
    // Hardcoded data for preview, representing distribution for 5 stars
    let ratingsDistribution: [Double] = [0.1, 0.15, 0.25, 0.4, 0.9]
    let averageRating: Double = 3.8
    let totalRatings: Int = 12345
    
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading) {
                Text(String(format: "%.1f", averageRating))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                
                Text("out of 5")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Bar chart
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<5) { index in
                    VStack(spacing: 4) {
                        Rectangle()
                            .fill(Color.accentColor.opacity(0.6))
                            .frame(height: ratingsDistribution[index] * 60)
                            .cornerRadius(4)
                        Image(systemName: "\(index + 1).star.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .frame(height: 80)

            VStack(alignment: .leading) {
                 Text("\(totalRatings) ratings")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

private let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    return formatter
}()

struct StatBox: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack {
            Text(value)
                .font(.title)
                .fontWeight(.bold)
            Text(label)
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

#if DEBUG
struct NewSongDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            NewSongDetailView(song: Song(
                id: UUID(),
                title: "Test Song",
                artist: "Test Artist",
                album: "Test Album",
                albumArtUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music116/v4/a7/94/a4/a794a464-9a33-6906-8968-358177435875/196589921191.jpg/1000x1000bb.jpg",
                duration: 210000,
                genre: "Pop",
                releaseDate: Date(),
                createdAt: Date(),
                spotifyId: nil,
                appleMusicId: nil,
                previewUrl: "https://example.com/preview.mp3",
                externalUrls: nil,
                playedAt: nil
            ))
        }
    }
}
#endif 