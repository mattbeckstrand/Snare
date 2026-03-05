import SwiftUI

/// Shared social action bar for feed cards (review, discovery, playlist).
/// Standardises icon sizes, spacing, and colours across all card types.
struct FeedSocialBar: View {
    // Counts
    let commentCount: Int
    let repostCount: Int
    let likeCount: Int

    // States
    let isLiked: Bool
    let isReposted: Bool
    let isLoadingLike: Bool
    let isLoadingRepost: Bool

    // Actions
    let onComment: () -> Void
    let onRepost: () -> Void
    let onLike: () -> Void
    let onShare: () -> Void

    /// Optional callback for tapping the like count (e.g., show likers sheet).
    var onLikeCountTapped: (() -> Void)? = nil

    var iconSize: CGFloat = 14

    var body: some View {
        HStack {
            commentButton
            Spacer()
            repostButton
            Spacer()
            likeButton
            Spacer()
            shareButton
        }
        .foregroundColor(.secondary)
    }

    // MARK: - Buttons

    private var commentButton: some View {
        Button(action: onComment) {
            HStack(spacing: 4) {
                Image(systemName: "message")
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundColor(.secondary)

                if commentCount > 0 {
                    Text("\(commentCount)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var repostButton: some View {
        Button(action: onRepost) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: iconSize, weight: .medium))
                    .foregroundColor(isReposted ? .blue : .secondary)

                if repostCount > 0 {
                    Text("\(repostCount)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isReposted ? .blue : .secondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isReposted)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(isLoadingRepost)
        .allowsHitTesting(!isLoadingRepost)
    }

    private var likeButton: some View {
        Button(action: onLike) {
            HStack(spacing: 4) {
                if isLoadingLike {
                    ProgressView().scaleEffect(0.5)
                } else {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: iconSize, weight: .medium))
                        .foregroundColor(isLiked ? .red : .secondary)
                }

                if likeCount > 0 && !isLoadingLike {
                    if let onLikeCountTapped = onLikeCountTapped {
                        Button(action: onLikeCountTapped) {
                            Text("\(likeCount)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(isLiked ? .red : .secondary)
                                .fixedSize()
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        Text("\(likeCount)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(isLiked ? .red : .secondary)
                            .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .scaleEffect(1.0)
            .animation(.easeInOut(duration: 0.1), value: isLiked)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(isLoadingLike)
        .allowsHitTesting(!isLoadingLike)
    }

    private var shareButton: some View {
        Button(action: onShare) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: iconSize, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
        }
        .buttonStyle(PlainButtonStyle())
    }
}
