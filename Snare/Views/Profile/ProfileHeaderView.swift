import SwiftUI

struct ProfileHeaderView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var activeSheet: ProfileView.ActiveSheet?
    
    // Cache debug info flag
    private let showCacheDebug = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image - now uses the cached ProfileAvatar
                ProfileAvatar(avatarUrl: viewModel.user?.avatarURL, size: 72, enablePreview: true, allowEdit: true)
                    .environmentObject(viewModel)
                    .environmentObject(authViewModel)
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.user?.displayName ?? (viewModel.user == nil ? "Loading..." : "No name"))
                            .appTextStyle(.sectionTitle)
                            .appForeground(AppColors.primary)
                            .redacted(reason: viewModel.user == nil ? .placeholder : [])
                        
                        if let username = viewModel.user?.username {
                            Text("@\(username)")
                                .appTextStyle(.secondary)
                                .foregroundColor(.gray)
                        }
                    }
                }
                
                Spacer()
                
                // Share profile button - positioned to align with settings button
                Button(action: {
                    shareProfile()
                }) {
                    Text("Share Profile")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemGray6))
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 4) {
                // Bio
                if let bio = viewModel.user?.bio, !bio.isEmpty {
                    Text(bio)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.user == nil ? .placeholder : [])
                } else if viewModel.user == nil {
                    Text("Loading bio information...")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .redacted(reason: .placeholder)
                }
                
                // Website links
                if let websiteLinks = viewModel.user?.website_links, !websiteLinks.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(websiteLinks.prefix(1), id: \.self) { website in
                            let displayText = website.hasPrefix("http") ? 
                                String(website.dropFirst(website.hasPrefix("https://") ? 8 : 7)) : website
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "link")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .appTextStyle(.secondary)
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .appTextStyle(.caption)
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }
                
                // Ratings histogram (between bio and followers/following)
                if ratingsSummary.totalRatings > 0 {
                    RatingHistogramView(
                        averageRating: ratingsSummary.average,
                        totalRatings: ratingsSummary.totalRatings,
                        ratingDistribution: ratingsSummary.distribution
                    )
                    .padding(.top, 8)
                }


            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            
            // Cache debug view (if enabled)
            if showCacheDebug {
                debugView
            }
        }
        .onAppear {
            // Refresh profile & platform connections whenever header appears
            Task {
                await viewModel.fetchUserProfile()
                await viewModel.fetchPlatformConnections()
            }
        }
    }
    
    // MARK: - Ratings Summary
    private var ratingsSummary: (average: Double, totalRatings: Int, distribution: [Double: Int]) {
        let ratings: [Double] = viewModel.userFavorites.compactMap { $0.rating }.filter { $0 > 0 }
        let total = ratings.count
        guard total > 0 else { return (0, 0, [:]) }

        let average = ratings.reduce(0, +) / Double(total)
        var distribution: [Double: Int] = [:]
        for value in ratings {
            var bucket = (value * 2.0).rounded() / 2.0
            if bucket < 0.5 { bucket = 0.5 }
            if bucket > 5.0 { bucket = 5.0 }
            distribution[bucket, default: 0] += 1
        }
        for step in stride(from: 0.5, through: 5.0, by: 0.5) {
            if distribution[step] == nil { distribution[step] = 0 }
        }
        return (average, total, distribution)
    }


    
    // MARK: - Helper Methods
    private func getConnectedPlatforms() -> [String] {
        var platforms: [String] = []
        
        // Check platform connections from the view model
        for connection in viewModel.platformConnections {
            if connection.isActive {
                if let platform = connection.platform {
                    platforms.append(platform.name)
                } else {
                    // Fallback based on platform ID if platform object is not loaded
                    if connection.platformId.uuidString == "b715612c-4085-45a6-9894-83c77448d6e5" {
                        platforms.append("Spotify")
                    } else if connection.platformId.uuidString == "245d86e8-4d9a-4e6b-8c6c-551b3830f4af" {
                        platforms.append("Apple Music")
                    }
                }
            }
        }
        
                    // Print the platforms found
        
        return platforms
    }
    
    private func shareProfile() {
        guard let userId = viewModel.user?.id else { return }
        
        let profileUrl = "https://snaremusic.app/user/\(userId)"
        let shareText = "Check out @\(viewModel.user?.username ?? "this user")'s music profile on Snare!"
        
        let activityVC = UIActivityViewController(
            activityItems: [shareText, profileUrl],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
    
    // MARK: - Cache Debug View
    private var debugView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("🐛 CACHE DEBUG (remove this later)")
                .font(.caption)
                .foregroundColor(.red)
            
            if let avatarUrl = viewModel.user?.avatarURL {
                Text("Avatar URL: \(String(avatarUrl.suffix(30)))")
                    .font(.caption2)
                    .foregroundColor(.blue)
            } else {
                Text("No avatar URL available")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
            

        }
        .padding(8)
        .background(Color.yellow.opacity(0.1))
        .cornerRadius(8)
        .padding(.horizontal)
    }
    
    private var bioAndLinksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Name section (left-aligned)
            HStack {
                Text(viewModel.user?.displayName ?? (viewModel.user == nil ? "Loading..." : "No name"))
                    .appTextStyle(.body)
                    .appForeground(AppColors.primary)
                    .redacted(reason: viewModel.user == nil ? .placeholder : [])
                Spacer()
            }
            .padding(.horizontal, 20)
            
            // Bio section
            if let bio = viewModel.user?.bio, !bio.isEmpty {
                HStack {
                    Text(bio)
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.user == nil ? .placeholder : [])
                    Spacer()
                }
                .padding(.horizontal, 20)
            } else if viewModel.user == nil {
                // Show placeholder bio while loading
                HStack {
                    Text("Loading bio information...")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.primary)
                        .redacted(reason: .placeholder)
                    Spacer()
                }
                .padding(.horizontal, 20)
            }
            
            // Website links section (reduced spacing)
            if let websiteLinks = viewModel.user?.website_links, !websiteLinks.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(websiteLinks.prefix(3), id: \.self) { website in
                        HStack {
                            let displayText = website.hasPrefix("http") ? 
                                String(website.dropFirst(website.hasPrefix("https://") ? 8 : 7)) : website
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "link")
                                            .appTextStyle(.caption)
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .appTextStyle(.secondary)
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .appTextStyle(.caption)
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .appTextStyle(.secondary)
                                        .foregroundColor(.blue)
                                }
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
        }
    }
    
    // MARK: - Profile Image
    private var profileImage: some View {
        Group {
            if let avatarURLString = viewModel.user?.avatarURL,
               let avatarURL = URL(string: avatarURLString) {
                AsyncImage(url: avatarURL) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 72, height: 72)
                            .background(Color(.systemGray6))
                            .clipShape(Circle())
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                    case .failure:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    @unknown default:
                        Image(systemName: "person.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.gray)
                            .frame(width: 72, height: 72)
                    }
                }
            } else {
                Image(systemName: "person.circle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(.gray)
                    .frame(width: 72, height: 72)
            }
        }
    }
}



