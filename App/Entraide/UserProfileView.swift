import EntraideCore
import SwiftUI

/// Profil public : note moyenne et avis visibles reçus.
struct UserProfileView: View {
    let client: APIClient
    let userId: String
    @State private var state: LoadState<UserProfileResponse> = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .failed(let message):
                ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
            case .loaded(let profile):
                List {
                    Section {
                        Text(profile.user.neighborhood)
                        RatingLabel(rating: profile.rating)
                    }
                    Section("Avis reçus") {
                        if profile.reviews.isEmpty {
                            Text("Aucun avis visible pour le moment.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(profile.reviews) { review in
                                ReviewRow(review: review)
                            }
                        }
                    }
                }
                .navigationTitle(profile.user.displayName)
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            state = .loaded(try await client.user(id: userId))
        } catch {
            state = .failed(userMessage(for: error))
        }
    }
}
