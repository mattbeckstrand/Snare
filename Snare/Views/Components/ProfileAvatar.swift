import SwiftUI

struct ProfileAvatar: View {
    let avatarUrl: String?
    let size: CGFloat
    let borderWidth: CGFloat
    let borderColor: Color
    @State private var imageLoadFailed = false
    
    init(
        avatarUrl: String?, 
        size: CGFloat = 56,
        borderWidth: CGFloat = 0,
        borderColor: Color = .clear
    ) {
        self.avatarUrl = avatarUrl
        self.size = size
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        
        if let url = avatarUrl {
            print("🎭 ProfileAvatar created for URL: \(url)")
        }
    }
    
    var body: some View {
        Group {
            if let avatarUrl = avatarUrl, !avatarUrl.isEmpty, !imageLoadFailed {
                CachedAsyncImage(urlString: avatarUrl) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(borderColor, lineWidth: borderWidth)
                        )
                } placeholder: {
                    ZStack {
                        Circle()
                            .fill(Color(.systemGray6))
                            .frame(width: size, height: size)
                        
                        // Show a subtle loading indicator
                        ProgressView()
                            .scaleEffect(0.6)
                            .progressViewStyle(CircularProgressViewStyle(tint: .gray))
                    }
                    .overlay(
                        Circle()
                            .stroke(borderColor, lineWidth: borderWidth)
                    )
                }
            } else {
                avatarPlaceholder
            }
        }
        .onChange(of: avatarUrl) { newUrl in
            // Reset failed state when URL changes
            imageLoadFailed = false
            if let url = newUrl {
                print("🔄 ProfileAvatar URL changed to: \(url)")
            }
        }
    }
    
    private var avatarPlaceholder: some View {
        Circle()
            .fill(Color(.systemGray6))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.4))
                    .foregroundColor(.gray)
            )
            .overlay(
                Circle()
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }
}

// Convenience initializers for common sizes
extension ProfileAvatar {
    static func small(avatarUrl: String?) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 40)
    }
    
    static func medium(avatarUrl: String?) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 56)
    }
    
    static func large(avatarUrl: String?) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 90, borderWidth: 2, borderColor: .black)
    }
    
    static func extraLarge(avatarUrl: String?) -> ProfileAvatar {
        ProfileAvatar(avatarUrl: avatarUrl, size: 120, borderWidth: 2, borderColor: .black)
    }
} 