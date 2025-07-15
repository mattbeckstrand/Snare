import SwiftUI

struct SectionHeaderView: View {
    let title: String
    var onSeeAll: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            Spacer()
            if let onSeeAll = onSeeAll {
                Button(action: onSeeAll) {
                    Text("See All")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 20)
    }
}

struct SectionHeaderView_Previews: PreviewProvider {
    static var previews: some View {
        SectionHeaderView(title: "Tastemakers", onSeeAll: {})
            .previewLayout(.sizeThatFits)
            .padding()
            .background(Color(.systemBackground))
    }
} 