import SwiftUI

// MARK: - Profile Header Buttons (extracted from ProfileView)

extension ProfileView {

    var headerButtons: some View {
        HStack {
            Spacer()
            HStack(spacing: 12) {
                Button(action: {
                    NotificationCenter.default.post(name: NSNotification.Name("ShowNotifications"), object: nil)
                }) {
                    ZStack {
                        Image(systemName: "bell")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.primary)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(Color(.systemGray6))
                            )

                        // Notification badge (red dot)
                        if notificationService.unreadCount > 0 {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                                .offset(x: 12, y: -12)
                                .onAppear {
                                }
                        }
                    }
                }

                Button(action: {
                    activeSheet = .editProfile
                }) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.primary)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color(.systemGray6))
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
}
