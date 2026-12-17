import EntraideCore
import SwiftUI

/// Détail d'un prêt et ses actions (parcours 2 à 6) : répondre, annuler, remise, retour,
/// prolongation, avis. Seules les actions permises par `LoanRules` sont affichées.
struct LoanDetailView: View {
    let client: APIClient
    let loanId: String
    private let reminders = ReturnReminderScheduler()

    struct Content {
        let detail: LoanDetailResponse
        /// Chargés seulement pour un prêt rendu.
        let reviews: LoanReviewsResponse?
    }

    @State private var state: LoadState<Content> = .loading
    @State private var isPerforming = false
    @State private var actionErrorMessage = ""
    @State private var showsActionError = false
    @State private var isRefusing = false
    @State private var refusalReason = ""

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .failed(let message):
                ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
            case .loaded(let content):
                form(content)
            }
        }
        .navigationTitle("Prêt")
        .task { await load() }
        .refreshable { await load() }
        .alert("Action impossible", isPresented: $showsActionError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionErrorMessage)
        }
        .alert("Refuser la demande", isPresented: $isRefusing) {
            TextField("Motif (facultatif)", text: $refusalReason)
            Button("Refuser", role: .destructive) {
                Task { await perform(.refuse) }
            }
            Button("Retour", role: .cancel) {}
        }
    }

    private func form(_ content: Content) -> some View {
        let detail = content.detail
        let loan = detail.loan
        let isLender = loan.lenderId == client.userId
        let other = isLender ? detail.borrower : detail.lender
        let actions = LoanRules.actions(for: loan, userId: client.userId, today: .today())

        return Form {
            Section {
                LabeledContent("Objet", value: detail.item.title)
                LabeledContent("Statut") { LoanStatusBadge(loan: loan) }
                LabeledContent("Début", value: loan.startDate.displayText)
                LabeledContent("Retour prévu", value: loan.endDate.displayText)
                if let message = loan.message {
                    LabeledContent("Message", value: message)
                }
                if let reason = loan.refusalReason {
                    LabeledContent("Motif du refus", value: reason)
                }
            }

            if loan.overdue {
                Section {
                    Label("En retard : l'objet devait être rendu le \(loan.endDate.displayText).", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if let loanExtension = loan.extension {
                Section("Prolongation") {
                    LabeledContent("Nouvelle date de retour", value: loanExtension.newEndDate.displayText)
                    LabeledContent("État", value: loanExtension.status.label)
                }
            }

            Section {
                NavigationLink {
                    UserProfileView(client: client, userId: other.id)
                } label: {
                    Text("\(other.displayName) (\(other.neighborhood))")
                }
            } header: {
                Text(isLender ? "Emprunteur" : "Prêteur")
            }

            if !actions.isEmpty {
                Section {
                    ForEach(actions, id: \.self) { action in
                        Button(action.label, role: action.isDestructive ? .destructive : nil) {
                            if action == .refuse {
                                refusalReason = ""
                                isRefusing = true
                            } else {
                                Task { await perform(action) }
                            }
                        }
                        .disabled(isPerforming)
                    }
                }
            }

            if loan.status == .returned, let reviews = content.reviews {
                reviewsSection(loan: loan, other: other, reviews: reviews)
            }
        }
    }

    @ViewBuilder
    private func reviewsSection(loan: Loan, other: User, reviews: LoanReviewsResponse) -> some View {
        Section("Avis") {
            if let mine = reviews.mine {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Votre avis").font(.subheadline.bold())
                    ReviewRow(review: mine)
                }
                if !reviews.reviews.contains(where: { $0.id == mine.id }) {
                    Text("Votre avis sera visible quand \(other.displayName) aura donné le sien, ou 14 jours après le retour.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else if LoanRules.canReview(loan: loan, userId: client.userId, mine: nil, now: .now) {
                NavigationLink("Donner un avis sur \(other.displayName)") {
                    ReviewFormView(client: client, loanId: loan.id, targetName: other.displayName) {
                        await load()
                    }
                }
            } else {
                Text("Le délai de 14 jours pour donner un avis est passé.")
                    .foregroundStyle(.secondary)
            }

            ForEach(reviews.reviews.filter { $0.authorId != client.userId }) { review in
                VStack(alignment: .leading, spacing: 4) {
                    Text("Avis de \(other.displayName)").font(.subheadline.bold())
                    ReviewRow(review: review)
                }
            }
        }
    }

    private var itemTitle: String? {
        if case .loaded(let content) = state { return content.detail.item.title }
        return nil
    }

    private func load() async {
        do {
            let detail = try await client.loan(id: loanId)
            var reviews: LoanReviewsResponse?
            if detail.loan.status == .returned {
                reviews = try await client.reviews(loanId: loanId)
            }
            state = .loaded(Content(detail: detail, reviews: reviews))
            await reminders.update(for: detail.loan, itemTitle: detail.item.title, userId: client.userId)
        } catch {
            state = .failed(userMessage(for: error))
        }
    }

    private func perform(_ action: LoanAction) async {
        isPerforming = true
        defer { isPerforming = false }
        do {
            let loan: Loan
            switch action {
            case .accept:
                loan = try await client.acceptLoan(id: loanId)
            case .refuse:
                let reason = refusalReason.trimmingCharacters(in: .whitespacesAndNewlines)
                loan = try await client.refuseLoan(id: loanId, reason: reason.isEmpty ? nil : reason)
            case .cancel:
                loan = try await client.cancelLoan(id: loanId)
            case .handOver:
                loan = try await client.handOverLoan(id: loanId)
            case .markReturned:
                loan = try await client.returnLoan(id: loanId)
            case .requestExtension:
                loan = try await client.requestExtension(loanId: loanId)
            case .acceptExtension:
                loan = try await client.acceptExtension(loanId: loanId)
            case .refuseExtension:
                loan = try await client.refuseExtension(loanId: loanId)
            }
            // Remise, prolongation acceptée, retour, annulation : le rappel suit le prêt.
            await reminders.update(for: loan, itemTitle: itemTitle, userId: client.userId)
            await load()
        } catch {
            actionErrorMessage = userMessage(for: error)
            showsActionError = true
        }
    }
}
