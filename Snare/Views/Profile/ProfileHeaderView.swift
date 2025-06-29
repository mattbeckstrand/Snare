import SwiftUI

struct ProfileHeaderView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var showMusicHistory: Bool
    @Binding var showEditProfile: Bool
    @Binding var showFriendRequests: Bool

    var body: some View {
        VStack(spacing: 24) {
            // Top bar with actions
            HStack {
                Text(authViewModel.user?.username ?? "Profile")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
                
                HStack(spacing: 16) {
                    Button(action: { showFriendRequests = true }) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.black)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: { showMusicHistory = true }) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.black)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: { showEditProfile = true }) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.black)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            
            // Profile info section
            VStack(spacing: 20) {
                // Profile image and basic info
                HStack(spacing: 20) {
                    // Profile image
                    if let avatarUrl = authViewModel.user?.avatar_url, let url = URL(string: avatarUrl) {
                        AsyncImage(url: url) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Circle()
                                .fill(Color.gray.opacity(0.1))
                                .overlay(
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.system(size: 35))
                                        .foregroundColor(.gray.opacity(0.5))
                                )
                        }
                        .frame(width: 90, height: 90)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.black, lineWidth: 2)
                        )
                    } else {
                        Circle()
                            .fill(Color.gray.opacity(0.1))
                            .frame(width: 90, height: 90)
                            .overlay(
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 35))
                                    .foregroundColor(.gray.opacity(0.5))
                            )
                            .overlay(
                                Circle()
                                    .stroke(Color.black, lineWidth: 2)
                            )
                    }
                    
                    Spacer()
                    
                    // Social stats
                    HStack(spacing: 40) {
                        VStack(spacing: 4) {
                            Text("0")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Text("Followers")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundColor(.gray)
                        }
                        
                        VStack(spacing: 4) {
                            Text("0")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(.black)
                            
                            Text("Following")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 20)
                
                // Name, bio, and details
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(authViewModel.user?.name ?? "No name")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(.black)
                        
                        Spacer()
                    }
                    
                    Text(authViewModel.user?.bio ?? "No bio available.")
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .foregroundColor(.gray)
                        .lineLimit(3)
                }
                .padding(.horizontal, 20)
            }
        }
    }
} 