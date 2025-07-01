import SwiftUI

struct ProfileHeaderView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var activeSheet: ProfileView.ActiveSheet?
    
    // Debug flag - set this to true to see cache debug info
    private let showCacheDebug = false

    var body: some View {
        VStack(spacing: 0) {
            // Debug info (remove this later)
            if showCacheDebug {
                debugView
            }
            
            // Main profile section - Instagram style
            VStack(spacing: 16) {
                // Top row: Profile pic + stats
                HStack(alignment: .center, spacing: 0) {
                    // Left side: Profile image and name
                    VStack(spacing: 8) {
                        profileImage
                        
                        Text(viewModel.user?.displayName ?? (viewModel.isLoading ? "Loading..." : "No name"))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                            .redacted(reason: viewModel.isLoading ? .placeholder : [])
                    }
                    .frame(width: 100)
                    
                    Spacer()
                    
                    // Right side: Stats (Instagram style horizontal layout)
                    HStack(spacing: 32) {
                        VStack(spacing: 4) {
                            Text(viewModel.isLoading ? "0" : "\(viewModel.followingCount)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                                .redacted(reason: viewModel.isLoading ? .placeholder : [])
                            
                            Button(action: { activeSheet = .following }) {
                                Text("following")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
                            .disabled(viewModel.isLoading)
                        }
                        
                        VStack(spacing: 4) {
                            Text(viewModel.isLoading ? "0" : "\(viewModel.followerCount)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                                .redacted(reason: viewModel.isLoading ? .placeholder : [])
                            
                            Button(action: { activeSheet = .followers }) {
                                Text("followers")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
                            .disabled(viewModel.isLoading)
                        }
                    }
                    .padding(.trailing, 8)
                }
                .padding(.horizontal, 20)
                
                // Action buttons row (Instagram style)
                HStack(spacing: 12) {
                    Button(action: { activeSheet = .editProfile }) {
                        HStack(spacing: 6) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 14, weight: .medium))
                            Text("Edit Profile")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                    }
                    .disabled(viewModel.isLoading)
                    
                    Button(action: { activeSheet = .musicHistory }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 14, weight: .medium))
                            Text("Stats")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                    }
                    .disabled(viewModel.isLoading)
                    
                    Button(action: { activeSheet = .followRequests }) {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.black)
                            .frame(width: 32, height: 32)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .disabled(viewModel.isLoading)
                }
                .padding(.horizontal, 20)
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
            
            // Bio and links section (full width like Instagram)
            bioAndLinksSection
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
                        print("🧪 Manual cache test: \(cached != nil ? "HIT" : "MISS")")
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
        VStack(alignment: .leading, spacing: 0) {
            if let bio = viewModel.user?.bio, !bio.isEmpty {
                HStack {
                    Text(bio)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundColor(.black)
                        .lineLimit(nil)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(2)
                        .redacted(reason: viewModel.isLoading ? .placeholder : [])
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, bio.isEmpty ? 0 : 8)
            } else if viewModel.isLoading {
                // Show placeholder bio while loading
                HStack {
                    Text("Loading bio information...")
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundColor(.black)
                        .redacted(reason: .placeholder)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            
            // Website links (Instagram style)
            if let websiteLinks = viewModel.user?.website_links, !websiteLinks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(websiteLinks.prefix(2), id: \.self) { website in
                        HStack {
                            let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                            if let url = URL(string: urlString) {
                                Link(destination: url) {
                                    Text(website)
                                        .font(.system(size: 15, weight: .regular, design: .rounded))
                                        .foregroundColor(.blue)
                                        .underline()
                                }
                            } else {
                                Text(website)
                                    .font(.system(size: 15, weight: .regular, design: .rounded))
                                    .foregroundColor(.blue)
                                    .underline()
                            }
                            Spacer()
                        }
                    }
                    
                    if websiteLinks.count > 2 {
                        HStack {
                            Text("and \(websiteLinks.count - 2) more")
                                .font(.system(size: 15, weight: .regular, design: .rounded))
                                .foregroundColor(.gray)
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 20)
    }
    
    private var profileImage: some View {
        Group {
            if viewModel.isLoading && viewModel.user == nil {
                // Show loading placeholder
                Circle()
                    .fill(Color(.systemGray6))
                    .frame(width: 90, height: 90)
                    .overlay(
                        ProgressView()
                            .scaleEffect(0.8)
                            .progressViewStyle(CircularProgressViewStyle(tint: .gray))
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.black, lineWidth: 2)
                    )
            } else {
                ProfileAvatar.large(avatarUrl: viewModel.user?.avatarURL)
            }
        }
    }
}



