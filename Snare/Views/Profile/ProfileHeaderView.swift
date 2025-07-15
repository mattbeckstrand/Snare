import SwiftUI

struct ProfileHeaderView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var activeSheet: ProfileView.ActiveSheet?
    
    // Debug flag - set this to true to see cache debug info
    private let showCacheDebug = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Profile image and name/username - Twitter style layout
            HStack(alignment: .top, spacing: 16) {
                // Profile image
                profileImage
                    .frame(width: 72, height: 72)
                    .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 2) {
                    // Display name and username with share button
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.user?.displayName ?? (viewModel.isLoading ? "Loading..." : "No name"))
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.black)
                                .redacted(reason: viewModel.isLoading ? .placeholder : [])
                            
                            if let username = viewModel.user?.username {
                                Text("@\(username)")
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundColor(.gray)
                            }
                        }
                        
                        Spacer()
                        
                        // Share profile button
                        Button(action: {
                            shareProfile()
                        }) {
                            Text("Share Profile")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(Color(.systemGray6))
                                )
                        }
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            
            // Bio and website links - below profile pic, left aligned
            VStack(alignment: .leading, spacing: 8) {
                // Bio
                if let bio = viewModel.user?.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                } else if viewModel.isLoading {
                    Text("Loading bio information...")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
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
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .font(.system(size: 15, weight: .regular))
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .font(.system(size: 15, weight: .regular))
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }
                
                // Followers and Following counts - below website link
                HStack(spacing: 24) {
                    Button(action: { activeSheet = .followers }) {
                        VStack(spacing: 2) {
                            Text("\(viewModel.followerCount)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.black)
                            Text("followers")
                                .font(.system(size: 12, weight: .regular))
                                .foregroundColor(.gray)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: { activeSheet = .following }) {
                        VStack(spacing: 2) {
                            Text("\(viewModel.followingCount)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.black)
                            Text("following")
                                .font(.system(size: 12, weight: .regular))
                                .foregroundColor(.gray)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            
            // Debug view (if enabled)
            if showCacheDebug {
                debugView
            }
        }
        .onAppear {
            // Fetch platform connections when view appears
            Task {
                await viewModel.fetchPlatformConnections()
            }
        }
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
        
        // Debug: Print the platforms found
        print("Connected platforms found: \(platforms)")
        print("Total platform connections: \(viewModel.platformConnections.count)")
        
        return platforms
    }
    
    private func shareProfile() {
        guard let username = viewModel.user?.username else { return }
        
        let profileUrl = "https://snare.app/profile/\(username)"
        let shareText = "Check out @\(username)'s music profile on Snare!"
        
        let activityVC = UIActivityViewController(
            activityItems: [shareText, profileUrl],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
    
    // MARK: - Debug View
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
            
            HStack {
                Button("Test Cache") {
                    if let url = viewModel.user?.avatarURL {
                        let cached = ImageCacheService.shared.getImage(from: url)
                    }
                }
                .font(.caption2)
                .padding(4)
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(4)
                
                Button("Clear Cache") {
                    ImageCacheService.shared.clearCache()
                }
                .font(.caption2)
                .padding(4)
                .background(Color.red)
                .foregroundColor(.white)
                .cornerRadius(4)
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
                Text(viewModel.user?.displayName ?? (viewModel.isLoading ? "Loading..." : "No name"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black)
                    .redacted(reason: viewModel.isLoading ? .placeholder : [])
                Spacer()
            }
            .padding(.horizontal, 20)
            
            // Bio section
            if let bio = viewModel.user?.bio, !bio.isEmpty {
                HStack {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                    Spacer()
                }
                .padding(.horizontal, 20)
            } else if viewModel.isLoading {
                // Show placeholder bio while loading
                HStack {
                    Text("Loading bio information...")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.black)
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
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(.blue)
                                        Text(displayText)
                                            .font(.system(size: 15, weight: .regular))
                                            .foregroundColor(.blue)
                                    }
                                }
                            } else {
                                HStack(spacing: 4) {
                                    Image(systemName: "link")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.blue)
                                    Text(displayText)
                                        .font(.system(size: 15, weight: .regular))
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



