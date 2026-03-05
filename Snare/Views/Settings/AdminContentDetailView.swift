import SwiftUI

struct AdminContentDetailView: View {
    let contentType: String
    let contentId: String
    let reportId: String
    let reportReason: String
    let reportComments: String
    let reportedByUserId: String
    let reportDate: String
    let onReportDismissed: (() -> Void)?
    
    @StateObject private var adminService = AdminService.shared
    @State private var content: Any?
    @State private var contentAuthor: Profile?
    @State private var reporter: Profile?
    @State private var isLoading = true
    @State private var error: String?
    @State private var showingRemoveAlert = false
    @State private var showingSuspensionSheet = false
    @State private var selectedSuspensionDuration: SuspensionDuration = .oneDay
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack {
                if isLoading {
                    ProgressView("Loading content...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = error {
                    VStack {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text("Error")
                            .font(.headline)
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Retry") {
                            loadContent()
                        }
                        .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    contentView
                }
            }
            .navigationTitle("\(contentType) Details")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Dismiss") {
                        dismissReport()
                    }
                    .foregroundColor(.blue)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if contentType.lowercased() == "user" {
                        Button("Suspend") {
                            showingSuspensionSheet = true
                        }
                        .foregroundColor(.orange)
                    } else {
                        Button("Delete") {
                            showingRemoveAlert = true
                        }
                        .foregroundColor(.red)
                    }
                }
            }
            .task {
                // Load content immediately when the view is created
                await loadContentAsync()
            }
            .sheet(isPresented: $showingSuspensionSheet) {
                suspensionSheet
            }
            .alert(contentType.lowercased() == "user" ? "Ban User" : "Delete Content", isPresented: $showingRemoveAlert) {
                Button("Cancel", role: .cancel) { }
                Button(contentType.lowercased() == "user" ? "Ban User" : "Delete", role: .destructive) {
                    removeContent()
                }
            } message: {
                Text(contentType.lowercased() == "user" 
                     ? "Are you sure you want to ban this user? This will prevent them from accessing the app and cannot be undone."
                     : "Are you sure you want to permanently remove this content? This will delete the content entirely and cannot be undone.")
            }
        }
    }
    
    @ViewBuilder
    private var contentView: some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                // Report Information Section
                reportInfoSection
                
                // Content Section
                contentSection
                
                // User Information Section
                userInfoSection
            }
            .padding()
        }
    }
    
    @ViewBuilder
    private var reportInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Report Information")
                .font(.headline)
                .fontWeight(.semibold)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Reason:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(reportReason)
                        .foregroundColor(.secondary)
                }
                
                if !reportComments.isEmpty {
                    HStack(alignment: .top) {
                        Text("Comments:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(reportComments)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                
                HStack {
                    Text("Reported on:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(formatDate(reportDate))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reported Content")
                .font(.headline)
                .fontWeight(.semibold)
            
            if contentType.lowercased() == "user" {
                // For user reports, show the reported user's information
                if let reportedUser = contentAuthor {
                    userContentView(reportedUser)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("User Information")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        Text("User ID: \(contentId)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        Text("User information not available")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .italic()
                    }
                }
            } else if let review = content as? UserFavorite {
                reviewContentView(review)
            } else if let comment = content as? ReviewComment {
                commentContentView(comment)
            } else if let discovery = content as? Discovery {
                discoveryContentView(discovery)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Content not found or has been removed")
                        .foregroundColor(.secondary)
                        .italic()
                    

                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private func reviewContentView(_ review: UserFavorite) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Song/Album Information
            VStack(alignment: .leading, spacing: 8) {
                Text("Music Information")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                if let title = review.title, !title.isEmpty {
                    HStack {
                        Text("Title:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(title)
                            .foregroundColor(.primary)
                    }
                }
                
                if let artist = review.artist, !artist.isEmpty {
                    HStack {
                        Text("Artist:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(artist)
                            .foregroundColor(.primary)
                    }
                }
                
                if let album = review.album, !album.isEmpty {
                    HStack {
                        Text("Album:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(album)
                            .foregroundColor(.primary)
                    }
                }
                
                HStack {
                    Text("Type:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(review.itemType.capitalized)
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            .padding()
            .background(Color(.systemGray5))
            .cornerRadius(8)
            
            // Rating
            if let rating = review.rating {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Rating")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= Int(rating) ? "star.fill" : "star")
                                .foregroundColor(star <= Int(rating) ? .yellow : .gray)
                                .font(.title2)
                        }
                        Spacer()
                        Text("\(Int(rating))/5")
                            .fontWeight(.medium)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Review Text
            if let reviewText = review.review, !reviewText.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Review Text")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text(reviewText)
                        .foregroundColor(.primary)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Metadata
            if let metadata = review.itemMetadata, !metadata.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Additional Information")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text(metadata)
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Timestamp
            HStack {
                Text("Posted on:")
                    .fontWeight(.medium)
                Spacer()
                Text(formatDate(review.createdAt))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func commentContentView(_ comment: ReviewComment) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Comment Content
            if !comment.content.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Comment Content")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text(comment.content)
                        .foregroundColor(.primary)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Context Information
            VStack(alignment: .leading, spacing: 8) {
                Text("Context Information")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                if !comment.reviewId.isEmpty {
                    HStack {
                        Text("Parent Review ID:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(comment.reviewId)
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                
                if let parentId = comment.parentId {
                    HStack {
                        Text("Parent Comment ID:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(parentId.uuidString)
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                
                HStack {
                    Text("Comment Type:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(comment.parentId != nil ? "Reply" : "Top-level")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            .padding()
            .background(Color(.systemGray5))
            .cornerRadius(8)
            
            // Timestamp
            HStack {
                Text("Posted on:")
                    .fontWeight(.medium)
                Spacer()
                Text(formatDate(comment.createdAt))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func discoveryContentView(_ discovery: Discovery) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Music Information
            VStack(alignment: .leading, spacing: 8) {
                Text("Music Information")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                if let title = discovery.title, !title.isEmpty {
                    HStack {
                        Text("Title:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(title)
                            .foregroundColor(.primary)
                    }
                }
                
                if let artist = discovery.artist, !artist.isEmpty {
                    HStack {
                        Text("Artist:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(artist)
                            .foregroundColor(.primary)
                    }
                }
                
                if let album = discovery.album, !album.isEmpty {
                    HStack {
                        Text("Album:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(album)
                            .foregroundColor(.primary)
                    }
                }
                
                HStack {
                    Text("Type:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(discovery.itemType.capitalized)
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            .padding()
            .background(Color(.systemGray5))
            .cornerRadius(8)
            
            // Discovery Message
            if let message = discovery.message, !message.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Discovery Message")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text(message)
                        .foregroundColor(.primary)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Metadata
            if let metadata = discovery.metadata, !metadata.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Additional Information")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text(metadata)
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                }
                .padding()
                .background(Color(.systemGray5))
                .cornerRadius(8)
            }
            
            // Timestamp
            HStack {
                Text("Posted on:")
                    .fontWeight(.medium)
                Spacer()
                Text(formatDate(discovery.createdAt))
                    .foregroundColor(.secondary)
            }
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func userContentView(_ user: Profile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reported User Information")
                .font(.headline)
                .fontWeight(.semibold)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("User ID:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(user.id)
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                }
                
                if let username = user.username {
                    HStack {
                        Text("Username:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(username)
                            .foregroundColor(.primary)
                    }
                }
                
                if let displayName = user.displayName {
                    HStack {
                        Text("Display Name:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(displayName)
                            .foregroundColor(.primary)
                    }
                }
                
                if let bio = user.bio {
                    HStack {
                        Text("Bio:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(bio)
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    }
                }
                
                if let createdAt = user.created_at {
                    HStack {
                        Text("Account Created:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(formatDate(createdAt))
                            .foregroundColor(.secondary)
                    }
                }
                
                HStack {
                    Text("Account Status:")
                        .fontWeight(.medium)
                    Spacer()
                    Text(user.suspensionStatus)
                        .foregroundColor(user.isSuspended ? .red : (user.suspended_until != nil ? .orange : .green))
                        .font(.subheadline)
                }
                
                if let suspensionReason = user.suspension_reason, !suspensionReason.isEmpty {
                    HStack {
                        Text("Suspension Reason:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(suspensionReason)
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                            .multilineTextAlignment(.trailing)
                    }
                }
                
                if let suspensionCount = user.suspension_count, suspensionCount > 0 {
                    HStack {
                        Text("Previous Suspensions:")
                            .fontWeight(.medium)
                        Spacer()
                        Text("\(suspensionCount)")
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    }
                }
                
                if let isAdmin = user.is_admin {
                    HStack {
                        Text("Admin Status:")
                            .fontWeight(.medium)
                        Spacer()
                        Text(isAdmin ? "Admin" : "User")
                            .foregroundColor(isAdmin ? .blue : .secondary)
                            .font(.subheadline)
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGray5))
        .cornerRadius(8)
    }
    
    @ViewBuilder
    private var userInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("User Information")
                .font(.headline)
                .fontWeight(.semibold)
            
            VStack(alignment: .leading, spacing: 8) {
                if let author = contentAuthor {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Content Author:")
                            .fontWeight(.medium)
                        HStack {
                            Text(author.username ?? "Unknown")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("(@\(author.username ?? "unknown"))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                if let reporterProfile = reporter {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Reported by:")
                            .fontWeight(.medium)
                        HStack {
                            Text(reporterProfile.username ?? "Unknown")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("(@\(reporterProfile.username ?? "unknown"))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    private func loadContent() {
        Task {
            await loadContentAsync()
        }
    }
    
    private func loadContentAsync() async {
        // Validate that we have the required data before attempting to load
        guard !contentId.isEmpty && !contentType.isEmpty && !reportId.isEmpty else {
            await MainActor.run {
                self.error = "Invalid data provided to view"
                self.isLoading = false
            }
            return
        }
        
        await MainActor.run {
            isLoading = true
            error = nil
        }
        
        do {
            if contentType.lowercased() == "user" {
                // For user reports, only fetch author and reporter profiles
                async let authorTask = fetchContentAuthor()
                async let reporterTask = fetchReporter()
                
                let (authorResult, reporterResult) = try await (authorTask, reporterTask)
                
                await MainActor.run {
                    self.content = nil // User reports don't have associated content
                    self.contentAuthor = authorResult
                    self.reporter = reporterResult
                    self.isLoading = false
                }
            } else {
                // For other content types, load content, author, and reporter in parallel
                async let contentTask = fetchContent()
                async let authorTask = fetchContentAuthor()
                async let reporterTask = fetchReporter()
                
                let (contentResult, authorResult, reporterResult) = try await (contentTask, authorTask, reporterTask)
                
                await MainActor.run {
                    self.content = contentResult
                    self.contentAuthor = authorResult
                    self.reporter = reporterResult
                    self.isLoading = false
                }
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to load content: \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    private func fetchContent() async throws -> Any? {
        // Validate that contentId is not empty and is a valid UUID
        guard !contentId.isEmpty else {
            throw NSError(domain: "AdminContentDetailView", code: 400, userInfo: [NSLocalizedDescriptionKey: "Content ID is empty"])
        }
        
        // Validate UUID format
        guard UUID(uuidString: contentId) != nil else {
            throw NSError(domain: "AdminContentDetailView", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid content ID format"])
        }
        
        switch contentType.lowercased() {
        case "review":
            return try await adminService.fetchReviewForAdmin(reviewId: contentId)
        case "comment":
            return try await adminService.fetchCommentForAdmin(commentId: contentId)
        case "discovery":
            return try await adminService.fetchDiscoveryForAdmin(discoveryId: contentId)
        case "user":
            // User reports don't have associated content to fetch
            return nil
        default:
            return nil
        }
    }
    
    private func fetchContentAuthor() async throws -> Profile? {
        // For user reports, fetch the user profile directly using contentId
        if contentType.lowercased() == "user" {
            return try await adminService.fetchUserProfileForAdmin(userId: contentId)
        }
        
        // For other content types, fetch the content first and then get the author
        guard let content = try await fetchContent() else { return nil }
        
        var authorId: String?
        
        if let review = content as? UserFavorite {
            authorId = review.userId
        } else if let comment = content as? ReviewComment {
            authorId = comment.authorId.uuidString
        } else if let discovery = content as? Discovery {
            authorId = discovery.userId
        }
        
        guard let authorId = authorId else { return nil }
        return try await adminService.fetchUserProfileForAdmin(userId: authorId)
    }
    
    private func fetchReporter() async throws -> Profile? {
        return try await adminService.fetchUserProfileForAdmin(userId: reportedByUserId)
    }
    
    private func removeContent() {
        Task {
            do {
                if contentType.lowercased() == "user" {
                    // For user reports, suspend the user instead of removing content
                    try await adminService.suspendUser(userId: contentId, duration: selectedSuspensionDuration)
                } else {
                    // Actually delete the content, not just dismiss the report
                    try await adminService.removeContent(contentType: contentType.lowercased(), contentId: contentId)
                }
                
                await MainActor.run {
                    // Call the callback to refresh the parent view immediately
                    onReportDismissed?()
                }
                
                // Close the sheet after a brief moment to ensure callback is processed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.error = "Failed to remove content: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func dismissReport() {
        Task {
            do {
                try await adminService.dismissReport(reportId: reportId, contentType: contentType.lowercased())
                await MainActor.run {
                    // Call the callback to refresh the parent view immediately
                    onReportDismissed?()
                }
                
                // Close the sheet after a brief moment to ensure callback is processed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.error = "Failed to dismiss report: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        
        if let date = formatter.date(from: dateString) {
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }
        
        return dateString
    }
    
    // MARK: - Suspension Sheet
    @ViewBuilder
    private var suspensionSheet: some View {
        NavigationStack {
            Form {
                Section(header: Text("Suspension Details")) {
                    Picker("Duration", selection: $selectedSuspensionDuration) {
                        ForEach(SuspensionDuration.allCases) { duration in
                            Text(duration.rawValue).tag(duration)
                        }
                    }
                    .pickerStyle(MenuPickerStyle())
                    
                    if selectedSuspensionDuration.isPermanent {
                        Text("⚠️ This will permanently ban the user from the app")
                            .font(.caption)
                            .foregroundColor(.red)
                    } else {
                        Text("User will be suspended until \(suspensionEndDate)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Section(header: Text("Reason (Optional)")) {
                    TextField("Suspension reason", text: .constant("User reported for violation of community guidelines"))
                        .disabled(true)
                }
                
                Section {
                    Button(action: suspendUser) {
                        HStack {
                            Spacer()
                            Text(selectedSuspensionDuration.isPermanent ? "Ban User" : "Suspend User")
                                .foregroundColor(.white)
                                .fontWeight(.semibold)
                            Spacer()
                        }
                        .padding()
                        .background(selectedSuspensionDuration.isPermanent ? Color.red : Color.orange)
                        .cornerRadius(10)
                    }
                    .disabled(adminService.isLoading)
                }
            }
            .navigationTitle("Suspend User")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Cancel") {
                    showingSuspensionSheet = false
                }
            )
        }
    }
    
    private var suspensionEndDate: String {
        let endDate = Date().addingTimeInterval(selectedSuspensionDuration.timeInterval)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: endDate)
    }
    
    private func suspendUser() {
        Task {
            do {
                try await adminService.suspendUser(
                    userId: contentId,
                    duration: selectedSuspensionDuration,
                    reason: "User reported for violation of community guidelines"
                )
                
                await MainActor.run {
                    // Call the callback to refresh the parent view immediately
                    onReportDismissed?()
                }
                
                // Close the sheet after a brief moment to ensure callback is processed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    showingSuspensionSheet = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.error = "Failed to suspend user: \(error.localizedDescription)"
                }
            }
        }
    }
}

#Preview {
    AdminContentDetailView(
        contentType: "Review",
        contentId: "123",
        reportId: "789",
        reportReason: "Inappropriate content",
        reportComments: "This review contains offensive language",
        reportedByUserId: "456",
        reportDate: "2024-01-01T12:00:00.000Z",
        onReportDismissed: nil
    )
} 