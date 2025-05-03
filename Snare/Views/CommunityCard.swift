import SwiftUI

struct CommunityCard: View {
    let community: Community
    
    private var systemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.systemBackground)
        #else
        return Color(.windowBackgroundColor)
        #endif
    }
    
    private var secondarySystemBackground: Color {
        #if canImport(UIKit)
        return Color(UIColor.secondarySystemBackground)
        #else
        return Color(.controlBackgroundColor)
        #endif
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let imageUrl = community.imageUrl {
                AsyncImage(url: URL(string: imageUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 120)
                        .clipped()
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 120)
                }
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text(community.name)
                    .font(.headline)
                    .lineLimit(1)
                
                Text(community.description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                
                HStack {
                    Label("\(community.memberCount) members", systemImage: "person.3")
                    Spacer()
                    Label(community.type.rawValue.capitalized, systemImage: "tag")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .background(secondarySystemBackground)
        .cornerRadius(12)
        .shadow(radius: 2)
    }
} 