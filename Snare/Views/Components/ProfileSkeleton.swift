import SwiftUI

/// Skeleton placeholder shown while profile data loads.
/// Used in both ProfileView and UserProfileView.
struct ProfileSkeleton: View {
    var body: some View {
        VStack(spacing: 20) {
            // Avatar + name
            VStack(spacing: 10) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 80, height: 80)
                    .shimmer()
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 120, height: 18)
                    .shimmer()
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 80, height: 14)
                    .shimmer()
            }

            // Stats row
            HStack(spacing: 24) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 36, height: 18)
                            .shimmer()
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 60, height: 12)
                            .shimmer()
                    }
                }
            }

            // Tab bar skeleton
            HStack(spacing: 16) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.25))
                        .frame(width: 70, height: 14)
                        .shimmer()
                }
            }

            // Content rows
            VStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in
                    TopSongRowSkeleton()
                }
            }
            .padding(.horizontal, 20)

            Spacer()
        }
        .padding(.top, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
