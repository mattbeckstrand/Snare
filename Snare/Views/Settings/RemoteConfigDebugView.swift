import SwiftUI

struct RemoteConfigDebugView: View {
    @ObservedObject private var rc = RemoteConfigService.shared
    @State private var isRefreshing = false

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Endpoint").foregroundColor(.secondary)
                    Spacer()
                    Text(AppConfig.shared.remoteConfigUrl.isEmpty ? "(default) /functions/v1/remote-config" : AppConfig.shared.remoteConfigUrl)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                }
                if let source = rc.lastLoadSource {
                    HStack {
                        Text("Last Load Source").foregroundColor(.secondary)
                        Spacer()
                        Text(source.rawValue)
                            .foregroundColor(.secondary)
                    }
                }
                if let cacheAt = rc.lastCacheWriteAt {
                    HStack {
                        Text("Last Cache").foregroundColor(.secondary)
                        Spacer()
                        Text(cacheAt.formatted(date: .abbreviated, time: .standard))
                            .foregroundColor(.secondary)
                    }
                }
                if let netAt = rc.lastNetworkFetchAt {
                    HStack {
                        Text("Last Network").foregroundColor(.secondary)
                        Spacer()
                        Text(netAt.formatted(date: .abbreviated, time: .standard))
                            .foregroundColor(.secondary)
                    }
                }
                HStack {
                    Text("Version").foregroundColor(.secondary)
                    Spacer()
                    Text("\(rc.config?.version ?? 0)")
                }
                HStack {
                    Text("TTL (s)").foregroundColor(.secondary)
                    Spacer()
                    Text("\(rc.config?.ttlSeconds ?? 0)")
                }
                if let note = rc.config?.note, !note.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Note").foregroundColor(.secondary)
                        Text(note)
                    }
                }
            } header: {
                Text("Remote Config").textCase(nil)
            }

            Section {
                if let flags = rc.config?.flags, !flags.isEmpty {
                    ForEach(flags.keys.sorted(), id: \.self) { key in
                        if let f = rc.config?.flags[key] {
                            HStack {
                                Text(key)
                                Spacer()
                                Text(f.enabled ? "ON" : "OFF")
                                    .foregroundColor(f.enabled ? .green : .red)
                                Text("\(f.rollout)%")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } else {
                    Text("No flags loaded")
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Flags").textCase(nil)
            }

            Section {
                if let params = rc.config?.params, !params.isEmpty {
                    ForEach(params.keys.sorted(), id: \.self) { key in
                        HStack {
                            Text(key)
                            Spacer()
                            Text(String(format: "%.4f", params[key] ?? 0))
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    Text("No params loaded")
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Params").textCase(nil)
            }
        }
        .navigationTitle("Remote Config")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if isRefreshing {
                    ProgressView()
                } else {
                    Button("Refresh") { Task { await refresh() } }
                }
            }
        }
        .task { await RemoteConfigService.shared.load(forceRefresh: false) }
    }

    private func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await RemoteConfigService.shared.load(forceRefresh: true)
    }
}

#Preview {
    NavigationStack { RemoteConfigDebugView() }
}


