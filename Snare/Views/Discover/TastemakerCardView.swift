
import SwiftUI

struct TastemakerCardView: View {
    let tastemaker: Tastemaker
    @State private var songToPreview: Song?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .top, spacing: 12) {
                ProfileAvatar.medium(avatarUrl: tastemaker.profile.avatar_url)

                VStack(alignment: .leading, spacing: 8) {
                    // Name with badges
                    HStack(alignment: .center, spacing: 4) {
                        Text(tastemaker.profile.displayName ?? tastemaker.profile.username ?? "Tastemaker")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.blue)

                        // Crown badge removed per new design
                    }

                    // Optional bio / tagline
                    if let bio = tastemaker.profile.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(.gray.opacity(0.8))
                            .lineLimit(1)
                    }

                    // Followers
                    Text("\(formattedFollowerCount) followers")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }

                Spacer(minLength: 0)

                // Follow button
                Button(action: {
                    // Follow action
                }) {
                    Text("Follow")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.purple)
                        .cornerRadius(18)
                }
            }
            
            // Now Playing
            if let song = tastemaker.lastListenedSong {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text("Now Playing")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.green)
                    }
                    
                    HStack(spacing: 12) {
                        MusicArtworkView(song: song)
                            .frame(width: 48, height: 48)
                            .cornerRadius(8)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title.prefix(25))
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                            Text(song.artist)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                        Button(action: {
                            songToPreview = song
                        }) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.purple)
                        }
                    }
                }
                .padding(6)
                .background(Color.white.opacity(0.04))
                .cornerRadius(12)
                .padding(.bottom, 2)
            }

            // Latest Pick
            if let discovery = tastemaker.latestDiscovery {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .foregroundColor(.purple)
                        Text("Latest Pick")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.purple)
                        Text(discovery.createdAt.timeAgoDisplay())
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.gray)

                    }

                    HStack(spacing: 12) {
                        if let discoverySong = discovery.toSong() {
                            MusicArtworkView(song: discoverySong)
                                .frame(width: 40, height: 40)
                                .cornerRadius(6)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(discovery.title?.prefix(25) ?? "Unknown")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                            Text(discovery.artist ?? "Unknown")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                    }
                }
            }
        }
        .padding(16)
        .background(Color(red: 0.1, green: 0.1, blue: 0.16))
        .cornerRadius(20)
        .frame(width: 280)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.05), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 3)
        .sheet(isPresented: .constant(songToPreview != nil)) {
            if let song = songToPreview {
                SongPreviewModal(
                    song: song,
                    isOwner: false,
                    isPresented: .constant(true),
                    onAddReview: { songToPreview = nil },
                    onViewDetails: { songToPreview = nil },
                    onShare: { songToPreview = nil },
                    onAddToFavorites: { songToPreview = nil }
                )
                .onDisappear {
                    songToPreview = nil
                }
            }
        }
    }

    // MARK: - Helpers

    private var formattedFollowerCount: String {
        let count = tastemaker.profile.followerCount ?? 0
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fk", Double(count) / 1_000)
        } else {
            return String(count)
        }
    }

    // rating helper removed – no longer needed
}

struct TastemakerCardView_Previews: PreviewProvider {
    static var previews: some View {
        TastemakerCardView(tastemaker: Tastemaker(profile: Profile(id: "1", username: "taylorswift", display_name: "Taylor Swift", avatar_url: nil, bio: nil, created_at: nil, theme_preference: nil, notification_settings: nil, privacy_settings: nil, website_links: nil, name: "Taylor Swift", provider: nil, password: nil, tastemaker: true), lastListenedSong: nil, latestDiscovery: nil))
            .previewLayout(.sizeThatFits)
    }
} 
