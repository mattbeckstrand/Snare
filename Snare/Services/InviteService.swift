import Foundation
import UIKit

@MainActor
final class InviteService {
    static let shared = InviteService()
    private init() {}

    func presentInviteShareSheet(from controller: UIViewController, referralId: String) {
        let message = "Join me on Snare — discover and share music together!"
        let url = URL(string: "https://snaremusic.app/invite?ref=\(referralId)")!
        let activityVC = UIActivityViewController(activityItems: [message, url], applicationActivities: nil)
        controller.present(activityVC, animated: true)
    }
}


