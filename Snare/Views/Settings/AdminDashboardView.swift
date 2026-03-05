import SwiftUI

struct AdminDashboardView: View {
    @StateObject private var adminService = AdminService.shared
    @State private var reports: AdminReports?
    @State private var stats: ModerationStats?
    @State private var isLoading = false
    @State private var error: String?
    @State private var selectedTab = 0
    @State private var dismissedReportIds: Set<String> = []
    
    // Load dismissed report IDs from UserDefaults on init
    init() {
        let savedDismissedIds = UserDefaults.standard.stringArray(forKey: "AdminDashboardDismissedReportIds") ?? []
        _dismissedReportIds = State(initialValue: Set(savedDismissedIds))
    }
    
    // Content detail view state
    @State private var showingContentDetail = false
    @State private var selectedReportData: ReportData?
    
    // Data structure for report information
    struct ReportData {
        let contentType: String
        let contentId: String
        let reportId: String
        let reportReason: String
        let reportComments: String
        let reportedByUserId: String
        let reportDate: String
    }
    
    // Navigation state for content detail views
    @State private var showingReviewDetail = false
    @State private var showingDiscoveryDetail = false
    @State private var selectedReview: UserFavorite?
    @State private var selectedDiscovery: Discovery?
    @State private var isBackfilling = false
    @State private var backfillMessage: String?
    
    var body: some View {
        NavigationStack {
            VStack {
                if isLoading {
                    ProgressView("Loading...")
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
                            loadData()
                        }
                        .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    contentView
                }
            }
            .navigationTitle("Admin Dashboard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        backfillExplicitFlags()
                    } label: {
                        if isBackfilling {
                            ProgressView()
                        } else {
                            Text("Backfill Explicit")
                        }
                    }
                    .disabled(isBackfilling)
                    .help("Backfill explicit flags via Apple Music then Spotify")
                }
            }
            .onAppear {
                loadData()
            }
            .sheet(isPresented: $showingContentDetail) {
                if let reportData = selectedReportData {
                    AdminContentDetailView(
                        contentType: reportData.contentType,
                        contentId: reportData.contentId,
                        reportId: reportData.reportId,
                        reportReason: reportData.reportReason,
                        reportComments: reportData.reportComments,
                        reportedByUserId: reportData.reportedByUserId,
                        reportDate: reportData.reportDate,
                        onReportDismissed: {
                            // Immediately remove the dismissed report from local state
                            removeDismissedReport(reportId: reportData.reportId, contentType: reportData.contentType)
                            // Reset the detail view state
                            resetDetailViewState()
                        }
                    )
                }
            }
            .sheet(isPresented: $showingReviewDetail) {
                if let review = selectedReview {
                    ReviewDetailView(favorite: review, profile: review.user)
                }
            }
            .sheet(isPresented: $showingDiscoveryDetail) {
                if let discovery = selectedDiscovery {
                    ReviewDetailView(discovery: discovery, profile: discovery.user)
                }
            }
        }
    }
    
    @ViewBuilder
    private var contentView: some View {
        VStack(spacing: 0) {
            // Tab selector
            Picker("View", selection: $selectedTab) {
                Text("Reports").tag(0)
                Text("Statistics").tag(1)
                Text("Scenarios").tag(2)
                Text("Features").tag(3)
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding()
            
            TabView(selection: $selectedTab) {
                reportsView.tag(0)
                statisticsView.tag(1)
                AdminScenariosView().tag(2)
                adminFeaturesView.tag(3)
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
        }
    }
    
    @ViewBuilder
    private var reportsView: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if isLoading {
                    ProgressView("Refreshing reports...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                } else if let reports = reports {
                    if reports.totalCount == 0 {
                        emptyReportsView
                    } else {
                        ForEach(reports.reviewReports, id: \.id) { report in
                            if let reviewId = report.reviewId {
                                AdminReportCard(
                                    report: report,
                                    type: "Review",
                                    onRemove: { removeContent(type: "review", id: reviewId) },
                                    onTap: {
                                        setReportData(
                                            contentType: "Review",
                                            contentId: reviewId,
                                            reportId: report.id,
                                            reportReason: report.reason,
                                            reportComments: report.comments ?? "",
                                            reportedByUserId: report.reportedByUserId,
                                            reportDate: report.createdAt
                                        )
                                    }
                                )
                            }
                        }
                        
                        ForEach(reports.commentReports, id: \.id) { report in
                            if let commentId = report.commentId {
                                AdminReportCard(
                                    report: report,
                                    type: "Comment",
                                    onRemove: { removeContent(type: "comment", id: commentId) },
                                    onTap: {
                                        setReportData(
                                            contentType: "Comment",
                                            contentId: commentId,
                                            reportId: report.id,
                                            reportReason: report.reason,
                                            reportComments: report.comments ?? "",
                                            reportedByUserId: report.reportedByUserId,
                                            reportDate: report.createdAt
                                        )
                                    }
                                )
                            }
                        }
                        
                        ForEach(reports.discoveryReports, id: \.id) { report in
                            if let discoveryId = report.discoveryId {
                                AdminReportCard(
                                    report: report,
                                    type: "Discovery",
                                    onRemove: { removeContent(type: "discovery", id: discoveryId) },
                                    onTap: {
                                        setReportData(
                                            contentType: "Discovery",
                                            contentId: discoveryId,
                                            reportId: report.id,
                                            reportReason: report.reason,
                                            reportComments: report.comments ?? "",
                                            reportedByUserId: report.reportedByUserId,
                                            reportDate: report.createdAt
                                        )
                                    }
                                )
                            }
                        }
                        
                        ForEach(reports.userReports, id: \.id) { report in
                            AdminReportCard(
                                report: report,
                                type: "User",
                                onRemove: { /* We don't remove users directly from here, we ban them */ },
                                onTap: {
                                    setReportData(
                                        contentType: "User",
                                        contentId: report.reportedUserId,
                                        reportId: report.id,
                                        reportReason: report.reason,
                                        reportComments: report.comments ?? "",
                                        reportedByUserId: report.reportedByUserId,
                                        reportDate: report.createdAt
                                    )
                                }
                            )
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private var adminFeaturesView: some View {
        AdminFeaturesManagerView()
            .padding(.horizontal)
    }
    
    @ViewBuilder
    private var statisticsView: some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                if let stats = stats {
                    AdminStatCard(
                        title: "Total Reports",
                        value: "\(stats.totalReports)",
                        subtitle: "Last \(stats.period)",
                        icon: "exclamationmark.triangle.fill",
                        color: .orange
                    )
                    
                    AdminStatCard(
                        title: "Review Reports",
                        value: "\(stats.reviewReports)",
                        subtitle: "Violations in reviews",
                        icon: "star.fill",
                        color: .blue
                    )
                    
                    AdminStatCard(
                        title: "Comment Reports",
                        value: "\(stats.commentReports)",
                        subtitle: "Violations in comments",
                        icon: "bubble.left.fill",
                        color: .green
                    )
                    
                    AdminStatCard(
                        title: "Discovery Reports",
                        value: "\(stats.discoveryReports)",
                        subtitle: "Violations in discoveries",
                        icon: "music.note.fill",
                        color: .purple
                    )
                    
                    AdminStatCard(
                        title: "Banned Users",
                        value: "\(stats.bannedUsers)",
                        subtitle: "Currently banned",
                        icon: "person.fill.xmark",
                        color: .red
                    )
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding()
        }
    }
    
    @ViewBuilder
    private var emptyReportsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)
            
            Text("No Reports")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("Great job! There are no pending reports to review.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private func loadData() {
        // Clear current data immediately to show loading state
        reports = nil
        stats = nil
        isLoading = true
        error = nil
        
        Task {
            do {
                async let reportsTask = adminService.fetchReports()
                async let statsTask = adminService.getModerationStats()
                
                let (reportsResult, statsResult) = try await (reportsTask, statsTask)
                
                await MainActor.run {
                    // Filter out dismissed reports
                    let filteredReports = self.filterOutDismissedReports(reportsResult)
                    
                    self.reports = filteredReports
                    self.stats = statsResult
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

    private func backfillExplicitFlags() {
        guard !isBackfilling else { return }
        isBackfilling = true
        backfillMessage = "Starting backfill..."
        Task {
            do {
                try await ExplicitContentBackfillService.shared.backfillExplicitFlags(storefront: "us", treatUnknownAsExplicit: false)
                await MainActor.run {
                    backfillMessage = "Backfill complete"
                    isBackfilling = false
                }
            } catch {
                await MainActor.run {
                    backfillMessage = "Backfill failed: \(error.localizedDescription)"
                    isBackfilling = false
                }
            }
        }
    }
    
    private func removeContent(type: String, id: String) {
        Task {
            do {
                try await adminService.removeContent(contentType: type, contentId: id)
                await MainActor.run {
                    // Reload data after removal
                    loadData()
                }
            } catch {
                await MainActor.run {
                    self.error = "Failed to remove content: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func removeDismissedReport(reportId: String, contentType: String) {
        guard let currentReports = reports else { return }
        
        // Add the report ID to the dismissed set
        dismissedReportIds.insert(reportId)
        
        // Save to UserDefaults for persistence
        UserDefaults.standard.set(Array(dismissedReportIds), forKey: "AdminDashboardDismissedReportIds")
        
        let newReviewReports: [ReviewReport]
        let newCommentReports: [CommentReport]
        let newDiscoveryReports: [DiscoveryReport]
        let newUserReports: [UserReport]
        
        switch contentType.lowercased() {
        case "review":
            newReviewReports = currentReports.reviewReports.filter { $0.id != reportId }
            newCommentReports = currentReports.commentReports
            newDiscoveryReports = currentReports.discoveryReports
            newUserReports = currentReports.userReports
        case "comment":
            newReviewReports = currentReports.reviewReports
            newCommentReports = currentReports.commentReports.filter { $0.id != reportId }
            newDiscoveryReports = currentReports.discoveryReports
            newUserReports = currentReports.userReports
        case "discovery":
            newReviewReports = currentReports.reviewReports
            newCommentReports = currentReports.commentReports
            newDiscoveryReports = currentReports.discoveryReports.filter { $0.id != reportId }
            newUserReports = currentReports.userReports
        case "user":
            newReviewReports = currentReports.reviewReports
            newCommentReports = currentReports.commentReports
            newDiscoveryReports = currentReports.discoveryReports
            newUserReports = currentReports.userReports.filter { $0.id != reportId }
        default:
            return
        }
        
        // Create a new AdminReports instance with the dismissed report removed
        let updatedReports = AdminReports(
            reviewReports: newReviewReports,
            commentReports: newCommentReports,
            discoveryReports: newDiscoveryReports,
            userReports: newUserReports,
            totalCount: newReviewReports.count + newCommentReports.count + newDiscoveryReports.count + newUserReports.count
        )
        
        // Update the local state immediately
        self.reports = updatedReports
    }
    
    private func filterOutDismissedReports(_ reports: AdminReports) -> AdminReports {
        let filteredReviewReports = reports.reviewReports.filter { !dismissedReportIds.contains($0.id) }
        let filteredCommentReports = reports.commentReports.filter { !dismissedReportIds.contains($0.id) }
        let filteredDiscoveryReports = reports.discoveryReports.filter { !dismissedReportIds.contains($0.id) }
        let filteredUserReports = reports.userReports.filter { !dismissedReportIds.contains($0.id) }
        
        let totalCount = filteredReviewReports.count + filteredCommentReports.count + filteredDiscoveryReports.count + filteredUserReports.count
        
        return AdminReports(
            reviewReports: filteredReviewReports,
            commentReports: filteredCommentReports,
            discoveryReports: filteredDiscoveryReports,
            userReports: filteredUserReports,
            totalCount: totalCount
        )
    }
    
    private func resetDetailViewState() {
        selectedReportData = nil
    }
    
    private func setReportData(
        contentType: String,
        contentId: String,
        reportId: String,
        reportReason: String,
        reportComments: String,
        reportedByUserId: String,
        reportDate: String
    ) {
        // Validate input data first
        guard !contentId.isEmpty && !contentType.isEmpty && !reportId.isEmpty else {
            return
        }
        
        // Create the report data structure
        let reportData = ReportData(
            contentType: contentType,
            contentId: contentId,
            reportId: reportId,
            reportReason: reportReason,
            reportComments: reportComments,
            reportedByUserId: reportedByUserId,
            reportDate: reportDate
        )
        
        // Set the data and show the sheet
        selectedReportData = reportData
        showingContentDetail = true
    }
}

// MARK: - Supporting Views

struct AdminReportCard: View {
    let report: Any // Can be ReviewReport, CommentReport, or DiscoveryReport
    let type: String
    let onRemove: () -> Void
    let onTap: () -> Void
    
    @State private var showingRemoveAlert = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(type)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                    
                    Text(reportReason)
                        .font(.headline)
                        .fontWeight(.semibold)
                }
                
                Spacer()
                
                Button("Delete") {
                    showingRemoveAlert = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            
            if let content = reportContent, !content.isEmpty {
                Text(content)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
            }
            
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reported by: \(reporterName)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let authorName = contentAuthorName, authorName != "Unknown" {
                        Text("Content by: \(authorName)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text(reportDate)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    HStack(spacing: 4) {
                        Text("Tap to view")
                            .font(.caption2)
                            .foregroundColor(.blue)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.blue)
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
        )
        .onTapGesture {
            onTap()
        }
        .alert("Remove Content", isPresented: $showingRemoveAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Remove", role: .destructive) {
                onRemove()
            }
        } message: {
            Text("Are you sure you want to remove this content? This action cannot be undone.")
        }
    }
    
    private var reportReason: String {
        if let reviewReport = report as? ReviewReport {
            return reviewReport.reason
        } else if let commentReport = report as? CommentReport {
            return commentReport.reason
        } else if let discoveryReport = report as? DiscoveryReport {
            return discoveryReport.reason
        } else if let userReport = report as? UserReport {
            return userReport.reason
        }
        return "Unknown"
    }
    
    private var reportContent: String? {
        // For now, we don't have the actual content in the simplified data structure
        // This would need to be fetched separately if needed
        return nil
    }
    
    private var reporterName: String {
        if let reviewReport = report as? ReviewReport {
            return "User ID: \(reviewReport.reportedByUserId)"
        } else if let commentReport = report as? CommentReport {
            return "User ID: \(commentReport.reportedByUserId)"
        } else if let discoveryReport = report as? DiscoveryReport {
            return "User ID: \(discoveryReport.reportedByUserId)"
        } else if let userReport = report as? UserReport {
            return "User ID: \(userReport.reportedByUserId)"
        }
        return "Unknown"
    }
    
    private var reportDate: String {
        if let reviewReport = report as? ReviewReport {
            return formatDate(reviewReport.createdAt)
        } else if let commentReport = report as? CommentReport {
            return formatDate(commentReport.createdAt)
        } else if let discoveryReport = report as? DiscoveryReport {
            return formatDate(discoveryReport.createdAt)
        } else if let userReport = report as? UserReport {
            return formatDate(userReport.createdAt)
        }
        return "Unknown"
    }
    
    private var contentAuthorName: String? {
        // For now, we don't have the content author in the simplified data structure
        // This would need to be fetched separately if needed
        return nil
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        
        if let date = formatter.date(from: dateString) {
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }
        
        return dateString
    }
}

struct AdminStatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.1))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Text(value)
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundColor(color)
                
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

#Preview {
    AdminDashboardView()
} 
