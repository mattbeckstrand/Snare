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
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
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
                    Button("Delete") {
                        showingRemoveAlert = true
                    }
                    .foregroundColor(.red)
                }
            }
            .onAppear {
                loadContent()
            }
            .alert("Delete Content", isPresented: $showingRemoveAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    removeContent()
                }
            } message: {
                Text("Are you sure you want to permanently remove this content? This will delete the content entirely and cannot be undone.")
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
            
            if let review = content as? UserFavorite {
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
                    
                    #if DEBUG
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Debug Information")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        Text("Content Type: \(contentType)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text("Content ID: \(contentId)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        if let content = content {
                            Text("Content Object: \(String(describing: content))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text("Content Object: nil")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
                    #endif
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
        isLoading = true
        error = nil
        
        Task {
            do {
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
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    self.isLoading = false
                }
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
        default:
            return nil
        }
    }
    
    private func fetchContentAuthor() async throws -> Profile? {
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
                print("DEBUG: Removing content \(contentId) of type \(contentType)")
                // Actually delete the content, not just dismiss the report
                try await adminService.removeContent(contentType: contentType.lowercased(), contentId: contentId)
                await MainActor.run {
                    print("DEBUG: Content removed successfully, calling callback")
                    // Call the callback to refresh the parent view immediately
                    onReportDismissed?()
                }
                
                // Close the sheet after a brief moment to ensure callback is processed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    print("DEBUG: Failed to remove content: \(error)")
                    self.error = "Failed to remove content: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func dismissReport() {
        Task {
            do {
                print("DEBUG: Dismissing report \(reportId) for content type \(contentType)")
                try await adminService.dismissReport(reportId: reportId, contentType: contentType.lowercased())
                await MainActor.run {
                    print("DEBUG: Report dismissed successfully, calling callback")
                    // Call the callback to refresh the parent view immediately
                    onReportDismissed?()
                    print("DEBUG: Callback called successfully")
                }
                
                // Close the sheet after a brief moment to ensure callback is processed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    print("DEBUG: Closing sheet after dismiss")
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    print("DEBUG: Failed to dismiss report: \(error)")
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