import SwiftUI

struct FeatureRequestsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var requests: [FeatureRequestService.FeatureRequest] = []
    @State private var searchText: String = ""
    @State private var sort: FeatureRequestService.SortMode = .top
    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var showingCompose: Bool = false
    @State private var activeRequest: FeatureRequestService.FeatureRequest? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                content
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.primary)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Feature Requests").font(.headline)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingCompose = true }) {
                        Image(systemName: "plus")
                            .foregroundColor(.primary)
                    }
                    .accessibilityLabel("Suggest a Feature")
                }
            }
        }
        .sheet(isPresented: $showingCompose) {
            NavigationStack { composeView }
        }
        .sheet(item: $activeRequest) { req in
            FeatureRequestDetailSheet(request: req) { updated in
                // Merge updates back into list
                if let idx = requests.firstIndex(where: { $0.id == updated.id }) {
                    requests[idx] = updated
                }
                // Re-sort if needed
                if sort == .top {
                    requests.sort { $0.votes_count > $1.votes_count }
                } else {
                    requests.sort { $0.created_at > $1.created_at }
                }
            }
        }
        .task { await load() }
        .onChange(of: sort) { _ in Task { await load() } }
        .onChange(of: searchText) { _ in debounceLoad() }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Picker("Sort", selection: $sort) {
                Text("Top").tag(FeatureRequestService.SortMode.top)
                Text("New").tag(FeatureRequestService.SortMode.new)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            Text("Submit feature requests and vote on what we should build next.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .padding(.horizontal, 16)

            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search requests", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.1)))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack { ProgressView().padding(); Spacer() }
        } else if let errorMessage = errorMessage {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle").foregroundColor(.orange)
                Text(errorMessage).foregroundColor(.secondary)
                Button("Retry") { Task { await load() } }
            }.padding()
            Spacer()
        } else if requests.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "text.badge.plus").font(.system(size: 40)).foregroundColor(.gray)
                Text("No feature requests yet").font(.headline)
                Text("Be the first to suggest one.").foregroundColor(.secondary)
                Button(action: { showingCompose = true }) { Text("Suggest a Feature") }
                    .padding(.top, 8)
            }
            .padding()
            Spacer()
        } else {
            List {
                ForEach(requests, id: \.id) { req in
                    FeatureRequestRow(
                        request: req,
                        onVote: { value in Task { await handleVote(request: req, value: value) } },
                        onTap: { activeRequest = req }
                    )
                }
            }
            .listStyle(.plain)
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let rows = try await FeatureRequestService.shared.fetchRequests(search: searchText.isEmpty ? nil : searchText, sort: sort)
            await MainActor.run {
                self.requests = rows
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    private func debounceLoad() {
        // Very simple debounce: reload after short delay if search hasn't changed
        let current = searchText
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if current == self.searchText { Task { await load() } }
        }
    }

    private func handleVote(request: FeatureRequestService.FeatureRequest, value: Int) async {
        guard value == 1 || value == -1 else { return }
        var updated = request

        // Optimistic UI
        if updated.user_vote_value == value {
            // unvote
            updated.user_vote_value = nil
            updated = withVotes(updated, delta: -value)
        } else if updated.user_vote_value == nil {
            updated.user_vote_value = value
            updated = withVotes(updated, delta: value)
        } else {
            // switch vote
            let delta = (value - (updated.user_vote_value ?? 0))
            updated.user_vote_value = value
            updated = withVotes(updated, delta: delta)
        }

        if let idx = requests.firstIndex(where: { $0.id == updated.id }) {
            requests[idx] = updated
            if sort == .top { requests.sort { $0.votes_count > $1.votes_count } }
        }

        do {
            try await FeatureRequestService.shared.toggleVote(requestId: request.id, voteValue: value)
        } catch {
            // Revert on failure
            print("[FeatureRequests] toggleVote error: \(error)")
            Task { await load() }
        }
    }

    private func withVotes(_ req: FeatureRequestService.FeatureRequest, delta: Int) -> FeatureRequestService.FeatureRequest {
        var r = req
        let newCount = max(Int.min, r.votes_count + delta)
        r = FeatureRequestService.FeatureRequest(
            id: r.id,
            title: r.title,
            description: r.description,
            status: r.status,
            votes_count: newCount,
            comments_count: r.comments_count,
            created_at: r.created_at,
            user_vote_value: r.user_vote_value
        )
        return r
    }

    private var composeView: some View {
        ComposeFeatureRequestView(onSubmitted: { newId in
            showingCompose = false
            Task { await load() }
        })
    }
}

private struct FeatureRequestRow: View {
    let request: FeatureRequestService.FeatureRequest
    let onVote: (Int) -> Void
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Make only the left content tappable to open details
            VStack(alignment: .leading, spacing: 6) {
                Text(request.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.leading)
                Text(request.description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(3)


                // Comments count button
                if let count = request.comments_count {
                    Button(action: { onTap() }) {
                        HStack(spacing: 6) {
                            Image(systemName: "text.bubble")
                            Text("\(count)")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 12)

            // Vote controls on the right with larger hit areas
            HStack(spacing: 6) {
                Button(action: { onVote(1) }) {
                    Image(systemName: request.user_vote_value == 1 ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                        .font(.headline)
                        .frame(width: 36, height: 36, alignment: .center)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())

                Text("\(request.votes_count)")
                    .font(.system(size: 15, weight: .bold))
                    .frame(minWidth: 24, alignment: .center)

                Button(action: { onVote(-1) }) {
                    Image(systemName: request.user_vote_value == -1 ? "arrowtriangle.down.fill" : "arrowtriangle.down")
                        .font(.headline)
                        .frame(width: 36, height: 36, alignment: .center)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
            }
            .foregroundColor(.primary)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .padding(.vertical, 8)
    }
}

private struct ComposeFeatureRequestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var submitting: Bool = false
    @State private var error: String? = nil

    let onSubmitted: (UUID) -> Void

    var body: some View {
        Form {
            Section(header: Text("Title")) {
                TextField("Short, clear title", text: $title)
            }
            Section(header: Text("Description")) {
                TextEditor(text: $description)
                    .frame(minHeight: 120)
            }
            if let error = error {
                Section { Text(error).foregroundColor(.red) }
            }
        }
        .navigationTitle("Suggest a Feature")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { Task { await submit() } }) {
                    if submitting { ProgressView() } else { Text("Submit") }
                }
                .disabled(!isValid || submitting)
            }
        }
    }

    private var isValid: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4 &&
        description.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10
    }

    private func submit() async {
        submitting = true
        error = nil
        do {
            print("[FeatureRequests][UI] submit tapped title=\(title.prefix(60)) descLen=\(description.count)")
            let id = try await FeatureRequestService.shared.createRequest(title: title, description: description)
            print("[FeatureRequests][UI] submit success id=\(id.uuidString)")
            onSubmitted(id)
        } catch {
            self.error = error.localizedDescription
            print("[FeatureRequests][UI][Error] submit failed: \(error)")
        }
        submitting = false
    }
}

struct FeatureRequestDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var request: FeatureRequestService.FeatureRequest
    @State private var comments: [FeatureRequestService.FeatureComment] = []
    @State private var pageSize: Int = 50
    @State private var isLoadingMore: Bool = false
    @State private var hasMore: Bool = true
    @State private var newComment: String = ""
    @State private var loadingComments: Bool = true
    @State private var errorMessage: String? = nil

    let onUpdated: (FeatureRequestService.FeatureRequest) -> Void

    init(request: FeatureRequestService.FeatureRequest, onUpdated: @escaping (FeatureRequestService.FeatureRequest) -> Void) {
        self._request = State(initialValue: request)
        self.onUpdated = onUpdated
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(request.title).font(.title3).fontWeight(.semibold)
                            Text(request.description).font(.body).foregroundColor(.primary)
                        }
                        Spacer(minLength: 12)
                        HStack(spacing: 10) {
                            Button(action: { Task { await handleVote(1) } }) {
                                Image(systemName: request.user_vote_value == 1 ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                                    .font(.headline)
                                    .contentShape(Rectangle())
                            }
                            Text("\(request.votes_count)").font(.system(size: 15, weight: .bold))
                                .frame(minWidth: 24, alignment: .center)
                            Button(action: { Task { await handleVote(-1) } }) {
                                Image(systemName: request.user_vote_value == -1 ? "arrowtriangle.down.fill" : "arrowtriangle.down")
                                    .font(.headline)
                                    .contentShape(Rectangle())
                            }
                        }
                        .foregroundColor(.primary)
                    }

                    Divider().padding(.vertical, 8)

                    Text("Comments").font(.headline)

                    if loadingComments {
                        ProgressView().padding(.vertical, 8)
                    } else if let errorMessage = errorMessage {
                        Text(errorMessage).foregroundColor(.secondary)
                    } else if comments.isEmpty {
                        Text("No comments yet").foregroundColor(.secondary)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(comments, id: \.id) { c in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(c.body).foregroundColor(.primary)
                                    Text(Self.format(c.created_at)).font(.caption).foregroundColor(.secondary)
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.08)))
                            }
                            if hasMore {
                                HStack {
                                    Spacer()
                                    Button(action: { Task { await loadMoreComments() } }) {
                                        if isLoadingMore { ProgressView() } else { Text("Load more") }
                                    }
                                    .padding(.vertical, 8)
                                    Spacer()
                                }
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(16)
            }

            HStack(spacing: 8) {
                ZStack(alignment: .topLeading) {
                    if newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Add a comment…")
                            .foregroundColor(.secondary)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 14)
                    }
                    TextEditor(text: $newComment)
                        .frame(minHeight: 44, maxHeight: 120)
                        .padding(8)
                        .background(Color.clear)
                        .scrollContentBackground(.hidden)
                }
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(UIColor.systemBackground).opacity(0.95))
        }
        .navigationTitle("Request")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { Task { await submitComment() } }) {
                    Image(systemName: "paperplane.fill")
                }
                .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .task { await loadComments() }
    }

    private func loadComments() async {
        loadingComments = true
        errorMessage = nil
        do {
            let rows = try await FeatureRequestService.shared.fetchComments(requestId: request.id, limit: pageSize, offset: 0)
            await MainActor.run {
                self.comments = rows
                self.loadingComments = false
                self.hasMore = rows.count == pageSize
            }
        } catch {
            await MainActor.run { self.errorMessage = error.localizedDescription; self.loadingComments = false }
        }
    }

    private func loadMoreComments() async {
        guard !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        do {
            let rows = try await FeatureRequestService.shared.fetchComments(requestId: request.id, limit: pageSize, offset: comments.count)
            await MainActor.run {
                self.comments.append(contentsOf: rows)
                self.hasMore = rows.count == pageSize
                self.isLoadingMore = false
            }
        } catch {
            await MainActor.run { self.isLoadingMore = false }
        }
    }

    private func submitComment() async {
        let body = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        do {
            _ = try await FeatureRequestService.shared.addComment(requestId: request.id, body: body)
            newComment = ""
            await loadComments()
        } catch {
            print("[FeatureRequests] addComment error: \(error)")
        }
    }

    private func handleVote(_ value: Int) async {
        var updated = request
        if updated.user_vote_value == value {
            updated.user_vote_value = nil
            updated = withVotes(updated, delta: -value)
        } else if updated.user_vote_value == nil {
            updated.user_vote_value = value
            updated = withVotes(updated, delta: value)
        } else {
            let delta = (value - (updated.user_vote_value ?? 0))
            updated.user_vote_value = value
            updated = withVotes(updated, delta: delta)
        }
        self.request = updated
        onUpdated(updated)
        do { try await FeatureRequestService.shared.toggleVote(requestId: request.id, voteValue: value) } catch { print("[FeatureRequests] toggleVote detail error: \(error)") }
    }

    private func withVotes(_ req: FeatureRequestService.FeatureRequest, delta: Int) -> FeatureRequestService.FeatureRequest {
        var r = req
        let newCount = r.votes_count + delta
        r = FeatureRequestService.FeatureRequest(
            id: r.id,
            title: r.title,
            description: r.description,
            status: r.status,
            votes_count: newCount,
            comments_count: r.comments_count,
            created_at: r.created_at,
            user_vote_value: r.user_vote_value
        )
        return r
    }

    private static let df: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    private static func format(_ date: Date) -> String {
        df.string(from: date)
    }
}



