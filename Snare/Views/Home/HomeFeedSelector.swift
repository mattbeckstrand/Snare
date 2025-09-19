import SwiftUI

struct HomeFeedSelector: View {
    @Binding var selectedFeedSegment: Int
    
    var body: some View {
        HStack(spacing: 6) {
            Button(action: { selectedFeedSegment = 1 }) {
                Text("For You")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(selectedFeedSegment == 1 ? .blue : .secondary)
            }
            .buttonStyle(PlainButtonStyle())
            
            Text("/")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            
            Button(action: { selectedFeedSegment = 0 }) {
                Text("Following")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(selectedFeedSegment == 0 ? .blue : .secondary)
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
}


