import SwiftUI

struct HomeFeedSelector: View {
    @Binding var selectedFeedSegment: Int
    
    var body: some View {
        HStack(spacing: 6) {
            Button(action: { selectedFeedSegment = 1 }) {
                Text("For You")
                    .appTextStyle(.secondary).fontWeight(.semibold)
                    .foregroundColor(selectedFeedSegment == 1 ? .blue : .secondary)
            }
            .buttonStyle(PlainButtonStyle())
            
            Text("/")
                .appTextStyle(.secondary).fontWeight(.semibold)
                .foregroundColor(.secondary)
            
            Button(action: { selectedFeedSegment = 0 }) {
                Text("Following")
                    .appTextStyle(.secondary).fontWeight(.semibold)
                    .foregroundColor(selectedFeedSegment == 0 ? .blue : .secondary)
            }
            .buttonStyle(PlainButtonStyle())
            
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}
