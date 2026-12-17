import EntraideCore
import SwiftUI

/// Parcours 6 : avis facultatif après le retour, une fois, note 1-5 et commentaire ≤ 500.
struct ReviewFormView: View {
    let client: APIClient
    let loanId: String
    let targetName: String
    /// Appelé après l'envoi réussi, avant de revenir au prêt.
    let onSubmitted: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rating = 0
    @State private var comment = ""
    /// `nil` tant que l'avis n'est pas envoyé.
    @State private var state: LoadState<Review>? = nil

    var body: some View {
        Form {
            Section("Note") {
                HStack(spacing: 12) {
                    ForEach(1...5, id: \.self) { value in
                        Button {
                            rating = value
                        } label: {
                            Image(systemName: value <= rating ? "star.fill" : "star")
                                .font(.title2)
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(value == 1 ? "1 étoile" : "\(value) étoiles")
                    }
                }
            }

            Section {
                TextField("Votre commentaire (facultatif)", text: $comment, axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                Text("Commentaire")
            } footer: {
                Text("\(commentLength)/\(LoanRules.maxCommentLength)")
                    .foregroundStyle(isCommentTooLong ? .red : .secondary)
            }

            Section {
                Button("Publier l'avis") {
                    Task { await submit() }
                }
                .disabled(rating == 0 || isCommentTooLong || isSubmitting)
            } footer: {
                if case .failed(let message)? = state {
                    Text(message).foregroundStyle(.red)
                } else {
                    Text("Votre avis sera visible quand \(targetName) aura donné le sien, ou 14 jours après le retour.")
                }
            }
        }
        .navigationTitle("Avis sur \(targetName)")
    }

    private var trimmedComment: String {
        comment.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var commentLength: Int { LoanRules.commentLength(trimmedComment) }
    private var isCommentTooLong: Bool { commentLength > LoanRules.maxCommentLength }

    private var isSubmitting: Bool {
        if case .loading? = state { return true }
        return false
    }

    private func submit() async {
        state = .loading
        do {
            let review = try await client.postReview(
                loanId: loanId, rating: rating,
                comment: trimmedComment.isEmpty ? nil : trimmedComment
            )
            state = .loaded(review)
            await onSubmitted()
            dismiss()
        } catch {
            state = .failed(userMessage(for: error))
        }
    }
}
