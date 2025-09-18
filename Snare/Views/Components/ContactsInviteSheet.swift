import SwiftUI
import Contacts
import MessageUI
import UIKit

struct ContactsInviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var contacts: [InviteContact] = []
    @State private var showMessageComposer = false
    @State private var pendingRecipients: [String] = []
    @State private var searchText: String = ""
    @State private var showCopyToast = false

    var body: some View {
        VStack(spacing: 0) {
            // Handle/drag indicator
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(.systemGray4))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 12)

            HStack {
                Text("Invite friends")
                    .font(.headline)
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Quick actions row
            quickActionsRow
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            // Search
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search contacts", text: $searchText)
                    .textInputAutocapitalization(.words)
                    .disableAutocorrection(true)
            }
            .padding(10)
            .background(Color(.systemGray6))
            .cornerRadius(10)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Removed Invite All button by request

            Group {
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading contacts…")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Open Settings") { openSettings() }
                            .buttonStyle(.bordered)
                        Button("Try Again") { Task { await loadContacts() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
                } else {
                    // Partition into on-app vs not-on-app using matchedProfile presence
                    let matching = contacts
                    let filtered = matching.filter { c in
                        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        c.displayName.localizedCaseInsensitiveContains(searchText) ||
                        c.phoneDisplay.localizedCaseInsensitiveContains(searchText)
                    }
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            // Section: On Snare
                            SectionHeader(title: "On Snare")
                                .padding(.top, 8)
                                .padding(.bottom, 4)
                                .padding(.leading, 16)
                            ForEach(filtered) { contact in
                                InviteContactRow(contact: contact) { invite(contact: contact) }
                                Divider().padding(.leading, 72)
                            }
                            // For simple UX we currently show all; InviteContactRow itself switches to Follow for matched users
                        }
                        .padding(.top, 4)
                    }
                }
            }
        }
        .onAppear { Task { await loadContacts() } }
        .overlay(alignment: .bottom) {
            if showCopyToast {
                copyToast
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showMessageComposer) {
            if let body = inviteBody() {
                MessageComposeInviteView(body: body, recipients: pendingRecipients)
            }
        }
    }

    private var copyToast: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.white)
            Text("Link copied")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.black.opacity(0.8))
        .cornerRadius(12)
        .padding(.horizontal, 24)
        .shadow(radius: 8)
    }

    private func showCopiedToast() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
            showCopyToast = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.25)) {
                showCopyToast = false
            }
        }
    }

    private var quickActionsRow: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
            actionIcon(systemIcon: "message.fill", label: "Message") {
                // Open Messages composer and let the user pick contacts
                self.pendingRecipients = []
                self.showMessageComposer = true
            }
            actionIcon(systemIcon: "link", label: "Copy link") {
                UIPasteboard.general.string = inviteURL().absoluteString
                showCopiedToast()
            }
            actionIcon(systemIcon: "square.and.arrow.up", label: "More") {
                presentShare(items: [inviteBody() ?? "", inviteURL()])
            }
        }
    }

    // Simple section header to visually separate
    private struct SectionHeader: View {
        let title: String
        var body: some View {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
    }

    private func actionIcon(systemIcon: String, label: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Button(action: action) {
                ZStack {
                    Circle().fill(Color(.systemGray6))
                    Image(systemName: systemIcon)
                        .font(.title2)
                        .foregroundColor(.primary)
                }
                .frame(width: 56, height: 56)
            }
            .buttonStyle(PlainButtonStyle())
            Text(label)
                .font(.caption)
                .foregroundColor(.primary)
        }
    }

    private func loadContacts() async {
        await MainActor.run { isLoading = true; errorMessage = nil }
        let store = CNContactStore()
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined {
            let granted = await withCheckedContinuation { continuation in
                store.requestAccess(for: .contacts) { granted, _ in continuation.resume(returning: granted) }
            }
            if !granted {
                await MainActor.run {
                    isLoading = false
                    errorMessage = "Contacts permission is required to show your contacts."
                }
                return
            }
        } else if status == .denied || status == .restricted {
            await MainActor.run {
                isLoading = false
                errorMessage = "Contacts permission is required to show your contacts."
            }
            return
        }

        do {
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            var results: [InviteContact] = []
            try store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { c, _ in
                let name = "\(c.givenName) \(c.familyName)".trimmingCharacters(in: .whitespaces)
                for number in c.phoneNumbers {
                    let phone = number.value.stringValue
                    if !phone.isEmpty {
                        results.append(InviteContact(displayName: name.isEmpty ? "Unknown" : name, phoneDisplay: phone, phoneCanonical: canonicalize(phone)))
                        break // primary number only
                    }
                }
                if c.phoneNumbers.isEmpty {
                    results.append(InviteContact(displayName: name.isEmpty ? "Unknown" : name, phoneDisplay: "", phoneCanonical: ""))
                }
            }
            results.sort { lhs, rhs in lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending }
            await MainActor.run { self.contacts = results; self.isLoading = false }
        } catch {
            await MainActor.run { isLoading = false; errorMessage = "Failed to read contacts: \(error.localizedDescription)" }
        }
    }

    private func canonicalize(_ phone: String) -> String {
        let allowed = Set("+0123456789")
        return String(phone.filter { allowed.contains($0) })
    }

    private func invite(contact: InviteContact) {
        let recipient = contact.phoneCanonical.isEmpty ? contact.phoneDisplay : contact.phoneCanonical
        // If we can text and we have a recipient, use Messages; otherwise fall back to share sheet
        if MFMessageComposeViewController.canSendText() {
            if !recipient.isEmpty {
                pendingRecipients = [recipient]
            } else {
                pendingRecipients = []
            }
            showMessageComposer = true
        } else {
            presentShare(items: [inviteBody() ?? "", inviteURL()])
        }
    }

    // Invite-all helpers removed

    private func inviteURL() -> URL {
        let ref = AuthService.shared.session?.user.id.uuidString ?? ""
        return URL(string: "https://snaremusic.app/invite?ref=\(ref)")!
    }

    private func inviteBody() -> String? {
        return "Review music and more. download snare today\n\n" + inviteURL().absoluteString
    }

    private func presentShare(items: [Any]) {
        guard let top = topMostViewController() else { return }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            pop.permittedArrowDirections = []
        }
        top.present(vc, animated: true)
    }

    private func topMostViewController() -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }),
              var top = window.rootViewController else { return nil }
        while true {
            if let presented = top.presentedViewController {
                top = presented
            } else if let nav = top as? UINavigationController, let visible = nav.visibleViewController {
                top = visible
            } else if let tab = top as? UITabBarController, let selected = tab.selectedViewController {
                top = selected
            } else {
                break
            }
        }
        return top
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

private struct InviteContact: Identifiable, Hashable {
    let id = UUID()
    let displayName: String
    let phoneDisplay: String
    let phoneCanonical: String
}

private struct InviteContactRow: View {
    let contact: InviteContact
    let onInvite: () -> Void
    @State private var matchedProfile: Profile? = nil
    @State private var relationshipStatus: RelationshipStatus = .notFollowing
    @State private var isLoadingStatus = false
    @State private var didTryMatch = false

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(.systemGray5))
                .frame(width: 48, height: 48)
                .overlay(
                    Text(initials(for: contact.displayName))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.secondary)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.displayName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                if !contact.phoneDisplay.isEmpty {
                    Text(contact.phoneDisplay)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()

            if let profile = matchedProfile {
                followButton(for: profile)
            } else {
                Button("Invite", action: onInvite)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color(.systemGray5))
                    .cornerRadius(8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .onAppear { Task { await resolveMatchedProfileIfAny() } }
    }

    private func initials(for name: String) -> String {
        let parts = name.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }
        return letters.map { String($0) }.joined().uppercased()
    }

    @ViewBuilder
    private func followButton(for profile: Profile) -> some View {
        if isLoadingStatus {
            ProgressView().frame(width: 88, height: 32)
        } else {
            switch relationshipStatus {
            case .following:
                Text("Following")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 104, height: 32)
                    .background(Color(.systemGray5))
                    .cornerRadius(8)
            case .notFollowing:
                Button("Follow") {
                    Task { try? await RelationshipService.shared.follow(userId: UUID(uuidString: profile.id)!) }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 88, height: 32)
                .background(Color.blue)
                .cornerRadius(8)
            case .pending:
                Text("Requested")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 104, height: 32)
                    .background(Color(.systemGray5))
                    .cornerRadius(8)
            case .isSelf, .hasPendingRequest:
                EmptyView()
            }
        }
    }

    private func resolveMatchedProfileIfAny() async {
        if didTryMatch { return }
        didTryMatch = true
        // Best-effort name lookup without uploading contacts
        let query = contact.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        do {
            let currentUserId = AuthService.shared.session?.user.id
            let results = try await RelationshipService.shared.searchUsers(query: query, currentUserId: currentUserId)
            // Heuristic: pick exact match on displayName or username
            if let profile = results.first(where: { ($0.display_name ?? "").localizedCaseInsensitiveCompare(query) == .orderedSame || ($0.username ?? "").localizedCaseInsensitiveCompare(query) == .orderedSame }) ?? results.first {
                await MainActor.run { self.matchedProfile = profile; self.isLoadingStatus = true }
                if let uid = UUID(uuidString: profile.id) {
                    if let status = try? await RelationshipService.shared.getRelationshipStatus(for: uid) {
                        await MainActor.run { self.relationshipStatus = status }
                    }
                }
                await MainActor.run { self.isLoadingStatus = false }
            }
        } catch {
            // Ignore lookup errors; row will stay as Invite
        }
    }
}

struct MessageComposeInviteView: UIViewControllerRepresentable {
    let body: String
    let recipients: [String]

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.messageComposeDelegate = context.coordinator
        vc.body = body
        vc.recipients = recipients
        return vc
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {
        // Keep the composer in sync with latest data when sheet is reused
        uiViewController.body = body
        uiViewController.recipients = recipients
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
        }
    }
}


