import SwiftUI

struct ProfileHeaderView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var activeSheet: ProfileView.ActiveSheet?

    var body: some View {
        VStack(spacing: 0) {
            // Main profile section - Instagram style
            VStack(spacing: 16) {
                // Top row: Profile pic + stats
                HStack(alignment: .center, spacing: 0) {
                    // Left side: Profile image and name
                    VStack(spacing: 8) {
                        profileImage
                        
                        Text(viewModel.user?.displayName ?? "No name")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(.black)
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: 100)
                    
                    Spacer()
                    
                    // Right side: Stats (Instagram style horizontal layout)
                    HStack(spacing: 32) {
                        VStack(spacing: 4) {
                            Text("\(viewModel.followingCount)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Button(action: { activeSheet = .following }) {
                                Text("following")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
                        }
                        
                        VStack(spacing: 4) {
                            Text("\(viewModel.followerCount)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Button(action: { activeSheet = .followers }) {
                                Text("followers")
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundColor(.gray)
                            }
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
                    
                    Button(action: { activeSheet = .followRequests }) {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.black)
                            .frame(width: 32, height: 32)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
            
            // Bio and links section (full width like Instagram)
            bioAndLinksSection
        }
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
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, bio.isEmpty ? 0 : 8)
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
        if viewModel.user != nil {
            ProfileAvatar.large(avatarUrl: viewModel.user?.avatarURL)
        } else {
            // Show placeholder while loading
            ProfileAvatar.large(avatarUrl: nil)
        }
    }
}



