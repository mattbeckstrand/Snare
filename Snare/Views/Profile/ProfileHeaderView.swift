import SwiftUI

struct ProfileHeaderView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Binding var activeSheet: ProfileView.ActiveSheet?

    var body: some View {
        VStack(spacing: 24) {
            topBar
            profileInfoSection
        }
    }
    
    private var topBar: some View {
        HStack {
            Text(viewModel.user?.displayName ?? "Profile")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(.black)
            
            Spacer()
            
            HStack(spacing: 16) {
                Button(action: { activeSheet = .followRequests }) {
                    Image(systemName: "bell")
                }
                .buttonStyle(HeaderActionButtonStyle())
                
                Button(action: { activeSheet = .musicHistory }) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
                .buttonStyle(HeaderActionButtonStyle())
                
                Button(action: { activeSheet = .editProfile }) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(HeaderActionButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    private var profileInfoSection: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                profileImage
                
                Spacer()
                
                socialStats
                
                Spacer()
            }
            .padding(.horizontal, 20)
            
            userDetails
        }
    }
    
    private var profileImage: some View {
        AsyncImage(url: URL(string: viewModel.user?.avatarURL ?? "")) { image in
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
    }
    
    private var socialStats: some View {
        HStack(spacing: 40) {
            Button(action: { activeSheet = .followers }) {
                VStack(spacing: 4) {
                    Text("\(viewModel.followerCount)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Followers")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
            }
            
            Button(action: { activeSheet = .following }) {
                VStack(spacing: 4) {
                    Text("\(viewModel.followingCount)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.black)
                    
                    Text("Following")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                }
            }
        }
    }
    
    private var userDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(viewModel.user?.displayName ?? "No name")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.black)
                
                Spacer()
            }
            
            Text(viewModel.user?.bio ?? "No bio available.")
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundColor(.gray)
                .lineLimit(3)
            
            // Website Links
            if let websiteLinks = viewModel.user?.website_links, !websiteLinks.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                    
                    ForEach(websiteLinks.prefix(2), id: \.self) { website in
                        let urlString = website.hasPrefix("http") ? website : "https://\(website)"
                        if let url = URL(string: urlString) {
                            Link(destination: url) {
                                Text(website)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundColor(.blue)
                                    .underline()
                            }
                        } else {
                            Text(website)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundColor(.gray)
                        }
                    }
                    
                    if websiteLinks.count > 2 {
                        Text("+\(websiteLinks.count - 2) more")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.gray)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct HeaderActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 20, weight: .medium))
            .foregroundColor(.black)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
    }
}

