import EntraideCore
import SwiftUI

struct ItemDetailView: View {
    let client: APIClient
    let itemId: String
    @State private var state: LoadState<ItemDetailResponse> = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .failed(let message):
                ContentUnavailableView("Erreur", systemImage: "exclamationmark.triangle", description: Text(message))
            case .loaded(let detail):
                Form {
                    Section {
                        Text(detail.item.description)
                        LabeledContent("Catégorie", value: detail.item.category.label)
                    }
                    Section("Prêté par") {
                        NavigationLink {
                            UserProfileView(client: client, userId: detail.owner.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(detail.owner.displayName) (\(detail.owner.neighborhood))")
                                RatingLabel(rating: detail.ownerRating)
                            }
                        }
                    }
                    if detail.item.ownerId == client.userId {
                        Section {
                            Text("C'est votre objet : les demandes de prêt arrivent dans l'onglet Prêts.")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        LoanRequestSection(client: client, itemId: detail.item.id)
                    }
                }
                .navigationTitle(detail.item.title)
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            state = .loaded(try await client.item(id: itemId))
        } catch {
            state = .failed(userMessage(for: error))
        }
    }
}

/// Parcours 1 : demander un prêt (début ≥ aujourd'hui, retour ≥ début, 14 jours au plus).
private struct LoanRequestSection: View {
    let client: APIClient
    let itemId: String
    @State private var startDate = Date.now
    @State private var endDate = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var message = ""
    /// `nil` tant que la demande n'est pas envoyée.
    @State private var submission: LoadState<Loan>? = nil

    var body: some View {
        if case .loaded(let loan)? = submission {
            Section("Demande envoyée") {
                Text("Du \(loan.startDate.displayText) au \(loan.endDate.displayText). Le prêteur va vous répondre.")
                NavigationLink("Voir la demande") {
                    LoanDetailView(client: client, loanId: loan.id)
                }
            }
        } else {
            Section {
                DatePicker("Début", selection: $startDate, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                DatePicker("Retour", selection: $endDate, in: Calendar.current.startOfDay(for: startDate)..., displayedComponents: .date)
                TextField("Message au prêteur (facultatif)", text: $message, axis: .vertical)
                    .lineLimit(2...5)
                Button("Demander le prêt") {
                    Task { await submit() }
                }
                .disabled(validationError != nil || isSubmitting)
            } header: {
                Text("Emprunter")
            } footer: {
                if let error = validationError ?? failureMessage {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    private var startDay: LocalDay { LocalDay(pickerDate: startDate) }
    private var endDay: LocalDay { LocalDay(pickerDate: endDate) }

    private var validationError: String? {
        LoanRules.requestError(startDate: startDay, endDate: endDay, today: .today())
    }

    private var isSubmitting: Bool {
        if case .loading? = submission { return true }
        return false
    }

    private var failureMessage: String? {
        if case .failed(let message)? = submission { return message }
        return nil
    }

    private func submit() async {
        submission = .loading
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let loan = try await client.requestLoan(
                itemId: itemId, startDate: startDay, endDate: endDay,
                message: trimmed.isEmpty ? nil : trimmed
            )
            submission = .loaded(loan)
        } catch {
            submission = .failed(userMessage(for: error))
        }
    }
}
