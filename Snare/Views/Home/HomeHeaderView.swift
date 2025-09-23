import SwiftUI

struct HomeHeaderView: View {
    let messagesUnreadCount: Int
    let onTapMessages: () -> Void
    let onTapSupport: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Snare")
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .foregroundColor(.primary)
                    .accessibilityLabel("Anthology")

                Spacer()
                
                // Support button (left of DM)
                Button(action: { onTapSupport() }) {
                    Image(systemName: "lightbulb")
                        .font(.title2)
                        .foregroundColor(.primary)
                }
                .padding(.trailing, 8)

                Button(action: { onTapMessages() }) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "paperplane")
                            .font(.title2)
                            .foregroundColor(.primary)
                        if messagesUnreadCount > 0 {
                            Text(messagesUnreadCount > 99 ? "99+" : "\(messagesUnreadCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.vertical, 2)
                                .padding(.horizontal, 4)
                                .background(
                                    Capsule().fill(Color.red)
                                )
                                .offset(x: 8, y: -8)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 0)
            .background(AppColors.background)
        }
    }
}


