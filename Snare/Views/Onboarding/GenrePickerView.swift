import SwiftUI

struct GenrePickerView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selected: Set<String> = []
    @State private var isSaving = false
    private let genres: [String] = [
        "Pop","Hip-Hop/Rap","R&B/Soul","Rock","Alternative/Indie","Electronic/Dance","House/Techno","Country","Folk/Singer-Songwriter","Jazz","Classical","Metal","Punk/Hardcore","Latin","K-Pop/J-Pop","Afrobeat","Reggae/Dancehall","Soundtrack"
    ]

    var body: some View {
        ZStack {
            MonochromeBackground()
            VStack(spacing: 20) {
                BrandLogoView(size: 72)
                Text("Pick at least two genres")
                    .font(.title2).fontWeight(.semibold)
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(genres, id: \.self) { g in
                            genreRow(g)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                Button(action: save) {
                    HStack { if isSaving { ProgressView() } ; Text("Continue") }
                        .frame(maxWidth: .infinity).padding()
                        .background(canContinue ? Color.accentColor : Color.gray)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
                .disabled(!canContinue || isSaving)
                .padding(.horizontal, 24)
            }
            .padding(.top, 40)
        }
        .onAppear { Task { try? await ProfileService.shared.updateOnboardingStep("genres") } }
    }

    private var canContinue: Bool { selected.count >= 2 }

    @ViewBuilder
    private func genreRow(_ g: String) -> some View {
        Button(action: { toggle(g) }) {
            HStack {
                Text(g).font(.headline)
                Spacer()
                Image(systemName: selected.contains(g) ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected.contains(g) ? .accentColor : .secondary)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func toggle(_ g: String) { if selected.contains(g) { selected.remove(g) } else { selected.insert(g) } }

    private func save() {
        guard canContinue else { return }
        isSaving = true
        Task {
            do {
                try await GenrePreferenceService.shared.saveGenres(Array(selected))
                try await ProfileService.shared.updateOnboardingStep("review_album")
                await authViewModel.refreshUser()
                await MainActor.run { authViewModel.authState = .onboardingWelcome }
            } catch {
            }
            isSaving = false
        }
    }
}


