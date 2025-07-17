import SwiftUI

struct SectionHeaderView: View {
    let title: String
    var onSeeAll: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .appTextStyle(.sectionTitle)
                .appForeground(AppColors.primary)
            Spacer()
            if let onSeeAll = onSeeAll {
                Button(action: onSeeAll) {
                    Text("See All")
                        .appTextStyle(.secondary)
                        .appForeground(AppColors.accent)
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