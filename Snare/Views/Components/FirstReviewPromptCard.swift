import SwiftUI

struct FirstReviewPromptCard: View {
    var onStartReview: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Write your first review")
                    .font(.headline)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .foregroundColor(.secondary)
                        .padding(8)
                }
                .accessibilityLabel("Dismiss tutorial")
            }

            Text("Tell your friends what you think about music you love. Tap below to get started!")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button(action: onStartReview) {
                Text("Write a Review")
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemBackground))
        )
        .padding(.horizontal, 16)
    }
}

struct FirstReviewPromptCard_Previews: PreviewProvider {
    static var previews: some View {
        FirstReviewPromptCard(onStartReview: {}, onDismiss: {})
            .padding()
            .previewLayout(.sizeThatFits)
    }
}