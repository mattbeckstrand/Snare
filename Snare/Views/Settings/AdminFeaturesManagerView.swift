import SwiftUI

struct AdminFeaturesManagerView: View {
    @State private var searchText: String = ""
    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var rows: [FeatureRequestService.AdminFeatureRequestRow] = []
    @State private var selected: FeatureRequestService.AdminFeatureRequestRow? = nil
    @State private var refreshingKey: UUID = UUID()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search features", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .onChange(of: searchText) { _ in debounceLoad() }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.1)))

            if isLoading {
                VStack { ProgressView(); Spacer() }
            } else if let errorMessage = errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").foregroundColor(.orange)
                    Text(errorMessage).foregroundColor(.secondary)
                    Button("Retry") { Task { await load() } }
                }
                Spacer()
            } else if rows.isEmpty {
                VStack(spacing: 8) {
                    Text("No feature requests found").foregroundColor(.secondary)
                }
                Spacer()
            } else {
                List(rows, id: \.id) { row in
                    AdminFeatureRow(row: row, onAction: handleAction)
                        .contentShape(Rectangle())
                        .onTapGesture { selected = row }
                }
                .id(refreshingKey)
                .listStyle(.plain)
            }
        }
        .task { await load() }
        .sheet(item: $selected) { row in
            AdminFeatureDetailView(row: row, onChanged: { Task { await load() } })
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let res = try await FeatureRequestService.shared.adminListFeatureRequests(search: searchText.isEmpty ? nil : searchText)
            await MainActor.run { self.rows = res; self.isLoading = false; self.refreshingKey = UUID() }
        } catch {
            await MainActor.run { self.errorMessage = error.localizedDescription; self.isLoading = false }
        }
    }

    private func debounceLoad() {
        let token = UUID()
        self.refreshingKey = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if token == self.refreshingKey { Task { await load() } }
        }
    }

    private func handleAction(_ action: AdminFeatureRow.Action, _ row: FeatureRequestService.AdminFeatureRequestRow) {
        Task {
            do {
                switch action {
                case .setStatus(let status):
                    try await FeatureRequestService.shared.adminSetFeatureStatus(requestId: row.id, status: status)
                case .delete:
                    try await FeatureRequestService.shared.adminDeleteFeatureRequest(requestId: row.id)
                }
                await load()
            } catch {
                print("[AdminFeatures] action error: \(error)")
            }
        }
    }
}

private struct AdminFeatureRow: View {
    enum Action { case setStatus(String), delete }
    let row: FeatureRequestService.AdminFeatureRequestRow
    let onAction: (Action, FeatureRequestService.AdminFeatureRequestRow) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title).font(.headline)
                    Text(row.description).font(.subheadline).foregroundColor(.secondary).lineLimit(3)
                    HStack(spacing: 8) {
                        Label("\(row.votes_count)", systemImage: "arrow.up.arrow.down")
                        Label("+\(row.upvotes)", systemImage: "arrowtriangle.up.fill").foregroundColor(.green)
                        Label("-\(row.downvotes)", systemImage: "arrowtriangle.down.fill").foregroundColor(.red)
                    }
                    .font(.caption)
                }
                Spacer()
                Menu {
                    Button("Open", action: { onAction(.setStatus(row.status), row) })
                    Button("Planned", action: { onAction(.setStatus("planned"), row) })
                    Button("In Progress", action: { onAction(.setStatus("in_progress"), row) })
                    Button("Done", action: { onAction(.setStatus("done"), row) })
                    Button("Declined", action: { onAction(.setStatus("declined"), row) })
                    Divider()
                    Button(role: .destructive) { onAction(.delete, row) } label: { Text("Delete") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .padding(.vertical, 6)
    }
}

private struct AdminFeatureDetailView: View {
    let row: FeatureRequestService.AdminFeatureRequestRow
    let onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var comments: [FeatureRequestService.AdminFeatureCommentRow] = []
    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(row.title).font(.title3).fontWeight(.semibold)
                Text(row.description).font(.body)
                HStack(spacing: 8) {
                    Label("\(row.votes_count)", systemImage: "arrow.up.arrow.down")
                    Label("+\(row.upvotes)", systemImage: "arrowtriangle.up.fill").foregroundColor(.green)
                    Label("-\(row.downvotes)", systemImage: "arrowtriangle.down.fill").foregroundColor(.red)
                }
                .font(.caption)
                Divider()
                Text("Comments").font(.headline)
                if isLoading { ProgressView() }
                else if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.secondary) }
                else if comments.isEmpty { Text("No comments") .foregroundColor(.secondary) }
                else {
                    List(comments, id: \.id) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.body)
                            Text("User: \(c.user_id.uuidString)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .listStyle(.plain)
                }
                Spacer()
            }
            .padding()
            .navigationTitle("Manage Feature")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .task { await load() }
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let rows = try await FeatureRequestService.shared.adminListFeatureComments(requestId: row.id)
            await MainActor.run { self.comments = rows; self.isLoading = false }
        } catch {
            await MainActor.run { self.errorMessage = error.localizedDescription; self.isLoading = false }
        }
    }
}


