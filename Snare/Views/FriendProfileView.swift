import SwiftUI

struct FriendProfileView: View {
    let userID: UUID
    
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "person.circle")
                .resizable()
                .frame(width: 100, height: 100)
                .foregroundColor(.gray)
            Text("Friend Profile")
                .font(.title)
                .fontWeight(.bold)
            Text("User ID: \(userID.uuidString)")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding()
        .navigationTitle("Friend Profile")
    }
}

#Preview {
    FriendProfileView(userID: UUID())
} 