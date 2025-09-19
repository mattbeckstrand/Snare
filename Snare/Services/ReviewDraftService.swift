import Foundation

/// Lightweight local persistence for in-progress review drafts.
/// Drafts are keyed by a stable identifier composed from the content type and id/title.
/// Storage uses `UserDefaults` because drafts are non-sensitive and small.
final class ReviewDraftService {
    static let shared = ReviewDraftService()

    struct Draft: Codable, Equatable {
        var title: String?
        var body: String
        var rating: Double
        var updatedAt: Date
    }

    private let defaults: UserDefaults
    private let baseKey = "review_draft_v1"

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Public API

    func loadDraft(for key: String) -> Draft? {
        guard let data = defaults.data(forKey: storageKey(for: key)) else { return nil }
        return try? JSONDecoder().decode(Draft.self, from: data)
    }

    func saveDraft(_ draft: Draft, for key: String) {
        guard let data = try? JSONEncoder().encode(draft) else { return }
        defaults.set(data, forKey: storageKey(for: key))
    }

    func clearDraft(for key: String) {
        defaults.removeObject(forKey: storageKey(for: key))
    }

    // MARK: - Helpers

    private func storageKey(for key: String) -> String { "\(baseKey)_\(key)" }
}


